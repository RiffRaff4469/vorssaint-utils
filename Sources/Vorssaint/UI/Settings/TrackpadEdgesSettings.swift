// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The Trackpad edges card on the Mouse & Trackpad page: a live drawing of the
/// pad, what the edges do, and an action for each section.
struct TrackpadEdgesCard: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = TrackpadEdgeService.shared
    @AppStorage(DefaultsKey.trackpadEdgesEnabled) private var enabled = false
    @AppStorage(DefaultsKey.trackpadEdgesSettings) private var stored = Data()
    @State private var settings = TrackpadEdgeService.savedSettings
    @State private var selected = TrackpadSection.topRight
    @State private var moreOptionsExpanded = false
    @State private var editedApp: EditedApp?

    private var text: TrackpadEdgeStrings { FeatureStrings.trackpadEdges(l10n.language) }

    var body: some View {
        SettingsCard(title: text.title) {
            SettingsRow(symbol: AppFeature.trackpadEdges.symbolName, title: text.title, caption: text.caption) {
                Toggle(text.title, isOn: $enabled)
                    .labelsHidden()
                    .onChange(of: enabled) { _, enabled in
                        TrackpadEdgeService.shared.syncWithPreferences()
                        if enabled { permissions.requestAccessibility() }
                    }
            }
            if enabled {
                VStack(alignment: .leading, spacing: 14) {
                    if service.padMissing {
                        Text(l10n.s.middleClickNoTrackpad)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    TrackpadEdgesDrawing(settings: settings, selected: $selected)
                    sliderOptions
                    Divider()
                    sectionOptions
                    Divider()
                    Toggle(text.trackSwipe, isOn: $settings.trackSwipe)
                    if settings.trackSwipe {
                        Toggle(text.trackSwipeReversed, isOn: $settings.trackSwipeReversed)
                    }
                    Toggle(text.controlCenterSwipe, isOn: $settings.controlCenterSwipe)
                    if Self.hasResolve || settings.scrubsResolve { resolveOptions }
                    appList
                    DisclosureGroup(FeatureStrings.mouseClickDebounce(l10n.language).moreOptions,
                                    isExpanded: $moreOptionsExpanded) {
                        moreOptions.padding(.top, 10)
                    }
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
        .onChange(of: settings) { _, settings in
            guard settings != .decode(stored), let data = settings.encoded() else { return }
            stored = data
            TrackpadEdgeService.shared.syncWithPreferences()
        }
        // A restored backup changes them from outside this card.
        .onChange(of: stored) { _, stored in
            let saved = TrackpadEdgeSettings.decode(stored)
            if saved != settings { settings = saved }
        }
        .sheet(item: $editedApp) { app in
            TrackpadAppRuleEditor(name: InstalledApps.name(for: app.id), everywhere: settings,
                                  rule: rule(for: app.id))
        }
    }

    // MARK: - DaVinci Resolve

    private static let hasResolve = TrackpadScrub.resolveApps.contains {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
    }

    @ViewBuilder
    private var resolveOptions: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(text.scrubResolve, isOn: $settings.scrubsResolve)
            Text(text.scrubResolveCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if settings.scrubsResolve {
            LabeledContent(text.sensitivity) {
                Slider(value: $settings.scrubSensitivity, in: TrackpadEdgeSettings.sensitivityRange)
                    .frame(maxWidth: 220)
            }
        }
    }

    // MARK: - Apps

    private struct EditedApp: Identifiable { let id: String }

    /// A listed app starts with the edges off, the usual reason to list one.
    private var appList: some View {
        let list = FeatureStrings.switcherAppRules(l10n.language)
        return AppBundleList(title: text.apps, caption: text.appsCaption,
                             addTitle: list.addButton, removeLabel: list.removeButton,
                             bundleIDs: Array(settings.apps.keys), reachesEveryApp: true,
                             onAdd: { settings.apps[$0] = TrackpadAppRule(isOff: true) },
                             onRemove: { settings.apps[$0] = nil }) { app in
            if !rule(for: app).wrappedValue.isOff {
                Button(FeatureStrings.clipboard(l10n.language).edit) { editedApp = EditedApp(id: app) }
                    .controlSize(.small)
            }
            Picker(text.title, selection: rule(for: app).isOff) {
                Text(l10n.s.middleClickTapOff).tag(true)
                Text(text.appOwn).tag(false)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
    }

    /// An app taken off the list meanwhile is not put back by a late edit.
    private func rule(for app: String) -> Binding<TrackpadAppRule> {
        Binding(get: { settings.apps[app] ?? TrackpadAppRule() },
                set: { if settings.apps[app] != nil { settings.apps[app] = $0 } })
    }

    // MARK: - Sliders

    private var sliderOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(text.layout, selection: $settings.layout) {
                Text(text.layoutSides).tag(TrackpadSliderLayout.sides)
                Text(text.layoutTop).tag(TrackpadSliderLayout.top)
            }
            .pickerStyle(.segmented)
            levelPicker(settings.layout == .sides ? text.leftEdge : text.topLeftHalf, $settings.leading)
            levelPicker(settings.layout == .sides ? text.rightEdge : text.topRightHalf, $settings.trailing)
            Button(text.swap) {
                (settings.leading, settings.trailing) = (settings.trailing, settings.leading)
            }
            .disabled(settings.leading == settings.trailing)
        }
    }

    private func levelPicker(_ title: String, _ level: Binding<TrackpadLevel>) -> some View {
        Picker(title, selection: level) {
            ForEach(TrackpadLevel.allCases) { option in
                Text(option.name(l10n.language)).tag(option)
            }
        }
    }

    // MARK: - Sections

    private var sectionOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(text.sections).font(.subheadline.weight(.medium))
                Text(text.sectionsCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(TrackpadSection.allCases) { section in
                TrackpadSectionRow(title: text.name(of: section), isSelected: section == selected,
                                   action: action(for: section)) { selected = section }
            }
        }
    }

    private func action(for section: TrackpadSection) -> Binding<TrackpadSectionAction> {
        Binding(get: { settings.action(for: section) },
                set: { settings.sections[section.rawValue] = $0.kind == .none ? nil : $0 })
    }

    // MARK: - More options

    private var usedLevels: [TrackpadLevel] {
        TrackpadLevel.allCases.filter { $0 != .nothing && ($0 == settings.leading || $0 == settings.trailing) }
    }

    private func sensitivity(for level: TrackpadLevel) -> Binding<Double> {
        Binding(get: { settings.sensitivity(for: level) },
                set: { settings.setSensitivity($0, for: level) })
    }

    private var moreOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if settings.layout == .sides {
                Picker(text.reach, selection: $settings.reach) {
                    ForEach(TrackpadEdgeSettings.reaches, id: \.self) { reach in
                        Text(reach == 1 ? text.reachFull : text.reachBottom(percent: Int(reach * 100))).tag(reach)
                    }
                }
            }
            LabeledContent(text.thickness) {
                Slider(value: $settings.thickness, in: TrackpadEdgeSettings.thicknessRange)
                    .frame(maxWidth: 220)
            }
            ForEach(usedLevels) { level in
                LabeledContent("\(text.sensitivity) (\(level.name(l10n.language)))") {
                    Slider(value: sensitivity(for: level), in: TrackpadEdgeSettings.sensitivityRange)
                        .frame(maxWidth: 220)
                }
            }
            Picker(text.step, selection: $settings.step) {
                Text(text.stepSmooth).tag(TrackpadLevelStep.smooth)
                Text(text.stepQuarter).tag(TrackpadLevelStep.quarter)
                Text(text.stepKey).tag(TrackpadLevelStep.key)
            }
            Picker(text.haptics, selection: $settings.haptics) {
                Text(l10n.s.middleClickTapOff).tag(TrackpadHaptics.off)
                Text(text.hapticsLight).tag(TrackpadHaptics.light)
                Text(text.hapticsMedium).tag(TrackpadHaptics.medium)
                Text(text.hapticsStrong).tag(TrackpadHaptics.strong)
            }
            Picker(text.display, selection: $settings.display) {
                Text(text.displayStandard).tag(TrackpadLevelDisplay.standard)
                Text(text.displayBar).tag(TrackpadLevelDisplay.bar)
                Text(l10n.s.middleClickTapOff).tag(TrackpadLevelDisplay.off)
            }
            Toggle(text.fine, isOn: $settings.fineWithModifiers)
            Toggle(text.ignoresTyping, isOn: $settings.ignoresTyping)
            Toggle(text.needsModifier, isOn: $settings.needsModifier)
            Toggle(text.holdsPointer, isOn: $settings.holdsPointer)
            Toggle(text.holdsScrolling, isOn: $settings.holdsScrolling)
        }
    }
}

private extension TrackpadLevel {
    func name(_ language: AppLanguage) -> String {
        switch self {
        case .brightness: return FeatureStrings.notch(language).brightness
        case .volume: return FeatureStrings.notch(language).volume
        case .keyboardLight: return FeatureStrings.brightness(language).keyboardLight
        case .nothing: return FeatureStrings.trackpadEdges(language).nothing
        }
    }
}

/// What one app changes. Everything starts out the same as elsewhere.
private struct TrackpadAppRuleEditor: View {
    let name: String
    let everywhere: TrackpadEdgeSettings
    @Binding var rule: TrackpadAppRule

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n = L10n.shared

    private var text: TrackpadEdgeStrings { FeatureStrings.trackpadEdges(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(name).font(.title3.weight(.semibold))
            levelPicker(everywhere.layout == .sides ? text.leftEdge : text.topLeftHalf, $rule.leading)
            levelPicker(everywhere.layout == .sides ? text.rightEdge : text.topRightHalf, $rule.trailing)
            Divider()
            Text(text.sections).font(.subheadline.weight(.medium))
            ForEach(TrackpadSection.allCases) { section in
                TrackpadSectionRow(title: text.name(of: section), isSelected: false,
                                   action: action(for: section),
                                   followsOthers: follows(section)) {}
            }
            HStack {
                Spacer()
                Button(FeatureStrings.screenshot(l10n.language).done) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 460)
    }

    private func levelPicker(_ title: String, _ level: Binding<TrackpadLevel?>) -> some View {
        Picker(title, selection: level) {
            Text(text.appSame).tag(TrackpadLevel?.none)
            Divider()
            ForEach(TrackpadLevel.allCases) { Text($0.name(l10n.language)).tag(Optional($0)) }
        }
    }

    private func action(for section: TrackpadSection) -> Binding<TrackpadSectionAction> {
        Binding(get: { rule.sections[section.rawValue] ?? TrackpadSectionAction() },
                set: { rule.sections[section.rawValue] = $0 })
    }

    private func follows(_ section: TrackpadSection) -> Binding<Bool> {
        Binding(get: { rule.sections[section.rawValue] == nil },
                set: { rule.sections[section.rawValue] = $0 ? nil : TrackpadSectionAction() })
    }
}

/// One section: what it runs, and the target that action needs.
private struct TrackpadSectionRow: View {
    let title: String
    let isSelected: Bool
    @Binding var action: TrackpadSectionAction
    /// Only for one app's own choices, which may leave a section as it is.
    var followsOthers: Binding<Bool>?
    let select: () -> Void

    @ObservedObject private var l10n = L10n.shared
    @State private var editsItem = false

    private var text: TrackpadEdgeStrings { FeatureStrings.trackpadEdges(l10n.language) }
    private var wheel: RadialMenuFeatureStrings { FeatureStrings.radialMenu(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Picker(selection: kind) {
                    if followsOthers != nil {
                        Text(text.appSame).tag(TrackpadSectionAction.Kind?.none)
                        Divider()
                    }
                    ForEach(TrackpadSectionAction.Kind.allCases) { Text(name(of: $0)).tag(Optional($0)) }
                } label: {
                    Text(title).fontWeight(isSelected ? .semibold : .regular)
                }
                Button(text.tryIt) {
                    TrackpadEdgeActions.run(action, display: TrackpadEdgeService.savedSettings.display)
                }
                .disabled(!action.isRunnable)
            }
            target
        }
        .sheet(isPresented: $editsItem) {
            RadialMenuActionEditor(item: TrackpadEdgeActions.item(in: action) ?? RadialMenuItem(kind: .app)) {
                item in
                action = TrackpadSectionAction(kind: .item, item: try? JSONEncoder().encode(item))
            }
        }
    }

    /// A new kind starts with an empty target, never the last one's.
    private var kind: Binding<TrackpadSectionAction.Kind?> {
        let current = followsOthers?.wrappedValue == true ? nil : action.kind
        return Binding(get: { current }, set: { kind in
            guard kind != current else { return }
            select()
            guard let kind else {
                followsOthers?.wrappedValue = true
                return
            }
            action = TrackpadSectionAction(
                kind: kind, payload: kind == .timer ? String(TrackpadSectionAction.defaultMinutes) : "")
            if kind == .item { editsItem = true }
        })
    }

    @ViewBuilder
    private var target: some View {
        switch action.kind {
        case .macShortcut:
            TextField(text.macShortcut, text: $action.payload, prompt: Text(text.shortcutName))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
        case .command:
            TextField(text.command, text: $action.payload, prompt: Text(verbatim: "say done"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
            Text(text.commandCaption).font(.caption).foregroundStyle(.secondary)
        case .timer:
            Stepper(TrackpadEdgeTimer.length(action.minutes),
                    value: Binding(get: { action.minutes }, set: { action.payload = String($0) }),
                    in: TrackpadSectionAction.minuteRange)
        case .item:
            Button(TrackpadEdgeActions.item(in: action)?.displayName(wheel) ?? wheel.chooseButton) {
                editsItem = true
            }
        default: EmptyView()
        }
    }

    private func name(of kind: TrackpadSectionAction.Kind) -> String {
        switch kind {
        case .none: return text.nothing
        case .mute: return text.mute
        case .playPause: return wheel.mediaPlayPause
        case .missionControl: return "Mission Control"
        case .showDesktop: return text.showDesktop
        case .controlCenter: return text.controlCenter
        case .macShortcut: return text.macShortcut
        case .command: return text.command
        case .timer: return text.timer
        case .item: return text.item
        }
    }
}

/// The pad as the recognizer sees it, with the fingers on it.
private struct TrackpadEdgesDrawing: View {
    let settings: TrackpadEdgeSettings
    @Binding var selected: TrackpadSection
    @ObservedObject private var service = TrackpadEdgeService.shared
    @ObservedObject private var settingsWindow = SettingsWindowVisibility.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var watching = false

    private var map: TrackpadEdgeMap { TrackpadEdgeMap(settings: settings, surface: service.liveSurface) }

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.secondary.opacity(0.08))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1)
                    }
                ForEach(TrackpadSlider.allCases) { slider in
                    if settings.level(for: slider) != .nothing { sliderArea(slider, in: space.size) }
                }
                ForEach(TrackpadSection.allCases) { section in sectionArea(section, in: space.size) }
                ForEach(service.liveContacts, id: \.id) { contact in
                    Circle()
                        .fill(service.livePalms.contains(contact.id) ? Color.red : Color.accentColor)
                        .opacity(contact.pressed ? 0.75 : 0.3)
                        .frame(width: 18, height: 18)
                        .position(x: contact.x * space.size.width, y: (1 - contact.y) * space.size.height)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .aspectRatio(service.liveSurface.width / service.liveSurface.height, contentMode: .fit)
        .frame(maxWidth: 360)
        .onAppear { watch(settingsWindow.isVisible) }
        .onChange(of: settingsWindow.isVisible) { _, visible in watch(visible) }
        .onDisappear { watch(false) }
    }

    /// Closing Settings keeps its last page alive, so the fingers are only
    /// followed while the window itself can be seen.
    private func watch(_ wanted: Bool) {
        guard wanted != watching else { return }
        watching = wanted
        if wanted { service.beginWatching() } else { service.endWatching() }
    }

    private func sliderArea(_ slider: TrackpadSlider, in size: CGSize) -> some View {
        let frame = frame(of: map.area(of: slider), in: size)
        return Rectangle()
            .fill(Color.accentColor.opacity(service.liveSlider == slider ? 0.55 : 0.22))
            .overlay {
                Image(systemName: settings.level(for: slider).symbolName())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .accessibilityHidden(true)
    }

    private func sectionArea(_ section: TrackpadSection, in size: CGSize) -> some View {
        let frame = frame(of: map.area(of: section), in: size)
        let runs = settings.action(for: section).isRunnable
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return Button { selected = section } label: {
            shape
                .fill(Color.primary.opacity(runs ? 0.14 : 0.03))
                .overlay {
                    shape.strokeBorder(section == selected ? Color.accentColor : Color.secondary.opacity(0.35),
                                       style: StrokeStyle(lineWidth: 1, dash: runs ? [] : [3, 3]))
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(FeatureStrings.trackpadEdges(l10n.language).name(of: section))
        .accessibilityAddTraits(section == selected ? .isSelected : [])
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    /// The map counts up from the bottom, SwiftUI down from the top.
    private func frame(of area: TrackpadEdgeMap.Area, in size: CGSize) -> CGRect {
        CGRect(x: area.minX * size.width, y: (1 - area.maxY) * size.height,
               width: (area.maxX - area.minX) * size.width, height: (area.maxY - area.minY) * size.height)
    }
}
