// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from Veylit Drop, Copyright (c) 2026 Veylit contributors, MIT License.
// The full notice is in Resources/Drop/LICENSE-Veylit.txt.
//
// Drop — the model behind the island's page: finds PCs and phones, picks the
// fastest way to reach each one, then runs and reports transfers.
//
// Transport order for Windows PCs (automatic):
//   1. Nearby sharing over the local network (Wi-Fi/Ethernet, TCP)  — fast
//   2. Nearby sharing over Bluetooth, moving to Wi-Fi when Windows can — slow
//      if it can't move
// Both end in Windows' own Accept/Decline prompt. Drop only falls back from 1
// to 2 if the PC couldn't be reached at all, never after the person on the PC
// has been asked. Bluetooth file transfer (OBEX) and the download link need a
// step on the PC, so they are only used when chosen.
//
// Android phones have one way in, Quick Share over the local network. A phone
// is in sight while its Quick Share screen is open, or once it has scanned the
// code Drop shows (`invitePhone`), and then the send starts by itself.

import AppKit
import CoreBluetooth
import IOBluetooth
import Network
import Observation
import QuickLookThumbnailing
import SwiftUI

enum DropSettings {
    /// The island is on and shows the Drop page.
    static var isEnabled: Bool { NotchSupport.isEnabled() && NotchSupport.modules().contains(.drop) }
    static var notices: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.notchDropNotices) }
    static var bluetoothPush: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.notchDropPairedPCs) }
    static var link: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.notchDropLink) }
    static var knownOnly: Bool { UserDefaults.standard.bool(forKey: DefaultsKey.notchDropKnownOnly) }
    static var preference: DropPreference {
        DropPreference(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.notchDropPreference) ?? "") ?? .automatic
    }
    static let linkMinutes = 15.0
}

// MARK: - Transfers

@MainActor @Observable
final class DropTransfer: Identifiable {
    enum Phase: Equatable {
        case preparing, connecting, waiting, sending, done, declined, cancelled, failed(String)
        var finished: Bool {
            switch self {
            case .done, .declined, .cancelled, .failed: return true
            case .preparing, .connecting, .waiting, .sending: return false
            }
        }
    }

    let id = UUID()
    let device: DropDevice
    let urls: [URL]
    var names: [String]
    var method: DropMethod
    let forcedMethod: DropMethod?
    var phase: Phase = .preparing
    var totalBytes: UInt64 = 0
    var bytes: UInt64 = 0
    var speed: Double = 0
    var note: String?
    /// The same four digits show on the phone when it asks to accept.
    var pin: String?
    /// Set when a send fails for a reason the person can fix on the other device.
    var trouble: DropTrouble?
    /// The other device has been asked for a while without an answer.
    var waitingLong = false
    /// Sending, with over a minute to go: a link would likely be quicker.
    var slowGoing = false
    var thumbnail: NSImage?
    var sendingSince: Date?
    var finishedAt: Date?
    @ObservationIgnored var waitingSince: Date?
    @ObservationIgnored var task: Task<Void, Never>?
    @ObservationIgnored var cancelAction: (() -> Void)?
    @ObservationIgnored let counter = DropProgressCounter()
    @ObservationIgnored var lastSample: (Date, UInt64)?

    init(device: DropDevice, urls: [URL], method: DropMethod, forced: DropMethod?) {
        self.device = device; self.urls = urls; self.method = method; self.forcedMethod = forced
        names = urls.map(\.lastPathComponent)
    }

    var progress: Double { totalBytes == 0 ? (phase == .done ? 1 : 0) : min(1, Double(bytes) / Double(totalBytes)) }
    var eta: Double? {
        guard phase == .sending, speed > 1, totalBytes > bytes else { return nil }
        return Double(totalBytes - bytes) / speed
    }
    var title: String { names.count == 1 ? names[0] : "\(names[0]) and \(names.count - 1) more" }
    var active: Bool { !phase.finished }
}

/// Bytes sent, written from the transfer queue and sampled on the main thread.
final class DropProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt64 = 0
    func set(_ v: UInt64) { lock.lock(); value = v; lock.unlock() }
    func get() -> UInt64 { lock.lock(); defer { lock.unlock() }; return value }
}

struct DropLinkState {
    var url: URL
    var qr: NSImage?
    var expires: Date
    var urls: [URL]
    var names: [String]
    var bytes: UInt64
    var downloads = 0
}

/// A code on show for a phone to scan. Good for one send.
struct DropPhoneInvite {
    let invite: QuickShareInvite
    let qr: NSImage?
}

// MARK: - Model

@MainActor @Observable
final class DropModel {
    static let shared = DropModel()
    /// Nothing is read or started until Drop is first used.
    private static var loaded = false

    private(set) var staged: [URL] = [] { didSet { if staged != oldValue { measureStaged() } } }
    private(set) var stagedBytes: UInt64 = 0
    private(set) var devices: [DropDevice] = []
    private(set) var transfers: [DropTransfer] = []
    private(set) var link: DropLinkState?
    /// Folders are being packed for a link that isn't up yet.
    private(set) var preparingLink = false
    private(set) var phoneInvite: DropPhoneInvite?
    private(set) var discovering = false
    private(set) var bluetoothNote: String?
    /// macOS is keeping the app off the local network, so nothing can be found there.
    private(set) var networkBlocked = false
    private(set) var remembered: [RememberedDevice] = []
    /// Someone else's PC, kept out of the list so nothing goes there by
    /// accident. What it's remembered by, and its name.
    private(set) var hidden: [String: String] = [:]
    private(set) var lastError: String?
    /// The help on show in the page, if any, and whether it is about a phone.
    private(set) var guide: DropTrouble?
    private(set) var guideForPhone = false
    /// True once a search has run a few seconds.
    private(set) var searchingLong = false

    @ObservationIgnored private let lan = CDPLANDiscovery()
    @ObservationIgnored private let beacons = CDPBeaconScanner()
    @ObservationIgnored private let phones = QuickShareDiscovery()
    @ObservationIgnored private let server = DropLinkServer()
    @ObservationIgnored private var phonesInSight: [QuickShareDiscovery.Found] = []
    @ObservationIgnored private var silentPhones = SilentPhones()
    @ObservationIgnored private var demand = 0
    /// Raised when discovery is cut off, so a delayed release from before it
    /// cannot end a search that started after.
    @ObservationIgnored private var demandGeneration = 0
    @ObservationIgnored private var sweep: Timer?
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var discoveryStarted = Date()
    @ObservationIgnored private lazy var identity = CDPIdentity(name: DropModel.macName)
    @ObservationIgnored private var tempDirs: [UUID: URL] = [:]
    @ObservationIgnored private var linkTemp: UUID?
    /// Raised when a link is stopped, so one still being prepared is not started.
    @ObservationIgnored private var linkGeneration = 0
    @ObservationIgnored private var pendingLinkURLs: [URL] = []
    @ObservationIgnored private var inviteDemand: Int?

    private static let archivePrefix = "\(Bundle.main.bundleIdentifier ?? "vorssaint").drop."
    static var macName: String { Host.current().localizedName ?? "Mac" }

    private init() {
        DropModel.loaded = true
        load()
        DropKeptFiles.tidy(keeping: [])
        // Archives a quit or a crash left behind.
        let temp = FileManager.default.temporaryDirectory
        for name in (try? FileManager.default.contentsOfDirectory(atPath: temp.path)) ?? [] where name.hasPrefix(DropModel.archivePrefix) {
            try? FileManager.default.removeItem(at: temp.appendingPathComponent(name))
        }
        lan.onFound = { found in Task { @MainActor in DropModel.shared.found(lan: found) } }
        beacons.onFound = { found in Task { @MainActor in DropModel.shared.found(beacon: found) } }
        phones.onChange = { found in Task { @MainActor in DropModel.shared.found(phones: found) } }
        phones.onBlocked = { blocked in Task { @MainActor in DropModel.shared.networkBlocked = blocked } }
        beacons.onState = { state in
            Task { @MainActor in
                let note: String?
                switch state {
                case .poweredOff: note = "Bluetooth is off, so only devices on this network can be found."
                case .unauthorized: note = "Allow Bluetooth to also find PCs that aren't on your network."
                default: note = nil
                }
                DropModel.shared.bluetoothNote = note
            }
        }
        server.onEvent = { e in Task { @MainActor in DropModel.shared.linkEvent(e) } }
    }

    /// Big enough that the link's speed is worth opening a browser for.
    var linkIsBest: Bool { DropSettings.link && stagedBytes >= 100_000_000 }

    /// A code or the help is up, and the next move is on the other device: the
    /// island stays open meanwhile.
    var holdsIsland: Bool { phoneInvite != nil || guide != nil }

    var networkNote: String? {
        networkBlocked ? "Turn on Vorssaint in System Settings › Privacy & Security › Local Network." : nil
    }

    private func animate(_ change: () -> Void) {
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .smooth(duration: 0.28), change)
    }

    /// Turned off, hidden or without its island: nothing may keep running.
    nonisolated static func syncWithPreferences() {
        MainActor.assumeIsolated {
            guard loaded, !DropSettings.isEnabled else { return }
            shared.shutDown()
        }
    }

    /// The island's service lives on the main thread without being bound to
    /// it, so it reaches the model through these.
    nonisolated static var keepsIslandOpen: Bool { MainActor.assumeIsolated { loaded && shared.holdsIsland } }
    nonisolated static func stageDropped(_ urls: [URL]) -> Bool { MainActor.assumeIsolated { shared.stage(urls) } }

    private func shutDown() {
        for t in transfers where t.active { cancel(t) }
        stopLink()
        phoneInvite = nil; inviteDemand = nil
        guide = nil
        staged = []
        transfers = []
        lastError = nil
        tidyKeptFiles()
        demand = 0
        demandGeneration += 1
        stopDiscovery()
    }

    // MARK: staging

    /// The files of a drag, or nil when it holds anything besides local files.
    nonisolated static func files(from pasteboard: NSPasteboard) -> [URL]? {
        guard let items = pasteboard.pasteboardItems, !items.isEmpty,
              items.allSatisfy({ $0.types.contains(.fileURL) }),
              let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              urls.count == items.count, urls.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) })
        else { return nil }
        return urls
    }

    @discardableResult
    func stage(_ urls: [URL]) -> Bool {
        guard DropSettings.isEnabled else { return false }
        let kept = urls.compactMap(DropKeptFiles.keep)
        let fresh = kept.filter { !staged.contains($0) }.prefix(max(0, 200 - staged.count))
        guard !kept.isEmpty else { return false }
        animate {
            guide = nil // New files need the picker, not the help.
            staged.append(contentsOf: fresh)
        }
        lastError = nil
        discover(seconds: 45)
        return true
    }

    func clearStaged() {
        closeInvite()
        // A link still being packed for these files must not go up without them.
        if preparingLink { linkGeneration += 1; pendingLinkURLs = [] }
        animate { staged.removeAll() }
        tidyKeptFiles()
    }

    /// A folder can hold thousands of files, so it is measured off the main thread.
    private func measureStaged() {
        let urls = staged
        stagedBytes = 0
        Task {
            let total = await Task.detached(priority: .userInitiated) { urls.reduce(0) { $0 + DropModel.size(of: $1) } }.value
            if staged == urls { stagedBytes = total }
        }
    }

    private func tidyKeptFiles() {
        DropKeptFiles.tidy(keeping: Set(staged + transfers.flatMap(\.urls) + (link?.urls ?? []) + pendingLinkURLs))
    }

    // MARK: discovery

    /// Discovery runs only while someone is looking (the page is open, or
    /// files were just dropped), to keep the radio quiet otherwise. Returns
    /// what `endDiscovery` needs to release this request and no other.
    @discardableResult
    func beginDiscovery() -> Int {
        guard DropSettings.isEnabled else { return -1 }
        demand += 1
        guard demand == 1 else { return demandGeneration }
        discovering = true
        searchStarted()
        lan.start()
        phones.start()
        beacons.start()
        refreshPaired()
        sweep?.invalidate()
        let t = Timer(timeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { DropModel.shared.expire() } }
        RunLoop.main.add(t, forMode: .common)
        sweep = t
        return demandGeneration
    }

    func endDiscovery(_ generation: Int) {
        guard generation == demandGeneration, demand > 0 else { return }
        demand -= 1
        if demand == 0 { stopDiscovery() }
    }

    func discover(seconds: Double) {
        let generation = beginDiscovery()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.endDiscovery(generation) }
    }

    private func stopDiscovery() {
        lan.stop()
        phones.stop()
        beacons.stop()
        sweep?.invalidate(); sweep = nil
        discovering = false
        searchingLong = false
    }

    private func searchStarted() {
        let start = Date()
        discoveryStarted = start
        searchingLong = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, self.discovering, self.discoveryStarted == start else { return }
            self.animate { self.searchingLong = true }
        }
    }

    var canAskForBluetooth: Bool { CBManager.authorization == .notDetermined }
    func requestBluetooth() { beacons.start(prompt: true); bluetoothNote = nil }

    func rescan() {
        guard discovering else { discover(seconds: 20); return }
        lan.stop(); phones.stop(); beacons.stop()
        searchStarted()
        lan.start(); phones.start(); beacons.start(); refreshPaired()
    }

    private func found(lan f: CDPLANDiscovery.Found) {
        guard discovering else { return }
        upsert(name: f.name) { d in
            d.lanAddress = f.address; d.cdpType = f.type; d.seenOnLAN = Date()
        }
        if let i = remembered.firstIndex(where: { $0.id == DropDevice.key(f.name) }), remembered[i].lastIP != f.address {
            remembered[i].lastIP = f.address
            lan.setKnownAddresses(remembered.compactMap(\.lastIP))
        }
    }

    private func found(beacon f: CDPBeaconScanner.Found) {
        guard discovering else { return }
        // Beacons carry at most ~17 bytes of the name; match a LAN entry by prefix.
        if let i = devices.firstIndex(where: { !$0.isPhone && ($0.beaconAddress == f.address || ($0.name.hasPrefix(f.name) && f.name.count >= 6)) }) {
            devices[i].beaconAddress = f.address
            devices[i].seenOnBluetooth = Date()
            if devices[i].cdpType == nil { devices[i].cdpType = f.type }
            return
        }
        upsert(name: f.name) { d in d.beaconAddress = f.address; d.cdpType = d.cdpType ?? f.type; d.seenOnBluetooth = Date() }
    }

    /// Everything offering Quick Share right now. Phones say when they leave,
    /// so there is nothing to expire.
    private func found(phones found: [QuickShareDiscovery.Found]) {
        phonesInSight = found
        let invite = phoneInvite?.invite
        let found = silentPhones.filter(found) { invite?.match($0) != nil }
        var fresh: [DropDevice] = [], scanned: [DropDevice] = []
        for f in found {
            let match = invite?.match(f.advert)
            var name = f.advert.name
            if case .hidden(let secret) = match { name = secret }
            // Hidden phones stay out of sight unless they scanned this Mac's code.
            // PCs and Macs running a Quick Share app aren't phones.
            guard let name, match != nil || [.phone, .tablet, .foldable, .unknown].contains(f.advert.kind) else { continue }
            let d = DropDevice(phone: f.id, name: name, kind: f.advert.kind, endpoint: f.endpoint)
            fresh.append(d)
            if match != nil { scanned.append(d) }
        }
        let next = devices.filter { d in !d.isPhone || (!fresh.contains { $0.id == d.id } && transfers.contains { $0.active && $0.device.id == d.id }) } + fresh
        if next.count != devices.count || fresh.contains(where: { !devices.contains($0) }) {
            animate { devices = next; sortDevices() }
        }
        // Two answers to one code means one of them is copying the other. The
        // person picks, and the phone they're holding asks before it takes anything.
        if scanned.count > 1 { closeInvite() } else if let phone = scanned.first { send(to: phone, method: .quickShare, invite: invite) }
    }

    private func upsert(name: String, _ change: (inout DropDevice) -> Void) {
        let key = DropDevice.key(name)
        if let i = devices.firstIndex(where: { $0.id == key }) {
            change(&devices[i])
        } else {
            var d = DropDevice(id: key, name: name)
            change(&d)
            animate { devices.append(d); sortDevices() }
        }
    }

    private func refreshPaired() {
        guard DropSettings.bluetoothPush, CBManager.authorization == .allowedAlways else {
            devices = devices.compactMap { d in
                var d = d
                d.pairedAddress = nil
                return d.nearbyMethods.isEmpty ? nil : d
            }
            return
        }
        for p in DropBluetoothDevices.pairedComputers() {
            if let i = devices.firstIndex(where: { !$0.isPhone && ($0.pairedAddress == p.address || $0.beaconAddress == p.address || $0.name.caseInsensitiveCompare(p.name) == .orderedSame) }) {
                devices[i].pairedAddress = p.address
            } else {
                upsert(name: p.name) { $0.pairedAddress = p.address }
            }
        }
    }

    /// Forget network/Bluetooth sightings that have gone quiet.
    private func expire() {
        let now = Date()
        var changed = false
        for i in devices.indices {
            if devices[i].lanAddress != nil && now.timeIntervalSince(devices[i].seenOnLAN) > 12 { devices[i].lanAddress = nil; changed = true }
            if devices[i].beaconAddress != nil && now.timeIntervalSince(devices[i].seenOnBluetooth) > 30 { devices[i].beaconAddress = nil; changed = true }
        }
        if changed {
            animate { devices.removeAll { d in d.methods.isEmpty && !transfers.contains(where: { t in t.active && t.device.id == d.id }) } }
        }
    }

    private func sortDevices() {
        let known = Set(remembered.map(\.id))
        devices.sort { a, b in
            let k = (known.contains(a.memoryKey), known.contains(b.memoryKey))
            if k.0 != k.1 { return k.0 }
            if a.fast != b.fast { return a.fast }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    // MARK: whose devices are listed

    func isRemembered(_ d: DropDevice) -> Bool { remembered.contains { $0.id == d.memoryKey } }
    /// The devices to offer.
    var offered: [DropDevice] {
        let knownOnly = DropSettings.knownOnly
        return devices.filter { hidden[$0.memoryKey] == nil && (!knownOnly || isRemembered($0)) }
    }
    func hide(_ d: DropDevice) { animate { hidden[d.memoryKey] = d.name }; save() }
    func unhide(_ key: String) { animate { hidden[key] = nil }; save() }

    /// Remembered devices that aren't around right now.
    var absentRemembered: [RememberedDevice] {
        remembered.filter { r in hidden[r.id] == nil && !devices.contains { $0.memoryKey == r.id } }.sorted { $0.lastUsed > $1.lastUsed }
    }

    // MARK: sending

    func plan(for d: DropDevice, forced: DropMethod?) -> [DropMethod] { d.plan(forced: forced, preference: DropSettings.preference) }

    @discardableResult
    func send(to device: DropDevice, method forced: DropMethod? = nil, urls given: [URL]? = nil, invite: QuickShareInvite? = nil) -> Bool {
        guard DropSettings.isEnabled else { return false }
        closeInvite()
        let urls = given ?? staged
        guard !urls.isEmpty else { return false }
        let plan = plan(for: device, forced: forced)
        guard let first = plan.first else {
            lastError = DropSettings.preference == .automatic ? "\(device.name) can't be reached right now." : "\(device.name) can't be reached the way you chose in Settings."
            return false
        }
        lastError = nil
        let t = DropTransfer(device: device, urls: urls, method: first, forced: forced)
        animate {
            transfers.insert(t, at: 0)
            if given == nil { staged.removeAll() }
            while transfers.count > 6, let i = transfers.lastIndex(where: { !$0.active }) { transfers.remove(at: i) }
        }
        loadThumbnail(t)
        t.task = Task { await run(t, plan: plan, invite: invite) }
        startTicker()
        return true
    }

    func cancel(_ t: DropTransfer) {
        t.cancelAction?()
        t.task?.cancel()
        if t.phase == .preparing || t.phase == .connecting { finish(t, .cancelled) }
    }

    func retry(_ t: DropTransfer) {
        let current = devices.first { $0.id == t.device.id }
        if t.device.isPhone, current == nil {
            // It has hidden again, under a new ID next time. Another scan finds it.
            guard stage(t.urls) else { return }
            dismiss(t)
            invitePhone()
            return
        }
        if send(to: current ?? t.device, method: t.forcedMethod, urls: t.urls) { dismiss(t) }
    }

    func dismiss(_ t: DropTransfer) {
        animate { transfers.removeAll { $0 === t } }
        tidyKeptFiles()
    }

    // MARK: phones

    /// Shows a code for a phone to scan. Scanning makes the phone visible to
    /// this Mac, and the staged files go over as soon as it appears.
    func invitePhone() {
        guard DropSettings.isEnabled, !staged.isEmpty, phoneInvite == nil else { return }
        let invite = QuickShareInvite()
        lastError = nil
        inviteDemand = beginDiscovery()
        animate {
            phoneInvite = DropPhoneInvite(invite: invite, qr: DropLinkServer.qrImage(for: invite.url, size: 100))
            guide = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in
            if self?.phoneInvite?.invite.url == invite.url { self?.closeInvite() }
        }
    }

    func closeInvite() {
        guard phoneInvite != nil else { return }
        animate { phoneInvite = nil }
        if let inviteDemand { endDiscovery(inviteDemand) }
        inviteDemand = nil
        NotchService.shared.dropInteractionEnded()
    }

    private func run(_ t: DropTransfer, plan: [DropMethod], invite: QuickShareInvite?) async {
        do {
            let prepared = try await prepare(t.urls, id: t.id, phone: t.device.isPhone)
            t.names = prepared.map(\.name)
            t.totalBytes = prepared.reduce(0) { $0 + $1.size }
            for (i, method) in plan.enumerated() {
                try Task.checkCancellation()
                t.method = method
                setPhase(t, .connecting)
                do {
                    switch method {
                    case .wifi, .bluetooth: try await runNearby(t, files: prepared, method: method)
                    case .bluetoothPush: try await runPush(t, files: prepared)
                    case .quickShare: try await runQuickShare(t, files: prepared, invite: invite)
                    case .link: break
                    }
                    finish(t, .done)
                    break
                } catch {
                    // Only fall back if the PC was never asked.
                    let asked = t.phase == .waiting || t.phase == .sending
                    if asked || error is CancellationError || (error as? DropError) == .cancelled || i == plan.count - 1 { throw error }
                    t.note = "\(method.title) didn't connect, trying \(plan[i + 1].title)…"
                }
            }
        } catch is CancellationError {
            finish(t, .cancelled)
        } catch let e as DropError {
            switch e {
            case .cancelled: finish(t, .cancelled)
            case .declined: t.trouble = t.method == .bluetoothPush ? .push : .declined; finish(t, .declined)
            default:
                t.trouble = .from(e, method: t.method, during: t.phase.stage)
                finish(t, .failed(e.localizedDescription))
            }
        } catch {
            t.trouble = .from(error, method: t.method, during: t.phase.stage)
            finish(t, .failed(error.localizedDescription))
        }
        cleanup(t.id)
    }

    private func runQuickShare(_ t: DropTransfer, files: [DropSendFile], invite: QuickShareInvite?) async throws {
        guard let phone = (devices.first { $0.id == t.device.id } ?? t.device).phone else { throw DropError.unreachable("\(t.device.name) isn't on this network.") }
        let link: TCPLink
        do {
            link = try await TCPLink.connect(to: phone.endpoint, name: t.device.name, timeout: 8, queue: DispatchQueue(label: "com.vorssaint.drop.tcp"),
                                             refused: "The phone refused the connection.")
        } catch {
            if (error as? DropError) != .cancelled { silentPhones.add(String(t.device.id.dropFirst("phone:".count))) }
            throw error
        }
        let counter = t.counter
        let sender = QuickShareSender(link: link, name: DropModel.macName, files: files, invite: invite) { event in
            switch event {
            case .progress(let b): counter.set(b)
            case .pin(let pin): Task { @MainActor in t.pin = pin }
            case .waitingForAcceptance: Task { @MainActor in DropModel.shared.setPhase(t, .waiting) }
            case .accepted: Task { @MainActor in DropModel.shared.setPhase(t, .sending) }
            default: break
            }
        }
        try await sender.run()
        remember(t.device, method: .quickShare)
    }

    private func runNearby(_ t: DropTransfer, files: [DropSendFile], method: DropMethod) async throws {
        let device = t.device
        let current = devices.first { $0.id == device.id } ?? device
        let link: DropLink
        if method == .wifi {
            guard let host = current.lanAddress ?? device.lanAddress else { throw DropError.unreachable("\(device.name) isn't on this network.") }
            link = try await TCPLink.connect(host: host, port: current.lanPort, timeout: 4, queue: DispatchQueue(label: "com.vorssaint.drop.tcp"))
        } else {
            guard let addr = current.beaconAddress ?? device.beaconAddress else { throw DropError.unreachable("\(device.name) isn't in Bluetooth range.") }
            let raw = withUnsafeBytes(of: UUID(uuidString: CDP.rfcommServiceUUID)!.uuid) { Data($0) }
            link = try await RFCOMMLink.open(address: addr, service: IOBluetoothSDPUUID(data: raw), timeout: 15)
        }
        let counter = t.counter
        let sender = NearShareSender(link: link, identity: identity, files: files) { event in
            switch event {
            case .progress(let b): counter.set(b)
            case .waitingForAcceptance: Task { @MainActor in DropModel.shared.setPhase(t, .waiting) }
            case .accepted: Task { @MainActor in DropModel.shared.setPhase(t, .sending) }
            case .transportChanged: Task { @MainActor in t.method = .wifi; t.note = "Moved to Wi-Fi for speed" }
            default: break
            }
        }
        if method == .bluetooth { t.note = "Slow over Bluetooth. For Wi-Fi speed, join the Mac's Wi-Fi and set it to Private on the PC" }
        try await sender.run()
        remember(device, method: t.method, fingerprint: sender.peerCertificate.map(CDPIdentity.fingerprint), ip: sender.peerNetworkHost, on: t)
    }

    private func runPush(_ t: DropTransfer, files: [DropSendFile]) async throws {
        guard let addr = (devices.first { $0.id == t.device.id } ?? t.device).pairedAddress else { throw DropError.unreachable("\(t.device.name) isn't paired with this Mac.") }
        let link = try await RFCOMMLink.open(address: addr, service: IOBluetoothSDPUUID(uuid16: 0x1105), timeout: 15)
        let client = OBEXPushClient(link: link)
        t.cancelAction = { client.cancel() }
        t.note = "On the PC, open Bluetooth › Send or receive files › Receive files"
        try await client.connect()
        setPhase(t, .waiting)
        var base: UInt64 = 0
        for f in files {
            try Task.checkCancellation()
            let counter = t.counter
            let start = base
            try await client.put(f) { sent in
                counter.set(start + sent)
                if sent > 0 { Task { @MainActor in if t.phase == .waiting { DropModel.shared.setPhase(t, .sending) } } }
            }
            base += f.size
        }
        await client.disconnect()
        remember(t.device, method: .bluetoothPush)
    }

    /// Opens every file for reading. Android rebuilds folders by itself; for
    /// everyone else they become a temporary .zip, since Nearby sharing only
    /// carries files.
    private func prepare(_ urls: [URL], id: UUID, phone: Bool) async throws -> [DropSendFile] {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(DropModel.archivePrefix + id.uuidString, isDirectory: true)
        // Known before any archive is written, so a failure halfway is cleaned up too.
        tempDirs[id] = temp
        let entries: [DropFolder.Entry] = try await Task.detached(priority: .userInitiated) {
            var out: [DropFolder.Entry] = []
            for u in urls {
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir) else { throw DropError.io("\(u.lastPathComponent) was moved or deleted.") }
                if isDir.boolValue {
                    if phone, let entries = DropFolder.entries(of: u) { out += entries; continue }
                    // Two folders can share a name; each archive gets a folder of its own.
                    let dir = temp.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                    let zip = dir.appendingPathComponent(u.lastPathComponent + ".zip")
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                    p.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", u.path, zip.path]
                    try p.run(); p.waitUntilExit()
                    guard p.terminationStatus == 0 else { throw DropError.io("Couldn't package the folder \(u.lastPathComponent).") }
                    out.append(.init(url: zip))
                } else {
                    // Android turns the whole send away over one empty file.
                    if phone, DropModel.size(of: u) == 0 { throw DropError.io("\(u.lastPathComponent) is empty, and Android doesn't take empty files.") }
                    out.append(.init(url: u))
                }
            }
            return out
        }.value
        // Files inside folders already have names of their own.
        var loose = SafeName.unique(entries.filter { $0.folder == nil }.map(\.url.lastPathComponent)).makeIterator()
        return try entries.map { try DropSendFile(url: $0.url, name: $0.folder == nil ? loose.next()! : SafeName.file($0.url.lastPathComponent), folder: $0.folder) }
    }

    private func cleanup(_ id: UUID) {
        if let dir = tempDirs.removeValue(forKey: id) { try? FileManager.default.removeItem(at: dir) }
    }

    private var pageIsOpen: Bool {
        let notch = NotchService.shared
        return notch.expanded && !notch.showingSections && notch.selected == .drop
    }

    private func setPhase(_ t: DropTransfer, _ p: DropTransfer.Phase) {
        guard !t.phase.finished, t.phase != p else { return }
        animate { t.phase = p }
        if p == .waiting { t.waitingSince = Date() }
        if p == .sending { t.sendingSince = Date(); t.lastSample = (Date(), t.counter.get()) }
        if p == .waiting {
            notify("Waiting for \(t.device.name)", t.device.isPhone ? "Accept on the phone" + (t.pin.map { " · PIN \($0)" } ?? "") : "Accept on the PC to start", symbol: "hourglass", important: false)
        }
    }

    private func finish(_ t: DropTransfer, _ p: DropTransfer.Phase) {
        guard !t.phase.finished else { return }
        t.bytes = p == .done ? t.totalBytes : t.counter.get()
        t.finishedAt = Date()
        animate { t.phase = p }
        // A phone often leaves mid-send; its tile stayed only for this.
        if t.device.isPhone { found(phones: phonesInSight) }
        switch p {
        case .done:
            notify("Sent to \(t.device.name)", "\(t.names.count == 1 ? t.names[0] : "\(t.names.count) files") · \(DropFormat.bytes(t.totalBytes))", symbol: "checkmark.circle")
        case .declined: notify("\(t.device.name) declined", t.title, symbol: "xmark.circle")
        case .failed(let m): notify("Couldn't send to \(t.device.name)", m, symbol: "exclamationmark.triangle")
        default: break
        }
        // Finished rows tidy themselves away, once nobody is looking at them.
        if p == .done || p == .cancelled { retire(t, after: p == .done ? 8 : 3) }
    }

    private func retire(_ t: DropTransfer, after seconds: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.transfers.contains(where: { $0 === t }) else { return }
            if self.pageIsOpen, self.transfers.count == 1 { self.retire(t, after: 8) } else { self.dismiss(t) }
        }
    }

    /// The island says it, unless the page already shows it. Hidden, as in a
    /// full-screen app, what matters becomes an ordinary notification.
    private func notify(_ title: String, _ detail: String, symbol: String, important: Bool = true) {
        guard DropSettings.notices, !pageIsOpen else { return }
        let shown = NotchService.shared.show(NotchNotice(event: .drop, title: title, detail: detail, symbol: symbol))
        if !shown, important { Notifier.post(title: title, body: detail) }
    }

    private func remember(_ d: DropDevice, method: DropMethod, fingerprint: String? = nil, ip: String? = nil, on t: DropTransfer? = nil) {
        if let i = remembered.firstIndex(where: { $0.id == d.memoryKey }) {
            if let old = remembered[i].fingerprint, let fingerprint, old != fingerprint {
                t?.note = "This PC presented a different identity than last time."
            }
            remembered[i].lastUsed = Date(); remembered[i].lastMethod = method
            if let fingerprint { remembered[i].fingerprint = fingerprint }
            if let kind = d.phone?.kind { remembered[i].phoneKind = kind }
            if let t = d.cdpType { remembered[i].cdpType = t }
            if let ip = ip ?? d.lanAddress { remembered[i].lastIP = ip }
        } else {
            remembered.insert(RememberedDevice(id: d.memoryKey, name: d.name, cdpType: d.cdpType, lastMethod: method, lastUsed: Date(), fingerprint: fingerprint, lastIP: ip ?? d.lanAddress, phoneKind: d.phone?.kind), at: 0)
        }
        lan.setKnownAddresses(remembered.compactMap(\.lastIP))
        save()
    }

    func forget(_ id: String) {
        remembered.removeAll { $0.id == id }
        lan.setKnownAddresses(remembered.compactMap(\.lastIP))
        save()
    }

    // MARK: progress sampling (~12 Hz while something is moving)

    private func startTicker() {
        guard ticker == nil else { return }
        let t = Timer(timeInterval: 1.0 / 12, repeats: true) { _ in MainActor.assumeIsolated { DropModel.shared.tick() } }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func tick() {
        var anyActive = false
        let now = Date()
        for t in transfers where t.active {
            anyActive = true
            let b = t.counter.get()
            if b != t.bytes { t.bytes = b }
            if t.phase == .waiting, !t.waitingLong, let since = t.waitingSince, now.timeIntervalSince(since) > 10 {
                animate { t.waitingLong = true }
            }
            guard t.phase == .sending else { continue }
            guard let (date, last) = t.lastSample else { t.lastSample = (now, b); continue }
            let dt = now.timeIntervalSince(date)
            guard dt >= 0.4 else { continue }
            let inst = Double(b &- last) / dt
            t.speed = t.speed == 0 ? inst : t.speed * 0.65 + inst * 0.35
            t.lastSample = (now, b)
            if !t.slowGoing, t.method.fast, DropSettings.link, let since = t.sendingSince, now.timeIntervalSince(since) > 4, (t.eta ?? 0) > 60 {
                animate { t.slowGoing = true }
            }
        }
        if !anyActive { ticker?.invalidate(); ticker = nil }
    }

    private func loadThumbnail(_ t: DropTransfer) {
        guard let url = t.urls.first else { return }
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 68, height: 68), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { rep, _ in
            guard let img = rep?.nsImage else { return }
            Task { @MainActor in t.thumbnail = img }
        }
    }

    // MARK: download link

    func shareLink(urls given: [URL]? = nil) {
        guard DropSettings.isEnabled, DropSettings.link, !preparingLink else { return }
        let urls = given ?? staged
        guard !urls.isEmpty else { return }
        if link != nil { stopLink() }
        lastError = nil
        linkGeneration += 1
        preparingLink = true
        pendingLinkURLs = urls
        let generation = linkGeneration, id = UUID()
        Task {
            defer { preparingLink = false; pendingLinkURLs = []; tidyKeptFiles() }
            do {
                let files = try await prepare(urls, id: id, phone: false)
                guard generation == linkGeneration else { cleanup(id); return }
                let lifetime = DropSettings.linkMinutes * 60
                let url = try await server.start(files: files, lifetime: lifetime, owner: DropModel.macName)
                guard generation == linkGeneration else { server.stop(); cleanup(id); return }
                animate {
                    link = DropLinkState(url: url, qr: DropLinkServer.qrImage(for: url, size: 92), expires: Date().addingTimeInterval(lifetime),
                                         urls: urls, names: files.map(\.name), bytes: files.reduce(0) { $0 + $1.size })
                    // Files dropped meanwhile are not part of it and stay.
                    if given == nil { staged.removeAll { urls.contains($0) } }
                }
                linkTemp = id
            } catch {
                cleanup(id)
                if generation == linkGeneration { lastError = error.localizedDescription }
            }
        }
    }

    /// Stops a slow send and offers the same files as a link instead.
    func switchToLink(_ t: DropTransfer) {
        // Asked for first, so the files are spoken for when the send lets go.
        shareLink(urls: t.urls)
        cancel(t)
    }

    func stopLink() {
        linkGeneration += 1
        pendingLinkURLs = []
        server.stop()
        endLink()
    }

    private func endLink() {
        guard link != nil else { return }
        animate { link = nil }
        if let id = linkTemp { cleanup(id); linkTemp = nil }
        tidyKeptFiles()
    }

    private func linkEvent(_ e: DropLinkServer.Event) {
        switch e {
        case .downloaded:
            guard let link else { return }
            self.link?.downloads += 1
            notify("Downloaded", link.names.count == 1 ? link.names[0] : "\(link.names.count) files", symbol: "arrow.down.circle")
        case .ended: endLink()
        case .progress, .started: break
        }
    }

    // MARK: help

    func showGuide(_ trouble: DropTrouble, phone: Bool = false) {
        // Set first: closing the code asks whether the island may close too.
        animate { guide = trouble; guideForPhone = phone }
        closeInvite()
    }

    func closeGuide() {
        guard guide != nil else { return }
        animate { guide = nil }
        NotchService.shared.dropInteractionEnded()
    }

    /// Done on the other device: retry the send that failed, or look again.
    func tryAfterGuide() {
        closeGuide()
        if let t = transfers.first(where: { $0.trouble != nil }) { retry(t) } else { rescan() }
    }

    // MARK: persistence

    private struct Store: Codable {
        var remembered: [RememberedDevice]
        var hidden: [String: String]
    }

    private static var storeURL: URL? { PrivateFileStore.containerURL?.appendingPathComponent("Drop/devices.json") }

    private func load() {
        guard let url = DropModel.storeURL, let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(Store.self, from: data) else { return }
        remembered = s.remembered
        hidden = s.hidden
        lan.setKnownAddresses(remembered.compactMap(\.lastIP))
    }

    private func save() {
        guard let url = DropModel.storeURL, let data = try? JSONEncoder().encode(Store(remembered: remembered, hidden: hidden)),
              PrivateFileStore.createDirectory(at: url.deletingLastPathComponent()) else { return }
        PrivateFileStore.write(data, to: url)
    }

    nonisolated static func size(of url: URL) -> UInt64 {
        guard let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey]) else { return 0 }
        guard v.isDirectory == true else { return UInt64(v.fileSize ?? 0) }
        var sum: UInt64 = 0
        let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
        while let f = e?.nextObject() as? URL { sum += UInt64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return sum
    }
}

private extension DropTransfer.Phase {
    var stage: DropStage {
        switch self {
        case .preparing: return .preparing
        case .waiting: return .waiting
        case .sending: return .sending
        default: return .connecting
        }
    }
}

/// A screenshot's thumbnail hands over a temporary file that can vanish a
/// moment later. Drop keeps a copy of those until the send is over. That copy
/// may be the only one, so it goes to the Trash rather than being deleted.
enum DropKeptFiles {
    private static var folder: URL? { PrivateFileStore.containerURL?.appendingPathComponent("Drop/Files", isDirectory: true) }

    /// The file to send: itself, or a copy when it won't be around for long.
    /// Nil when it's already gone.
    static func keep(_ url: URL) -> URL? {
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let folder, isTemporary(url) else { return url }
        let dir = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let copy = dir.appendingPathComponent(url.lastPathComponent)
        guard PrivateFileStore.createDirectory(at: dir), (try? FileManager.default.copyItem(at: url, to: copy)) != nil else { return nil }
        return copy
    }

    /// In a folder macOS or an app cleans up on its own.
    static func isTemporary(_ url: URL) -> Bool {
        let path = url.resolvingSymlinksInPath().path
        let temp = URL(fileURLWithPath: NSTemporaryDirectory()).resolvingSymlinksInPath().path
        return [temp, "/tmp", "/private/tmp", "/var/folders", "/private/var/folders"].contains { root in
            path.hasPrefix(root.hasSuffix("/") ? root : root + "/")
        } || path.contains("/TemporaryItems/")
    }

    /// Lets go of every copy no send needs any more.
    static func tidy(keeping used: Set<URL>) {
        guard let folder, let dirs = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        let names = Set(used.map { $0.deletingLastPathComponent().lastPathComponent })
        for dir in dirs where !names.contains(dir.lastPathComponent) {
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            let trashed = files.allSatisfy { (try? FileManager.default.trashItem(at: $0, resultingItemURL: nil)) != nil }
            if trashed { try? FileManager.default.removeItem(at: dir) }
        }
    }
}
