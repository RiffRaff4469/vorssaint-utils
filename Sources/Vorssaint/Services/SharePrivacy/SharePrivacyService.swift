// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreGraphics

/// Keeps Vorssaint's windows out of what others see while the screen is
/// shared or recorded. They stay on this display as they were.
///
/// The idea comes from Veylit's automatic privacy (MIT), which hides its
/// content from everyone instead. Main thread only.
final class SharePrivacyService: ObservableObject {
    static let shared = SharePrivacyService()

    @Published private(set) var isSharing = false
    /// False where this macOS no longer says whether the screen is watched.
    let canDetect: Bool

    private let isWatched: (@convention(c) () -> Bool)?
    private var rule = SharePrivacyRule()
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var windowObservers: [NSObjectProtocol] = []
    private var announcement: DispatchWorkItem?

    private init() {
        let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        let symbol = library.flatMap { dlsym($0, "SLSIsScreenWatcherPresent") }
        isWatched = symbol.map { unsafeBitCast($0, to: (@convention(c) () -> Bool).self) }
        canDetect = isWatched != nil
    }

    func syncWithPreferences() {
        guard AppFeature.sharePrivacy.isAvailable,
              UserDefaults.standard.bool(forKey: DefaultsKey.sharePrivacyEnabled) else { stop(); return }
        if observers.isEmpty {
            observers.append(NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.apply() })
        }
        if timer == nil, canDetect {
            // Nothing announces a watcher. Asking takes under a microsecond.
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.read() }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        read()
        apply()
    }

    private func stop() {
        timer?.invalidate(); timer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        announcement?.cancel(); announcement = nil
        rule = SharePrivacyRule()
        if isSharing { isSharing = false }
        set(hidesWindows: false, quietedDisplays: [])
    }

    private func read() {
        guard let isWatched else { return }
        let watched = isWatched()
        rule.read(watched: watched, recording: watched && ScreenRecorderService.shared.capturesScreen)
        guard rule.sharing != isSharing else { return }
        isSharing = rule.sharing
        announcement?.cancel(); announcement = nil
        apply()
        if isSharing { announce() }
    }

    private func apply() {
        guard timer != nil || !observers.isEmpty else { return }
        let defaults = UserDefaults.standard
        set(hidesWindows: isSharing || defaults.bool(forKey: DefaultsKey.sharePrivacyAlways),
            quietedDisplays: defaults.bool(forKey: DefaultsKey.sharePrivacyMirroring) ? Self.mirroredDisplays() : [])
    }

    private func set(hidesWindows: Bool, quietedDisplays: Set<CGDirectDisplayID>) {
        let state = (SharePrivacyState.hidesWindows, SharePrivacyState.quietedDisplays)
        guard state != (hidesWindows, quietedDisplays) else { return }
        SharePrivacyState.hidesWindows = hidesWindows
        SharePrivacyState.quietedDisplays = quietedDisplays
        if hidesWindows, windowObservers.isEmpty {
            hideAll()
            // Panels ask as they appear. Everything else, such as an alert or
            // the menu bar panel, is caught as the app updates its windows.
            for name in [NSApplication.didUpdateNotification, NSWindow.didBecomeKeyNotification,
                         NSWindow.didChangeOcclusionStateNotification] {
                windowObservers.append(NotificationCenter.default.addObserver(
                    forName: name, object: nil, queue: nil) { [weak self] _ in self?.hideAll() })
            }
        } else if !hidesWindows {
            windowObservers.forEach(NotificationCenter.default.removeObserver)
            windowObservers = []
            SharePrivacyWindows.shared.restore()
        }
        NotchService.shared.sharePrivacyDidChange()
    }

    private func hideAll() {
        guard Thread.isMainThread, SharePrivacyState.hidesWindows else { return }
        for window in NSApp.windows { SharePrivacyWindows.shared.hide(window) }
    }

    /// Said once a share has lasted a moment, so a passing capture says nothing.
    private func announce() {
        guard UserDefaults.standard.bool(forKey: DefaultsKey.sharePrivacyNotice) else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isSharing, SharePrivacyState.hidesWindows else { return }
            self.announcement = nil
            QuickToolHUD.show(icon: AppFeature.sharePrivacy.symbolName,
                              message: FeatureStrings.sharePrivacy(L10n.shared.language).hiddenNow)
        }
        announcement = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private static func mirroredDisplays() -> Set<CGDirectDisplayID> {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 1 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success else { return [] }
        return Set(displays.prefix(Int(count)).filter { CGDisplayIsInMirrorSet($0) != 0 })
    }
}
