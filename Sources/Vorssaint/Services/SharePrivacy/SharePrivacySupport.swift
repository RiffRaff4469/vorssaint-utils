// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// What is known right now, read and written on the main thread. It stays off
/// until the service says otherwise, so nothing here changes on its own.
enum SharePrivacyState {
    /// Vorssaint's windows are being left out of captures.
    static var hidesWindows = false
    /// Mirrored displays, where nothing can be left out of the picture.
    static var quietedDisplays: Set<CGDirectDisplayID> = []
    /// Marks a window meant to be seen by the people watching.
    static let sharedOnPurpose = NSUserInterfaceItemIdentifier("vorssaint.sharedOnPurpose")

    /// Called for a floating panel about to appear.
    static func willShow(_ window: NSWindow) {
        if hidesWindows { SharePrivacyWindows.shared.hide(window) }
    }
}

/// Decides when to hide from one reading at a time.
struct SharePrivacyRule: Equatable {
    private(set) var sharing = false

    /// `watched` is true while anything captures the screen, and Vorssaint's
    /// own recorder counts too. A recording that starts with nobody watching
    /// is the person's own and follows the usual settings; one that starts
    /// during a share keeps it, since the two can't be told apart.
    mutating func read(watched: Bool, recording: Bool) {
        if !watched { sharing = false }
        else if !recording { sharing = true }
    }
}

/// Leaves windows out of captures and gives each its own setting back.
final class SharePrivacyWindows {
    static let shared = SharePrivacyWindows()

    private let previous = NSMapTable<NSWindow, NSNumber>.weakToStrongObjects()

    static func covers(_ window: NSWindow) -> Bool {
        window.identifier != SharePrivacyState.sharedOnPurpose
            // The menu bar belongs to the system's picture, not to the app.
            && !String(describing: type(of: window)).contains("StatusBar")
    }

    func hide(_ window: NSWindow) {
        guard window.sharingType != .none, Self.covers(window) else { return }
        previous.setObject(NSNumber(value: window.sharingType.rawValue), forKey: window)
        window.sharingType = .none
    }

    func restore() {
        for case let window as NSWindow in previous.keyEnumerator().allObjects {
            guard window.sharingType == .none, let raw = previous.object(forKey: window)?.uintValue,
                  let sharing = NSWindow.SharingType(rawValue: raw) else { continue }
            window.sharingType = sharing
        }
        previous.removeAllObjects()
    }
}
