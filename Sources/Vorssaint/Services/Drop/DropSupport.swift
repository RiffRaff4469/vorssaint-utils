// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from Veylit Drop, Copyright (c) 2026 Veylit contributors, MIT License.
// The full notice is in Resources/Drop/LICENSE-Veylit.txt.
//
// Drop — devices, transports and the help that goes with them. Pure logic,
// kept apart from the model so Tests/Drop can check it without the app.

import Foundation
import Network

enum DropMethod: String, Codable, CaseIterable, Identifiable {
    case wifi, bluetooth, bluetoothPush, link, quickShare
    var id: String { rawValue }
    var title: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .bluetooth: return "Bluetooth"
        case .bluetoothPush: return "Bluetooth file transfer"
        case .link: return "Download link"
        case .quickShare: return "Quick Share"
        }
    }
    var short: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .bluetooth: return "Bluetooth"
        case .bluetoothPush: return "Bluetooth · slow"
        case .link: return "Link"
        case .quickShare: return "Wi-Fi"
        }
    }
    var symbol: String {
        switch self {
        case .wifi, .quickShare: return "wifi"
        case .bluetooth, .bluetoothPush: return "antenna.radiowaves.left.and.right"
        case .link: return "link"
        }
    }
    /// Goes over the local network, straight to the device.
    var fast: Bool { self == .wifi || self == .quickShare }
}

enum DropPreference: String, CaseIterable, Identifiable {
    case automatic, wifi, bluetooth
    var id: String { rawValue }
    var title: String {
        switch self {
        case .automatic: return "Automatic (fastest)"
        case .wifi: return "Wi-Fi and Ethernet only"
        case .bluetooth: return "Bluetooth only"
        }
    }
}

// MARK: - Devices

struct DropDevice: Identifiable, Equatable {
    let id: String
    var name: String
    var cdpType: Int?
    var lanAddress: String?
    var lanPort: UInt16 = CDP.tcpPort
    var beaconAddress: String?
    var pairedAddress: String?
    /// Set for a device found through Quick Share, which has none of the above.
    var phone: Phone?
    var seenOnLAN = Date.distantPast
    var seenOnBluetooth = Date.distantPast

    struct Phone: Equatable { var endpoint: NWEndpoint, kind: QuickShareAdvert.Kind }

    static func key(_ name: String) -> String { "pc:" + name.lowercased().trimmingCharacters(in: .whitespaces) }

    init(id: String, name: String) { self.id = id; self.name = name }

    /// Phones pick a new ID each time they show themselves, so two with the
    /// same name stay apart.
    init(phone id: String, name: String, kind: QuickShareAdvert.Kind, endpoint: NWEndpoint) {
        self.init(id: "phone:" + id, name: name)
        phone = Phone(endpoint: endpoint, kind: kind)
    }

    var isPhone: Bool { phone != nil }
    /// What the device is remembered by.
    var memoryKey: String { isPhone ? "phone:" + name.lowercased() : id }

    var nearbyMethods: [DropMethod] {
        if isPhone { return [.quickShare] }
        var m: [DropMethod] = []
        if lanAddress != nil { m.append(.wifi) }
        if beaconAddress != nil { m.append(.bluetooth) }
        return m
    }
    var methods: [DropMethod] { nearbyMethods + (pairedAddress != nil ? [.bluetoothPush] : []) }

    /// What the device said it is. Only CDP self-reports a type; a paired
    /// Bluetooth computer could be anything.
    var kind: String {
        if let phone { return phone.kind.label }
        if let t = cdpType { return DropDeviceInfo.describe(type: t).label }
        return "Paired computer"
    }
    var symbol: String { phone?.kind.symbol ?? cdpType.map { DropDeviceInfo.describe(type: $0).symbol } ?? "desktopcomputer" }
    var fast: Bool { lanAddress != nil || isPhone }

    /// The order to try, honouring the person's preference.
    func plan(forced: DropMethod?, preference: DropPreference) -> [DropMethod] {
        if let forced { return methods.contains(forced) ? [forced] : [] }
        if isPhone { return preference == .bluetooth ? [] : [.quickShare] }
        switch preference {
        case .automatic: return nearbyMethods.isEmpty ? (pairedAddress != nil ? [.bluetoothPush] : []) : nearbyMethods
        case .wifi: return lanAddress != nil ? [.wifi] : []
        case .bluetooth: return beaconAddress != nil ? [.bluetooth] : (pairedAddress != nil ? [.bluetoothPush] : [])
        }
    }
}

struct RememberedDevice: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var cdpType: Int?
    var lastMethod: DropMethod
    var lastUsed: Date
    var fingerprint: String?
    /// Last network address the PC answered on; probed directly next time.
    var lastIP: String?
    /// Set for phones and tablets reached through Quick Share.
    var phoneKind: QuickShareAdvert.Kind?

    var isPhone: Bool { phoneKind != nil }
    var symbol: String { phoneKind?.symbol ?? cdpType.map { DropDeviceInfo.describe(type: $0).symbol } ?? "desktopcomputer" }
    var kind: String? { phoneKind?.label ?? cdpType.map { DropDeviceInfo.describe(type: $0).label } }
}

// MARK: - Folders and formatting

/// A folder as the files inside it, each knowing where it sat.
enum DropFolder {
    struct Entry { let url: URL; var folder: String? }

    /// Nil when a phone couldn't rebuild the folder exactly: empty files and
    /// folders, links, app bundles, or more files than one send should list.
    /// Those travel as a .zip instead, so nothing goes missing quietly.
    static func entries(of root: URL, limit: Int = 500) -> [Entry]? {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isPackageKey, .fileSizeKey]
        func walk(_ dir: URL, _ path: String) -> [Entry]? {
            guard (try? dir.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true,
                  let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys) else { return nil }
            var out: [Entry] = []
            for u in items.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) where u.lastPathComponent != ".DS_Store" {
                guard let v = try? u.resourceValues(forKeys: Set(keys)) else { return nil }
                if v.isDirectory == true {
                    guard let inner = walk(u, path + "/" + SafeName.file(u.lastPathComponent)) else { return nil }
                    out += inner
                } else {
                    guard v.isRegularFile == true, (v.fileSize ?? 0) > 0 else { return nil }
                    out.append(Entry(url: u, folder: path))
                }
                if out.count > limit { return nil }
            }
            return out.isEmpty ? nil : out
        }
        return walk(root, SafeName.file(root.lastPathComponent))
    }
}

enum DropFormat {
    static func bytes(_ b: UInt64) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file) }
    static func speed(_ bps: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(bps), countStyle: .file) + "/s" }
    static func duration(_ s: Double) -> String {
        if s < 1 { return "under a second" }
        if s < 60 { return "\(Int(s.rounded())) s" }
        let m = Int(s) / 60
        return m < 60 ? "\(m) min \(Int(s) % 60) s" : "\(m / 60) h \(m % 60) min"
    }
    static func eta(_ s: Double) -> String {
        if s < 60 { return "\(max(1, Int(s.rounded()))) s left" }
        if s < 3600 { return "\(Int(s / 60) + 1) min left" }
        return "\(Int(s / 3600)) h \(Int(s.truncatingRemainder(dividingBy: 3600) / 60)) min left"
    }
}

// MARK: - Help

/// Whose settings to describe.
enum DropSystem: Int, CaseIterable, Identifiable {
    case windows11 = 11, windows10 = 10, android = 0
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .windows11: return "Windows 11"
        case .windows10: return "Windows 10"
        case .android: return "Android"
        }
    }
    static let windows: [DropSystem] = [.windows11, .windows10]
}

/// How far a send had come when it failed.
enum DropStage { case preparing, connecting, waiting, sending }

/// What went wrong, or `setup` when someone just wants the steps.
enum DropTrouble: Equatable {
    case setup, notFound, unreachable, refused, declined, slow, dropped, push

    func title(on system: DropSystem) -> String {
        if system == .android {
            switch self {
            case .setup: return "Send to an Android phone"
            case .notFound: return "Phone not showing up?"
            case .unreachable: return "The phone didn't answer"
            case .refused: return "The phone turned this Mac away"
            case .declined: return "Can't see the request on the phone?"
            case .slow, .dropped, .push: return "The connection dropped"
            }
        }
        switch self {
        case .setup: return "Get your PC ready"
        case .notFound: return "PC not showing up?"
        case .unreachable: return "The PC didn't answer"
        case .refused: return "The PC turned this Mac away"
        case .declined: return "Can't see the request on the PC?"
        case .slow: return "Make it faster with Wi-Fi"
        case .dropped: return "The connection dropped"
        case .push: return "The PC wasn't ready to receive"
        }
    }

    /// Short enough for a transfer's row; nil keeps the original message.
    func summary(on system: DropSystem) -> String? {
        switch self {
        case .unreachable, .dropped, .push: return title(on: system)
        case .refused where system == .android: return nil // The phone says why.
        case .refused: return "The PC refused the connection"
        default: return nil
        }
    }

    func steps(on system: DropSystem) -> [DropStep] {
        if system == .android {
            switch self {
            case .setup, .notFound: return [.scan, .phoneWiFi, .receiveScreen]
            case .unreachable, .refused: return [.phoneWiFi, .scan, .receiveScreen]
            case .declined: return [.unlock, .scan, .phoneWiFi]
            case .slow, .dropped, .push: return [.phoneAwake, .phoneWiFi, .scan]
            }
        }
        switch self {
        case .setup, .notFound, .refused: return [.sharing, .network, .together]
        case .unreachable: return [.network, .sharing, .together]
        case .declined: return [.prompt, .sharing, .network]
        case .slow: return [.network, .together, .sharing]
        case .dropped: return [.awake, .together, .network]
        case .push: return [.receive, .together, .sharing]
        }
    }

    /// Steps that depend on nothing that went wrong, so any system's fit.
    var general: Bool { self == .setup || self == .notFound }

    /// Which help fits a failed send. Nil when the other device has nothing to do with it
    /// (a file that moved, say).
    static func from(_ error: Error, method: DropMethod, during phase: DropStage) -> DropTrouble? {
        if case .io = error as? DropError, !(method == .quickShare && phase == .sending) { return nil }
        if phase == .preparing { return nil }
        // Full, or stopped by hand: the message says it all.
        if method == .quickShare, case .refused = error as? DropError, phase == .waiting || phase == .sending { return nil }
        if phase == .sending { return .dropped }
        if method == .bluetoothPush { return .push }
        if case .refused = error as? DropError { return .refused }
        return phase == .waiting ? .declined : .unreachable
    }
}

enum DropStep: Identifiable {
    case sharing, network, together, prompt, awake, receive
    case scan, phoneWiFi, receiveScreen, unlock, phoneAwake
    var id: Self { self }

    var symbol: String {
        switch self {
        case .sharing: return "square.and.arrow.up"
        case .network: return "lock.fill"
        case .together: return "wifi"
        case .prompt: return "bell.fill"
        case .awake: return "sun.max.fill"
        case .receive, .receiveScreen: return "tray.and.arrow.down.fill"
        case .scan: return "qrcode.viewfinder"
        case .phoneWiFi: return "wifi"
        case .unlock: return "lock.open.fill"
        case .phoneAwake: return "sun.max.fill"
        }
    }

    var title: String {
        switch self {
        case .sharing: return "Turn on Nearby sharing"
        case .network: return "Set the PC's network to Private"
        case .together: return "Use the same Wi-Fi"
        case .prompt: return "Look in the PC's notifications"
        case .awake: return "Keep the PC awake and close by"
        case .receive: return "Open Receive files first"
        case .scan: return "Scan the code with the phone's camera"
        case .phoneWiFi: return "Use the same Wi-Fi"
        case .receiveScreen: return "Or open Quick Share on the phone"
        case .unlock: return "Unlock the phone and look for Quick Share"
        case .phoneAwake: return "Keep the phone unlocked and close by"
        }
    }

    func detail(on system: DropSystem) -> String {
        let eleven = system == .windows11
        switch self {
        case .sharing: return eleven ? "Settings › System › Nearby sharing › Everyone nearby" : "Settings › System › Shared experiences › Everyone nearby"
        case .network: return eleven ? "Settings › Network & internet › Wi-Fi › your network › Private" : "Settings › Network & Internet › Wi-Fi › your network › Private"
        case .together: return "Same network on both, with Bluetooth on"
        case .prompt: return eleven ? "Click the clock at the bottom right, then Save" : "Open the action center at the bottom right, then Save"
        case .awake: return "Within about 10 metres (30 feet) of this Mac"
        case .receive: return "Bluetooth icon in the PC's taskbar › Receive a File"
        case .scan: return "Choose Android phone here, then tap the link the camera shows"
        case .phoneWiFi: return "Not a guest network: those keep devices from seeing each other"
        case .receiveScreen: return "On its Receive screen the phone shows up here by name"
        case .unlock: return "The request appears there or in the notifications. The PIN should match"
        case .phoneAwake: return "And stay on the Quick Share screen until it's done"
        }
    }
}
