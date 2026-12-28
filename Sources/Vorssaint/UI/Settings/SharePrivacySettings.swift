// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct SharePrivacySettingsSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = SharePrivacyService.shared
    @AppStorage(DefaultsKey.sharePrivacyEnabled) private var enabled = true
    @AppStorage(DefaultsKey.sharePrivacyAlways) private var always = false
    @AppStorage(DefaultsKey.sharePrivacyMirroring) private var mirroring = true
    @AppStorage(DefaultsKey.sharePrivacyNotice) private var notice = true

    var body: some View {
        let text = FeatureStrings.sharePrivacy(l10n.language)
        Section {
            Toggle(text.title, isOn: $enabled)
            Text(text.caption)
                .font(.caption)
                .foregroundStyle(.secondary)
            if enabled {
                Toggle(text.always, isOn: $always)
                Text(text.limits)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if AppFeature.notch.isAvailable { Toggle(text.mirroring, isOn: $mirroring) }
                if service.canDetect {
                    Toggle(text.notice, isOn: $notice)
                    if service.isSharing {
                        Label(text.sharingNow, systemImage: AppFeature.sharePrivacy.symbolName)
                            .font(.caption)
                    }
                } else if !always {
                    Text(text.cannotDetect)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text(text.title)
        }
        .onChange(of: [enabled, always, mirroring]) { _, _ in SharePrivacyService.shared.syncWithPreferences() }
    }
}
