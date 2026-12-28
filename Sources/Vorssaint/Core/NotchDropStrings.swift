// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Drop's name, description and settings rows. The page itself, and every
/// language but Dutch here, is in English for now.
struct NotchDropStrings {
    let title: String
    let description: String
    let summary: String
    let dropTarget: String
    let sendAction: String
    let connectWith: String
    let setUp: String
}

extension FeatureStrings {
    static func notchDrop(_ language: AppLanguage) -> NotchDropStrings {
        if language == .nl {
            return NotchDropStrings(
                title: "Drop",
                description: "Stuur bestanden naar Android-telefoons en Windows-pc’s in de buurt, zonder daar iets te installeren. Bestanden gaan rechtstreeks naar het apparaat via je netwerk of bluetooth, nooit via internet.",
                summary: "Stuur bestanden naar telefoons en pc’s in de buurt",
                dropTarget: "Drop",
                sendAction: "Verstuur met Drop",
                connectWith: "Verbind via",
                setUp: "Instellen")
        }
        return NotchDropStrings(
            title: "Drop",
            description: "Send files to Android phones and Windows PCs nearby, with nothing to install on them. Files go straight to the device over your network or Bluetooth, never through the internet.",
            summary: "Send files to phones and PCs nearby",
            dropTarget: "Drop",
            sendAction: "Send with Drop",
            connectWith: "Connect with",
            setUp: "Set up")
    }
}
