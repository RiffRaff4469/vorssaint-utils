// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

enum SharePrivacyTests {
    static func run(_ suite: TestSuite) {
        rules(suite)
        windows(suite)
        strings(suite)
    }

    private static func rules(_ suite: TestSuite) {
        func outcome(_ readings: [(watched: Bool, recording: Bool)]) -> Bool {
            var rule = SharePrivacyRule()
            for reading in readings { rule.read(watched: reading.watched, recording: reading.recording) }
            return rule.sharing
        }
        suite.expect(!outcome([(false, false)]) && outcome([(true, false)]),
                     "windows hide while the screen is watched")
        suite.expect(!outcome([(true, false), (false, false)]), "and come back when it is not")
        suite.expect(!outcome([(false, true), (true, true), (true, true)]),
                     "Vorssaint's own recording is not a share")
        suite.expect(outcome([(true, false), (true, true)]),
                     "a recording begun during a share does not end the hiding")
        suite.expect(outcome([(true, true), (true, false)]),
                     "a share that outlasts a recording is noticed once it ends")
    }

    private static func windows(_ suite: TestSuite) {
        func panel(_ sharing: NSWindow.SharingType) -> OverlayPanel {
            let panel = OverlayPanel(contentRect: CGRect(x: 0, y: 0, width: 20, height: 20),
                                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            panel.isReleasedWhenClosed = false
            panel.sharingType = sharing
            return panel
        }
        let shown = panel(.readOnly), alwaysHidden = panel(.none), onPurpose = panel(.readOnly)
        onPurpose.identifier = SharePrivacyState.sharedOnPurpose
        let store = SharePrivacyWindows()
        for window in [shown, alwaysHidden, onPurpose] { store.hide(window); store.hide(window) }
        suite.expect(shown.sharingType == .none && onPurpose.sharingType == .readOnly,
                     "a share leaves windows out, except one shown on purpose")
        store.restore()
        suite.expect(shown.sharingType == .readOnly && alwaysHidden.sharingType == .none,
                     "each window gets back the setting it had, however often it was hidden")

        let late = panel(.readOnly)
        SharePrivacyState.willShow(late)
        suite.expect(late.sharingType == .readOnly, "a panel opened with nobody watching is left alone")
        SharePrivacyState.hidesWindows = true
        SharePrivacyState.willShow(late)
        let defaults = UserDefaults(suiteName: "com.vorssaint.tests.share-privacy")!
        suite.expect(late.sharingType == .none && !NotchSupport.showsInCaptures(in: defaults),
                     "a panel opened during a share never appears in it, and neither does the island")
        SharePrivacyState.hidesWindows = false
        SharePrivacyWindows.shared.restore()
        suite.expect(late.sharingType == .readOnly && NotchSupport.showsInCaptures(in: defaults),
                     "both return to their own setting afterwards")
    }

    private static func strings(_ suite: TestSuite) {
        let english = FeatureStrings.sharePrivacy(.enUS)
        for language in AppLanguage.allCases {
            LocalizationTests.check(FeatureStrings.sharePrivacy(language), against: english,
                                    name: "sharePrivacy/\(language.rawValue)", suite: suite)
        }
    }
}
