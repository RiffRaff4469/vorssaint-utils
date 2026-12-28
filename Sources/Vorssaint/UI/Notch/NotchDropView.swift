// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// The layout follows Veylit Drop, Copyright (c) 2026 Veylit contributors, MIT
// License. The full notice is in Resources/Drop/LICENSE-Veylit.txt.

import AppKit
import SwiftUI

/// The page: what is going out, and the devices it can go to.
struct NotchDropView: View {
    static let tint = Color(.sRGB, red: 0.30, green: 0.62, blue: 1, opacity: 1)

    let size: CGSize
    @State private var discovery: Int?
    @Environment(\.notchSettingsPreview) private var preview

    var body: some View {
        if preview {
            // A preview must never search the network.
            NotchEmptyView(symbol: NotchModule.drop.symbol, message: FeatureStrings.notchDrop(L10n.shared.language).summary)
        } else {
            page
        }
    }

    private var page: some View {
        let model = DropModel.shared
        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 8) {
                if let trouble = model.guide {
                    NotchDropGuide(trouble: trouble)
                } else if let invite = model.phoneInvite {
                    NotchDropPhonePanel(invite: invite)
                } else if let link = model.link, model.staged.isEmpty, !model.transfers.contains(where: \.active) {
                    NotchDropLinkPanel(link: link)
                } else {
                    ForEach(model.transfers.prefix(2)) { NotchDropTransferRow(transfer: $0) }
                    if !model.staged.isEmpty || model.transfers.isEmpty {
                        NotchDropDevices(armed: !model.staged.isEmpty)
                    }
                    if let error = model.lastError {
                        Text(error).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(2)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: size.height, alignment: .topLeading)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchBand(leading: { NotchDropHeading() }, trailing: { NotchDropActions() })
        .onAppear { if discovery == nil { discovery = model.beginDiscovery() } }
        .onDisappear {
            if let discovery { model.endDiscovery(discovery) }
            discovery = nil
            model.closeGuide()
        }
    }
}

/// What waits to be sent, in the island's top row.
private struct NotchDropHeading: View {
    var body: some View {
        let model = DropModel.shared
        HStack(spacing: 6) {
            Image(systemName: NotchModule.drop.symbol).foregroundStyle(NotchDropView.tint).accessibilityHidden(true)
            if model.staged.isEmpty {
                Text(FeatureStrings.notchDrop(L10n.shared.language).title).fontWeight(.semibold)
            } else {
                Text(model.staged.count == 1 ? model.staged[0].lastPathComponent : "\(model.staged.count) items")
                    .fontWeight(.semibold).truncationMode(.middle)
                if model.stagedBytes > 0 {
                    Text(DropFormat.bytes(model.stagedBytes)).foregroundStyle(.secondary).monospacedDigit().layoutPriority(1)
                }
            }
        }
        .lineLimit(1)
        .font(.system(size: 12))
        .foregroundStyle(.white.opacity(0.85))
        .help(model.staged.map(\.lastPathComponent).prefix(12).joined(separator: "\n"))
    }
}

private struct NotchDropActions: View {
    var body: some View {
        let model = DropModel.shared
        HStack(spacing: 2) {
            if model.preparingLink || (model.discovering && !model.searchingLong) {
                ProgressView().controlSize(.small).scaleEffect(0.8).frame(width: 28, height: 28)
            } else {
                NotchIconButton(symbol: "arrow.clockwise", title: "Look for devices again") { model.rescan() }
            }
            NotchIconButton(symbol: "questionmark.circle", title: "How to set up the other device", selected: model.guide != nil) {
                if model.guide == nil { model.showGuide(.setup) } else { model.closeGuide() }
            }
            if !model.staged.isEmpty {
                NotchIconButton(symbol: "xmark", title: "Clear these files") { model.clearStaged() }
            }
        }
    }
}

// MARK: - Devices

private struct NotchDropDevices: View {
    let armed: Bool

    var body: some View {
        let model = DropModel.shared
        let offered = model.offered
        VStack(alignment: .leading, spacing: 8) {
            Text(armed ? "Send to" : "Drag files onto the island, then choose Drop")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 6) {
                    if DropSettings.link, model.linkIsBest { linkTile(best: true) }
                    ForEach(offered) { NotchDropDeviceTile(device: $0, armed: armed) }
                    ForEach(model.absentRemembered.prefix(offered.isEmpty ? 2 : 1)) { absentTile($0) }
                    phoneTile
                    if DropSettings.link, !model.linkIsBest { linkTile(best: false) }
                    if offered.isEmpty { hint.padding(.leading, 6) }
                }
            }
            .scrollIndicators(.never)
            .notchScrollEdgeFade(.horizontal)
        }
    }

    private var phoneTile: some View {
        NotchDropTile(symbol: "smartphone", title: "Android phone", detail: "Scan to send") { DropModel.shared.invitePhone() }
            .disabled(!armed)
            .help("Show a code to scan with the phone's camera. Uses Android's own Quick Share, so there is nothing to install.")
    }

    private func linkTile(best: Bool) -> some View {
        NotchDropTile(symbol: "qrcode", title: "Link", detail: best ? "Fastest" : "Any browser", highlighted: best) { DropModel.shared.shareLink() }
            .disabled(!armed || DropModel.shared.preparingLink)
            .help("Makes a download link for a device on this network. It opens in any browser and expires after 15 minutes.")
    }

    /// Sent to before, but not around right now. A phone never is until it
    /// scans, so its tile goes straight to the code.
    private func absentTile(_ device: RememberedDevice) -> some View {
        let scans = device.isPhone && armed
        return NotchDropTile(symbol: device.symbol, title: device.name, detail: scans ? "Scan to send" : "Not nearby", dimmed: true) {
            if scans { DropModel.shared.invitePhone() } else { DropModel.shared.showGuide(.notFound, phone: device.isPhone) }
        }
        .help(scans ? "Show a code for \(device.name) to scan." : "\(device.name) isn't nearby. Click for what to check.")
    }

    private var hint: some View {
        let model = DropModel.shared
        return VStack(alignment: .leading, spacing: 4) {
            Text(model.searchingLong ? "Nothing found yet" : "Looking for devices…").font(.system(size: 12, weight: .semibold))
            Text(model.networkNote ?? model.bluetoothNote ?? (model.searchingLong
                ? "For a phone, choose Android phone. A PC's Wi-Fi is often set to Public, which hides it."
                : "Windows PCs need two settings first. Android phones just scan a code."))
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                NotchDropChip("Show Me How") { model.showGuide(model.searchingLong ? .notFound : .setup) }
                if model.bluetoothNote != nil, model.canAskForBluetooth {
                    NotchDropChip("Allow Bluetooth") { model.requestBluetooth() }
                }
            }
        }
        .frame(width: 240, alignment: .leading)
    }
}

private struct NotchDropDeviceTile: View {
    let device: DropDevice
    let armed: Bool

    var body: some View {
        let model = DropModel.shared
        let busy = model.transfers.contains { $0.active && $0.device.id == device.id }
        let method = model.plan(for: device, forced: nil).first
        NotchDropTile(symbol: device.symbol, title: device.name, detail: busy ? "Sending" : method?.short ?? "Unavailable",
                      highlighted: method?.fast == true) { model.send(to: device) }
            .disabled(!armed || method == nil || busy)
            .help("\(device.name) · \(device.kind)\(model.isRemembered(device) ? " · sent before" : "")\nNot yours? Right-click to hide it.")
            .contextMenu {
                Text(device.kind)
                ForEach(device.methods) { method in
                    Button("Send with \(method.title)") { model.send(to: device, method: method) }.disabled(!armed || busy)
                }
                Divider()
                Button("Hide This Device") { model.hide(device) }
                if model.isRemembered(device) { Button("Forget This Device") { model.forget(device.memoryKey) } }
                Divider()
                NotchIslandContextMenu()
            }
    }
}

private struct NotchDropTile: View {
    let symbol: String
    let title: String
    let detail: String
    var highlighted = false
    var dimmed = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white.opacity(dimmed ? 0.45 : 0.9))
                    .frame(width: 44, height: 40)
                    .background(.white.opacity(dimmed ? 0.03 : 0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                Text(title).font(.system(size: 11, weight: .medium)).truncationMode(.middle)
                    .foregroundStyle(.white.opacity(dimmed ? 0.55 : 0.9))
                Text(detail).font(.system(size: 10)).foregroundStyle(highlighted ? AnyShapeStyle(NotchDropView.tint) : AnyShapeStyle(.secondary))
            }
            .lineLimit(1)
            .frame(width: 90)
            .padding(.vertical, 6)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityAddTraits(.isButton)
    }
}

/// A small worded button inside a row.
private struct NotchDropChip: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1).fixedSize()
                .padding(.horizontal, 10).frame(height: 24)
                .background(.white.opacity(0.10), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 12))
    }
}

// MARK: - Transfers

private struct NotchDropTransferRow: View {
    let transfer: DropTransfer

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let image = transfer.thumbnail { Image(nsImage: image).resizable().scaledToFill() }
                else if let url = transfer.urls.first { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().scaledToFit() }
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(transfer.title).font(.system(size: 12, weight: .semibold)).truncationMode(.middle)
                Text(detail).font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(failed ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                if transfer.active { NotchMeter(value: transfer.progress, height: 4, tint: NotchDropView.tint) }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            actions
        }
        .frame(minHeight: 46)
        .help(transfer.note ?? "")
    }

    private var failed: Bool {
        switch transfer.phase { case .failed, .declined: return true; default: return false }
    }

    private var detail: String {
        let name = transfer.device.name
        switch transfer.phase {
        case .preparing: return "Preparing…"
        case .connecting:
            if let note = transfer.note, note.hasSuffix("…") { return note }
            return "Connecting to \(name)…"
        case .waiting:
            if transfer.method == .bluetoothPush { return "On the PC: Bluetooth icon › Receive a File" }
            if let pin = transfer.pin { return "Accept on \(name) · PIN \(pin)" }
            return transfer.waitingLong ? "No answer yet. Check \(name)'s notifications" : "Waiting for \(name) to accept…"
        case .sending:
            var parts = ["\(DropFormat.bytes(transfer.bytes)) of \(DropFormat.bytes(transfer.totalBytes))"]
            if transfer.speed > 0 { parts.append(DropFormat.speed(transfer.speed)) }
            if let eta = transfer.eta { parts.append(DropFormat.eta(eta)) }
            return parts.joined(separator: " · ")
        case .done:
            let seconds = transfer.sendingSince.map { (transfer.finishedAt ?? Date()).timeIntervalSince($0) } ?? 0
            return "Sent to \(name) · \(DropFormat.bytes(transfer.totalBytes)) in \(DropFormat.duration(seconds))"
        case .declined: return "\(name) declined"
        case .cancelled: return "Cancelled"
        case .failed(let message): return transfer.trouble?.summary(on: transfer.device.isPhone ? .android : .windows11) ?? message
        }
    }

    @ViewBuilder private var actions: some View {
        let model = DropModel.shared
        HStack(spacing: 4) {
            switch transfer.phase {
            case .failed, .declined:
                if let trouble = transfer.trouble { helpChip("Fix This", trouble) }
                NotchIconButton(symbol: "arrow.clockwise", title: "Try again") { model.retry(transfer) }
                NotchIconButton(symbol: "xmark", title: "Dismiss") { model.dismiss(transfer) }
            case .done:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                NotchIconButton(symbol: "xmark", title: "Dismiss") { model.dismiss(transfer) }
            case .cancelled:
                NotchIconButton(symbol: "xmark", title: "Dismiss") { model.dismiss(transfer) }
            default:
                if transfer.phase == .waiting, transfer.waitingLong { helpChip("Help", transfer.method == .bluetoothPush ? .push : .declined) }
                if transfer.phase == .sending, transfer.method == .bluetooth { helpChip("Speed Up", .slow) }
                if transfer.phase == .sending, transfer.slowGoing {
                    NotchDropChip("Use Link") { model.switchToLink(transfer) }
                        .help("Stops this send and makes a download link for the same files, which is usually faster.")
                }
                NotchIconButton(symbol: "xmark", title: "Cancel") { model.cancel(transfer) }
            }
        }
    }

    private func helpChip(_ title: String, _ trouble: DropTrouble) -> some View {
        NotchDropChip(title) { DropModel.shared.showGuide(trouble, phone: transfer.device.isPhone) }
    }
}

// MARK: - Codes

private struct NotchDropCode: View {
    let image: NSImage?
    let side: CGFloat
    let label: String

    var body: some View {
        Group {
            if let image { Image(nsImage: image).interpolation(.none).resizable() }
            else { Image(systemName: "qrcode").font(.system(size: 40)).foregroundStyle(.black) }
        }
        .frame(width: side, height: side)
        .padding(6)
        .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityLabel(label)
    }
}

/// The code for a phone to scan. The files go over as soon as it does.
private struct NotchDropPhonePanel: View {
    let invite: DropPhoneInvite

    var body: some View {
        let model = DropModel.shared
        HStack(spacing: 18) {
            NotchDropCode(image: invite.qr, side: 124, label: "QR code for the phone")
            VStack(alignment: .leading, spacing: 6) {
                Text("Scan with the phone's camera").font(.system(size: 14, weight: .semibold))
                Text(model.networkNote ?? "Tap the link it shows. Both need the same Wi-Fi.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Waiting for the phone…").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    NotchDropChip("Help") { model.showGuide(.notFound, phone: true) }
                    NotchDropChip("Cancel") { model.closeInvite() }
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct NotchDropLinkPanel: View {
    let link: DropLinkState
    @State private var copied = false

    var body: some View {
        HStack(spacing: 18) {
            NotchDropCode(image: link.qr, side: 108, label: "QR code for the download link")
            VStack(alignment: .leading, spacing: 6) {
                Text("Open this on the other device").font(.system(size: 14, weight: .semibold))
                Text(link.url.absoluteString).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    let minutes = max(0, Int(link.expires.timeIntervalSince(context.date) / 60) + 1)
                    Text("\(link.names.count == 1 ? link.names[0] : "\(link.names.count) files") · \(DropFormat.bytes(link.bytes))"
                         + (link.downloads > 0 ? " · downloaded \(link.downloads)×" : "") + " · \(minutes) min left")
                        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).monospacedDigit()
                }
                HStack(spacing: 6) {
                    NotchDropChip(copied ? "Copied" : "Copy Link") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                    }
                    NotchDropChip("Stop Sharing") { DropModel.shared.stopLink() }
                }
                Text("Not encrypted. Anyone on this network with the link can download.")
                    .font(.system(size: 10)).foregroundStyle(.tertiary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Help

private struct NotchDropGuide: View {
    let trouble: DropTrouble
    @AppStorage(DefaultsKey.notchDropGuideSystem) private var stored = DropSystem.windows11.rawValue

    var body: some View {
        let model = DropModel.shared
        let choices = model.guideForPhone ? [.android] : trouble.general ? DropSystem.allCases : DropSystem.windows
        let system = choices.first { $0.rawValue == stored } ?? choices[0]
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(trouble.title(on: system)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 4)
                if choices.count > 1 {
                    Picker("", selection: Binding(get: { system.rawValue }, set: { stored = $0 })) {
                        ForEach(choices) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
                }
            }
            ForEach(trouble.steps(on: system)) { NotchDropStepRow(step: $0, system: system) }
            HStack(spacing: 6) {
                if system == .android, !model.staged.isEmpty {
                    NotchDropChip("Show Code") { model.invitePhone() }
                } else if !model.transfers.contains(where: \.active) {
                    NotchDropChip(model.transfers.contains { $0.trouble != nil } ? "Try Again" : "Look Again") { model.tryAfterGuide() }
                }
                NotchDropChip("Close") { model.closeGuide() }
            }
        }
    }
}

struct NotchDropStepRow: View {
    let step: DropStep
    let system: DropSystem

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: step.symbol).font(.system(size: 12, weight: .medium)).frame(width: 22).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(step.title).font(.system(size: 12, weight: .medium))
                Text(step.detail(on: system)).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Settings

struct NotchDropSettingsControls: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchDropEnabled) private var enabled = true
    @AppStorage(DefaultsKey.notchDropNotices) private var notices = true
    @AppStorage(DefaultsKey.notchDropLink) private var link = true
    @AppStorage(DefaultsKey.notchDropPairedPCs) private var pairedPCs = true
    @AppStorage(DefaultsKey.notchDropKnownOnly) private var knownOnly = false
    @AppStorage(DefaultsKey.notchDropPreference) private var preference = DropPreference.automatic.rawValue
    @AppStorage(DefaultsKey.notchDropGuideSystem) private var guideSystem = DropSystem.windows11.rawValue

    var body: some View {
        let text = FeatureStrings.notchDrop(l10n.language)
        VStack(alignment: .leading, spacing: 10) {
            Toggle(text.title, isOn: $enabled).disabled(!AppFeature.notchDrop.isAvailable)
            Text(text.description).font(.caption).foregroundStyle(.secondary)
            if enabled, AppFeature.notchDrop.isAvailable { options }
        }
        .onChange(of: enabled) { NotchService.shared.syncWithPreferences() }
        .onChange(of: link) { _, offered in if !offered { DropModel.shared.stopLink() } }
    }

    @ViewBuilder private var options: some View {
        let text = FeatureStrings.notchDrop(l10n.language)
        let system = DropSystem(rawValue: guideSystem) ?? .windows11
        SettingsMenuRow(symbol: "arrow.left.arrow.right", title: text.connectWith, selection: $preference) {
            ForEach(DropPreference.allCases) { Text($0.title).tag($0.rawValue) }
        }
        Toggle("Show progress and results in the island", isOn: $notices)
        Toggle("Offer a download link", isOn: $link)
        Text("The link works in any browser on the same network. It isn't encrypted, and it expires after 15 minutes.")
            .font(.caption).foregroundStyle(.secondary)
        Toggle("Show paired Bluetooth PCs", isOn: $pairedPCs)
        Toggle("Show only devices I've sent to before", isOn: $knownOnly)
        Divider()
        SettingsMenuRow(symbol: "questionmark.circle", title: text.setUp, selection: $guideSystem) {
            ForEach(DropSystem.allCases) { Text($0.title).tag($0.rawValue) }
        }
        ForEach(DropTrouble.setup.steps(on: system)) { NotchDropStepRow(step: $0, system: system) }
        if system != .android {
            Text("Set a PC's network to Private only on Wi-Fi you trust, like home or work.")
                .font(.caption).foregroundStyle(.secondary)
        }
        devices
    }

    @ViewBuilder private var devices: some View {
        let model = DropModel.shared
        if !model.remembered.isEmpty || !model.hidden.isEmpty { Divider() }
        ForEach(model.remembered) { device in
            HStack {
                Label(device.name, systemImage: device.symbol)
                Spacer()
                Button("Forget") { model.forget(device.id) }.controlSize(.small)
            }
        }
        ForEach(model.hidden.sorted { $0.value < $1.value }, id: \.key) { key, name in
            HStack {
                Label(name, systemImage: "eye.slash").foregroundStyle(.secondary)
                Spacer()
                Button("Show Again") { model.unhide(key) }.controlSize(.small)
            }
        }
    }
}
