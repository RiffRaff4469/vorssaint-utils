// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Edge slides, section taps and the scrolls they hold back, fed frame by frame.
enum TrackpadEdgeRecognizerTests {
    private typealias Event = TrackpadEdgeRecognizer.Event
    private static let surface = TrackpadSurface(width: 150, height: 100)

    /// Plays frames at the pad's own rate and keeps what the recognizer said.
    private struct Pad {
        var recognizer: TrackpadEdgeRecognizer
        var events: [Event] = []
        var time = 10.0
        var sinceKey = Double.infinity
        var allowed = true
        private(set) var down: [Int32: TrackpadContact] = [:]

        init(_ change: (inout TrackpadEdgeSettings) -> Void = { _ in }) {
            var settings = TrackpadEdgeSettings()
            settings.trackSwipe = true
            settings.controlCenterSwipe = true
            change(&settings)
            recognizer = TrackpadEdgeRecognizer(map: TrackpadEdgeMap(settings: settings, surface: surface))
        }

        mutating func frame(after gap: Double = 0.008) {
            time += gap
            let contacts = down.values.sorted { $0.id < $1.id }
            let lands = recognizer.lands(contacts)
            events += recognizer.read(contacts, at: time,
                                      sinceKey: lands || recognizer.isUndecided ? sinceKey : .infinity,
                                      allowed: lands ? allowed : true)
        }

        /// The sensor sees a finger a moment before it feels it.
        mutating func hover(_ id: Int32, _ x: Double, _ y: Double) {
            down[id] = TrackpadContact(id: id, x: x, y: y, pressed: false, length: 9, weight: 1)
            frame()
        }

        mutating func land(_ contacts: (Int32, Double, Double)..., length: Double = 9, width: Double = 7,
                           weight: Double = 1,
                           gap: Double = 0.008) {
            for (id, x, y) in contacts {
                down[id] = TrackpadContact(id: id, x: x, y: y, length: length, width: width, weight: weight)
            }
            frame(after: gap)
        }

        mutating func spread(_ id: Int32, length: Double, width: Double = 7, weight: Double) {
            down[id]!.length = length
            down[id]!.width = width
            down[id]!.weight = weight
            frame()
        }

        /// Moves by millimetres over several frames.
        mutating func move(_ ids: Int32..., dx: Double = 0, dy: Double = 0, frames: Int = 10) {
            for _ in 0..<frames {
                for id in ids {
                    down[id]!.x += dx / Double(frames) / surface.width
                    down[id]!.y += dy / Double(frames) / surface.height
                }
                frame()
            }
        }

        mutating func lift(_ ids: Int32..., gap: Double = 0.008) {
            for id in ids { down[id] = nil }
            frame(after: gap)
        }

        mutating func hold(_ seconds: Double) {
            for _ in 0..<Int((seconds / 0.008).rounded(.up)) { frame() }
        }

        mutating func tap(_ id: Int32, _ x: Double, _ y: Double, for seconds: Double = 0.05) {
            land((id, x, y)); hold(seconds); lift(id)
        }

        func travel(_ slider: TrackpadSlider) -> Double {
            events.reduce(0) { if case .slideMoved(slider, let mm) = $1 { return $0 + mm } else { return $0 } }
        }
        var slid: Bool { events.contains { if case .slideBegan = $0 { return true } else { return false } } }
    }

    private static func near(_ a: Double, _ b: Double, _ slack: Double = 0.01) -> Bool { abs(a - b) <= slack }

    static func run(_ suite: TestSuite) {
        slides(suite)
        ordinaryUse(suite)
        taps(suite)
        otherGestures(suite)
        dial(suite)
        scrollHold(suite)
        settings(suite)
        apps(suite)
        scrubbing(suite)
    }

    /// The top edge in DaVinci Resolve.
    private static func scrubbing(_ suite: TestSuite) {
        func scrubbed(_ pad: Pad) -> Double {
            pad.events.reduce(0) { if case .scrubMoved(let mm) = $1 { return $0 + mm } else { return $0 } }
        }
        for layout in TrackpadSliderLayout.allCases {
            var pad = Pad { $0.scrubsResolve = true; $0.layout = layout }
            pad.land((1, 0.3, 0.95)); pad.move(1, dx: 40); pad.move(1, dx: -10, dy: -30)
            suite.expect(pad.events.first == .scrubBegan && near(scrubbed(pad), 30) && !pad.slid
                         && pad.recognizer.holdsScrolling, "a finger along the top edge scrubs (\(layout.rawValue))")
            pad.lift(1); pad.hold(0.2)
            suite.expect(pad.events.last == .scrubEnded, "and stops when it lifts (\(layout.rawValue))")
        }
        var pad = Pad { $0.scrubsResolve = true }
        pad.land((1, 0.02, 0.95)); pad.move(1, dy: -20); pad.lift(1); pad.hold(0.2)
        suite.expect(near(pad.travel(.leading), -20) && scrubbed(pad) == 0,
                     "a side slide may still start in the corner")
        pad.land((2, 0.5, 0.95)); pad.move(2, dy: -20); pad.lift(2); pad.hold(0.2)
        pad.land((3, 0.5, 0.5)); pad.move(3, dx: 20); pad.lift(3); pad.hold(0.2)
        pad.land((4, 0.4, 0.95), (5, 0.5, 0.95)); pad.move(4, 5, dx: 20); pad.lift(4, 5); pad.hold(0.2)
        suite.expect(scrubbed(pad) == 0,
                     "pointing down from the top, elsewhere or scrolling with two fingers is not scrubbing")
        pad.tap(6, 0.98, 0.98); pad.tap(7, 0.98, 0.98)
        suite.expect(pad.events.last == .doubleTap(.topRight), "sections still answer a double tap")
        pad = Pad()
        pad.land((1, 0.3, 0.95)); pad.move(1, dx: 40)
        suite.expect(scrubbed(pad) == 0, "nothing scrubs until it is chosen")

        var settings = TrackpadEdgeSettings()
        suite.expect(!settings.scrubsResolve, "it starts out off")
        settings.scrubsResolve = true
        settings.scrubSensitivity = 2
        suite.expect(TrackpadEdgeSettings.decode(settings.encoded()) == settings, "its choices are saved")
        let resolve = "com.blackmagic-design.DaVinciResolve"
        suite.expect(settings.applied(to: resolve).scrubsResolve && !settings.applied(to: "app.other").scrubsResolve
                     && !settings.applied(to: nil).scrubsResolve, "only Resolve is scrubbed")
        settings.apps[resolve] = TrackpadAppRule(isOff: true)
        suite.expect(settings.applied(to: resolve).scrubsResolve && settings.applied(to: resolve).leading == .nothing,
                     "even with its other edges off")

        /// Frames covered by the same travel at a steady pace, and the keys it took.
        func play(_ perStep: Double, _ steps: Int,
                  _ sensitivity: Double = 1) -> (frames: Int, seconds: Int, most: Int) {
            var scrub = TrackpadScrub()
            var result = (frames: 0, seconds: 0, most: 0)
            for _ in 0..<steps {
                scrub.add(perStep)
                let step = scrub.step(sensitivity: sensitivity)
                result.frames += step.frames
                result.seconds += step.seconds
                result.most = max(result.most, abs(step.frames) + abs(step.seconds))
            }
            return result
        }
        let slow = play(0.5, 100)
        suite.expect(slow.seconds == 0 && (39...40).contains(slow.frames) && slow.most == 1,
                     "slow travel goes one frame at a time")
        let back = play(-0.5, 100)
        suite.expect(back.seconds == 0 && back.frames == -slow.frames, "and the same backwards")
        let fast = play(12, 10)
        suite.expect(fast.seconds > 10 && fast.frames == 0 && fast.most <= TrackpadScrub.mostKeys,
                     "fast travel covers seconds without flooding Resolve")
        suite.expect(play(0.5, 100, 0.5).frames < slow.frames, "sensitivity slows it down")
        var turn = TrackpadScrub()
        turn.add(12); _ = turn.step(sensitivity: 1)
        turn.add(-2)
        suite.expect(turn.step(sensitivity: 1).frames == -1, "turning back takes effect at once")
        suite.expect(turn.step(sensitivity: 1) == TrackpadScrub.Step(), "a finger at rest sends nothing")
    }

    /// One app's own choices, and when they take over.
    private static func apps(_ suite: TestSuite) {
        var settings = TrackpadEdgeSettings()
        settings.trackSwipe = true
        settings.sections[TrackpadSection.topLeft.rawValue] = TrackpadSectionAction(kind: .playPause)
        var plain = settings
        plain.apps = [:]
        var own = TrackpadAppRule()
        own.leading = .volume
        own.sections = [TrackpadSection.topRight.rawValue: TrackpadSectionAction()]
        settings.apps = ["app.off": TrackpadAppRule(isOff: true), "app.own": own, "app.same": TrackpadAppRule()]

        let off = settings.applied(to: "app.off")
        suite.expect(off.leading == .nothing && off.trailing == .nothing && off.sections.isEmpty
                     && !off.trackSwipe && !off.controlCenterSwipe, "an app can have the edges off altogether")
        let mixed = settings.applied(to: "app.own")
        suite.expect(mixed.leading == .volume && mixed.trailing == .volume && mixed.trackSwipe
                     && mixed.action(for: .topRight).kind == .none
                     && mixed.action(for: .topLeft).kind == .playPause,
                     "an app changes only what it names, down to a section it silences")
        suite.expect([nil, "app.other", "app.same"].allSatisfy { settings.applied(to: $0) == plain },
                     "every other app gets the usual settings")
        suite.expect(TrackpadEdgeSettings.decode(settings.encoded()) == settings
                     && TrackpadEdgeSettings.decode(plain.encoded()) == plain, "the choices are saved")
        let old = TrackpadEdgeSettings.decode(Data(#"{"leading":"volume","trailing":"brightness"}"#.utf8))
        suite.expect(old.apps.isEmpty && old.leading == .volume && old.trailing == .brightness,
                     "settings saved before apps had their own load unchanged")
        let newer = TrackpadEdgeSettings.decode(Data("""
        {"apps":{"a":{"isOff":true,"leading":"warp"},"b":7,
                 "c":{"trailing":"nothing","sections":{"topLeft":{"kind":"teleport"}}}}}
        """.utf8))
        suite.expect(newer.apps.keys.sorted() == ["a", "c"] && newer.apps["a"] == TrackpadAppRule(isOff: true)
                     && newer.apps["c"]?.trailing == .nothing && newer.apps["c"]?.sections.isEmpty == true,
                     "an unknown choice in one app leaves its others and the other apps alone")

        var pad = Pad()
        pad.land((1, 0.02, 0.3)); pad.move(1, dy: 10)
        pad.recognizer.adopt(off, at: pad.time)
        pad.move(1, dy: 10)
        suite.expect(near(pad.travel(.leading), 20), "a slide keeps the settings it began with")
        pad.lift(1); pad.hold(0.2)
        pad.recognizer.adopt(off, at: pad.time)
        pad.land((2, 0.02, 0.3))
        suite.expect(!pad.recognizer.holdsScrolling, "an app with the edges off keeps its scrolling")
        pad.move(2, dy: 10); pad.lift(2); pad.tap(3, 0.98, 0.98); pad.tap(4, 0.98, 0.98)
        suite.expect(near(pad.travel(.leading), 20) && !pad.events.contains(.doubleTap(.topRight))
                     && !pad.recognizer.swallowsClick(at: pad.time), "and its clicks")
        pad = Pad()
        pad.tap(1, 0.98, 0.98)
        pad.recognizer.adopt(settings.applied(to: "app.other"), at: pad.time)
        pad.tap(2, 0.98, 0.98)
        suite.expect(!pad.events.contains(.doubleTap(.topRight)), "a double tap never spans two apps")
        pad = Pad()
        pad.land((1, 0.02, 0.3)); pad.hold(0.5)
        pad.recognizer.adopt(off, at: pad.time)
        pad.land((2, 0.98, 0.4)); pad.move(2, dy: 10)
        suite.expect(!pad.slid, "a thumb resting since the last app does not carry its settings over")
    }

    private static func slides(_ suite: TestSuite) {
        var pad = Pad()
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 20); pad.lift(1); pad.hold(0.2)
        suite.expect(pad.events.first == .slideBegan(.leading) && pad.events.last == .slideEnded(.leading)
                     && near(pad.travel(.leading), 20),
                     "a slide up the left edge reports all of its travel and then ends")

        pad = Pad()
        pad.land((1, 0.98, 0.7)); pad.move(1, dy: -30)
        suite.expect(near(pad.travel(.trailing), -30) && pad.recognizer.isSliding && pad.recognizer.holdsScrolling,
                     "a slide down the right edge is negative and holds the page still")

        pad = Pad()
        pad.land((1, 0.02, 0.4), (2, 0.06, 0.55)); pad.move(1, 2, dy: 20)
        suite.expect(near(pad.travel(.leading), 20), "two fingers on one edge slide as one, not twice as fast")
        pad.lift(1)
        pad.move(2, dy: 10)
        suite.expect(near(pad.travel(.leading), 30), "one of them lifting neither jumps nor ends the slide")

        pad = Pad()
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 10); pad.lift(1); pad.hold(0.05)
        pad.land((7, 0.03, 0.52)); pad.move(7, dy: 10)
        suite.expect(near(pad.travel(.leading), 20) && !pad.events.contains(.slideEnded(.leading)),
                     "a finger the sensor lost for a moment picks its slide back up without a jump")

        pad = Pad()
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 10); pad.lift(1); pad.hold(0.2)
        pad.land((7, 0.5, 0.5)); pad.move(7, dy: 20)
        suite.expect(near(pad.travel(.leading), 10) && !pad.recognizer.isSliding,
                     "a finger landing later elsewhere does not continue an ended slide")

        pad = Pad { $0.layout = .top }
        pad.land((1, 0.2, 0.97)); pad.move(1, dx: 25); pad.lift(1); pad.hold(0.2)
        pad.land((2, 0.8, 0.97)); pad.move(2, dx: -25)
        suite.expect(near(pad.travel(.leading), 25) && near(pad.travel(.trailing), -25),
                     "the top layout slides sideways on each half")
        pad = Pad { $0.layout = .top }
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 20)
        suite.expect(!pad.slid, "the top layout leaves the side edges alone")

        pad = Pad { $0.reach = 0.5 }
        pad.land((1, 0.02, 0.8)); pad.move(1, dy: -20); pad.lift(1)
        suite.expect(!pad.slid, "a slide cannot start above the chosen part of the edge")
        pad.land((2, 0.02, 0.4)); pad.move(2, dy: 40)
        suite.expect(near(pad.travel(.leading), 40), "one started inside it may go on past it")

        pad = Pad { $0.leading = .nothing }
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 20)
        suite.expect(!pad.slid, "an edge set to nothing does nothing")

        pad = Pad()
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 10)
        suite.expect(pad.recognizer.reset() == [.slideEnded(.leading)] && !pad.recognizer.isSliding,
                     "stopping the feature closes an open slide")

        pad = Pad()
        pad.land((1, 0.02, 0.4), (2, 0.06, 0.4)); pad.move(1, 2, dy: 5)
        pad.recognizer.dropSlide()
        let before = pad.events.count
        pad.move(1, 2, dy: 20)
        suite.expect(!pad.recognizer.isSliding && !pad.recognizer.holdsScrolling && pad.events.count == before,
                     "a slide with nothing to change gives the page back and does not start again")
        pad.lift(1, 2); pad.land((3, 0.98, 0.4)); pad.move(3, dy: 10)
        suite.expect(near(pad.travel(.trailing), 10), "the next hand can slide")
    }

    private static func ordinaryUse(_ suite: TestSuite) {
        var pad = Pad()
        pad.land((1, 0.5, 0.5)); pad.move(1, dx: -70, dy: 20)
        suite.expect(pad.events.isEmpty, "pointing that ends up on an edge is still pointing")

        pad = Pad()
        pad.land((1, 0.02, 0.5)); pad.move(1, dx: 20)
        suite.expect(pad.events.isEmpty && !pad.recognizer.holdsScrolling, "moving off an edge is pointing")

        pad = Pad()
        pad.land((1, 0.02, 0.5), (2, 0.3, 0.5)); pad.move(1, 2, dy: 25)
        suite.expect(pad.events.isEmpty && !pad.recognizer.holdsScrolling,
                     "a two-finger scroll with one finger on the edge still scrolls")
        pad = Pad()
        pad.land((1, 0.02, 0.5)); pad.land((2, 0.3, 0.5), gap: 0.03); pad.move(1, 2, dy: 25)
        suite.expect(pad.events.isEmpty, "so does one whose second finger lands a moment later")

        pad = Pad()
        pad.land((1, 0.02, 0.5), (2, 0.05, 0.6), (3, 0.06, 0.4)); pad.move(1, 2, 3, dy: 25)
        suite.expect(pad.events.isEmpty, "three fingers belong to the system")

        pad = Pad()
        pad.land((1, 0.02, 0.5), length: 24); pad.move(1, dy: 25)
        suite.expect(pad.events.isEmpty && pad.recognizer.palms == [1], "a palm on the edge changes nothing")
        pad.land((2, 0.98, 0.5)); pad.move(2, dy: 10)
        suite.expect(near(pad.travel(.trailing), 10), "a finger can slide while a palm rests")

        // Sizes measured on a MacBook's trackpad.
        for (name, length, weight) in [("fingertip", 11.1, 1.52), ("thumb", 12.2, 1.86)] {
            pad = Pad()
            pad.land((1, 0.98, 0.4), length: length, weight: weight); pad.move(1, dy: 10)
            suite.expect(near(pad.travel(.trailing), 10), "the largest \(name) measured still slides")
        }
        for (length, weight) in [(15.2, 0.6), (16.3, 3.28), (17.6, 0.95)] {
            pad = Pad()
            pad.land((1, 0.98, 0.4), length: length, weight: weight); pad.move(1, dy: 10)
            suite.expect(pad.events.isEmpty, "the edge of a typing palm changes nothing (\(length))")
        }
        pad = Pad()
        pad.land((1, 0.98, 0.3), length: 10.8, weight: 0.27); pad.move(1, dy: 3)
        pad.spread(1, length: 19.4, weight: 6.56); pad.move(1, dy: 10)
        suite.expect(near(pad.travel(.trailing), 3) && pad.events.last == .slideEnded(.trailing)
                     && !pad.recognizer.isSliding,
                     "a palm that landed like a fingertip ends its slide once it spreads")
        pad.land((2, 0.02, 0.5)); pad.move(2, dy: 10)
        suite.expect(near(pad.travel(.leading), 10), "and a finger can slide while it rests")

        pad = Pad()
        pad.land((1, 0.02, 0.3), length: 12.1, width: 10.2, weight: 1.77); pad.move(1, dy: 20)
        suite.expect(near(pad.travel(.leading), 20), "the widest thumb measured still slides")
        pad = Pad()
        pad.land((1, 0.02, 0.3), length: 13, width: 12.5, weight: 0.9); pad.move(1, dy: 20)
        suite.expect(pad.events.isEmpty && pad.recognizer.palms == [1],
                     "a palm that covers little and is short is still too wide for a finger")
        pad = Pad()
        pad.tap(1, 0.98, 0.97)
        pad.land((2, 0.98, 0.97), length: 13, width: 12.5); pad.hold(0.04); pad.lift(2)
        suite.expect(pad.events.isEmpty, "and is never half of a double tap")
        pad = Pad()
        pad.land((1, 0.02, 0.1)); pad.move(1, dy: 10, frames: 4)
        for _ in 0..<5 {
            pad.move(1, dy: 4, frames: 1)
            pad.spread(1, length: 14.5, weight: 1.4)
        }
        pad.move(1, dy: 4, frames: 1); pad.move(1, dy: 6)
        suite.expect(near(pad.travel(.leading), 40) && pad.recognizer.isSliding,
                     "a fast swipe smears a fingertip long without ending its slide")
        pad.spread(1, length: 17.5, weight: 1.4)
        suite.expect(!pad.recognizer.isSliding && pad.recognizer.palms == [1],
                     "the side of a hand coming to rest still ends it")

        pad = Pad()
        pad.land((1, 0.5, 0.05)); pad.hold(0.5); pad.land((2, 0.98, 0.4)); pad.move(2, dy: 15)
        suite.expect(near(pad.travel(.trailing), 15), "a finger can slide while a thumb rests")
        pad = Pad()
        pad.land((1, 0.02, 0.3)); pad.hold(0.5); pad.land((2, 0.98, 0.4)); pad.move(2, dy: 15)
        suite.expect(near(pad.travel(.trailing), 15) && pad.travel(.leading) == 0,
                     "even when the thumb rests on the other slider")
        pad = Pad()
        pad.land((1, 0.02, 0.3)); pad.hold(0.5); pad.land((2, 0.4, 0.4), (3, 0.5, 0.4))
        suite.expect(!pad.recognizer.holdsScrolling, "a resting thumb never blocks another hand's scroll")

        pad = Pad()
        pad.sinceKey = 0.2
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 20)
        suite.expect(pad.events.isEmpty, "touches right after a key press are typing hands")
        pad = Pad { $0.ignoresTyping = false }
        pad.sinceKey = 0.2
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 20)
        suite.expect(near(pad.travel(.leading), 20), "unless that protection is off")
        pad = Pad()
        pad.land((1, 0.02, 0.4)); pad.sinceKey = 0.01; pad.frame(); pad.sinceKey = 5; pad.move(1, dy: 20)
        suite.expect(pad.events.isEmpty, "a key pressed over a waiting finger lets it go")
        pad = Pad()
        pad.land((1, 0.02, 0.4)); pad.move(1, dy: 10); pad.sinceKey = 0; pad.move(1, dy: 10)
        suite.expect(near(pad.travel(.leading), 20), "a key pressed during a slide does not stop it")

        pad = Pad { $0.needsModifier = true }
        pad.allowed = false
        pad.land((1, 0.02, 0.4)); pad.allowed = true; pad.move(1, dy: 20)
        suite.expect(pad.events.isEmpty, "the required key has to be down when the finger lands")
        pad = Pad { $0.needsModifier = true }
        pad.allowed = false
        pad.hover(1, 0.02, 0.4); pad.land((1, 0.02, 0.4)); pad.move(1, dy: 20)
        suite.expect(pad.events.isEmpty, "also when the sensor saw the finger before it touched")

        pad = Pad()
        pad.land((1, 0.02, 0.4)); pad.recognizer.buttonPressed(); pad.move(1, dy: 30)
        suite.expect(pad.events.isEmpty && !pad.recognizer.holdsScrolling,
                     "pressing the pad on an edge and moving is a drag, not a slide")
    }

    private static func taps(_ suite: TestSuite) {
        var pad = Pad()
        pad.tap(1, 0.97, 0.96); pad.hold(0.1); pad.tap(2, 0.96, 0.95)
        suite.expect(pad.events == [.doubleTap(.topRight)] && pad.recognizer.swallowsClick(at: pad.time + 0.1),
                     "two quick taps in a section run it and keep their clicks from the page")
        pad.hold(0.1); pad.tap(3, 0.97, 0.96)
        suite.expect(pad.events.count == 1, "a third tap starts over instead of running it again")

        pad = Pad()
        pad.tap(1, 0.97, 0.96); pad.hold(0.5); pad.tap(2, 0.97, 0.96)
        suite.expect(pad.events.isEmpty && !pad.recognizer.swallowsClick(at: pad.time + 1),
                     "slow taps are two single taps, and later clicks pass")
        pad = Pad()
        pad.tap(1, 0.97, 0.96, for: 0.4); pad.tap(2, 0.97, 0.96, for: 0.4)
        suite.expect(pad.events.isEmpty, "long presses are not taps")
        pad = Pad()
        pad.tap(1, 0.03, 0.96); pad.tap(2, 0.03, 0.96)
        suite.expect(pad.events.isEmpty && !pad.recognizer.swallowsClick(at: pad.time),
                     "a section with no action leaves its taps and clicks to macOS")
        pad = Pad { $0.sections["bottomRight"] = TrackpadSectionAction(kind: .command, payload: "  ") }
        pad.tap(1, 0.97, 0.03); pad.tap(2, 0.97, 0.03)
        suite.expect(pad.events.isEmpty, "so does an action still missing its command")
        pad = Pad { $0.sections["bottomRight"] = TrackpadSectionAction(kind: .playPause) }
        pad.tap(1, 0.97, 0.96); pad.tap(2, 0.97, 0.03)
        suite.expect(pad.events.isEmpty, "one tap in each of two sections is not a double tap")
        pad = Pad()
        for id in Int32(1)...2 {
            pad.land((id, 0.97, 0.96)); pad.recognizer.buttonPressed(); pad.hold(0.05); pad.lift(id)
        }
        suite.expect(pad.events.isEmpty, "a physical double click in a corner stays a double click")
        pad = Pad()
        pad.tap(1, 0.97, 0.96); pad.land((2, 0.98, 0.9)); pad.move(2, dy: -15)
        suite.expect(near(pad.travel(.trailing), -15), "a slide can still start inside a corner section")
        for section in TrackpadSection.allCases {
            var each = Pad { $0.sections = [section.rawValue: TrackpadSectionAction(kind: .playPause)] }
            let area = each.recognizer.map.area(of: section)
            let x = (area.minX + area.maxX) / 2, y = (area.minY + area.maxY) / 2
            each.tap(1, x, y); each.tap(2, x, y)
            suite.expect(each.events == [.doubleTap(section)], "\(section.rawValue) answers a double tap at its center")
        }
    }

    private static func otherGestures(_ suite: TestSuite) {
        var pad = Pad()
        pad.land((1, 0.4, 0.03)); pad.move(1, dx: 30); pad.lift(1); pad.hold(0.1)
        pad.land((2, 0.6, 0.03)); pad.move(2, dx: -30)
        suite.expect(pad.events == [.trackSwipe(right: true), .trackSwipe(right: false)],
                     "each swipe along the bottom edge changes track once")
        pad = Pad()
        pad.land((1, 0.4, 0.03)); pad.move(1, dx: 15, dy: 20)
        suite.expect(pad.events.isEmpty, "moving up from the bottom edge is pointing")
        pad = Pad { $0.trackSwipe = false }
        pad.land((1, 0.4, 0.03)); pad.move(1, dx: 30)
        suite.expect(pad.events.isEmpty, "the bottom swipe can be off")
        suite.expect(!TrackpadEdgeSettings().trackSwipe && !TrackpadEdgeSettings().controlCenterSwipe,
                     "both swipes wait to be chosen")

        pad = Pad()
        pad.land((1, 0.45, 0.97), (2, 0.55, 0.97)); pad.move(1, 2, dy: -20)
        suite.expect(pad.events == [.pulledDown], "two fingers down from the top edge pull once")
        pad = Pad()
        pad.land((1, 0.35, 0.97)); pad.land((2, 0.55, 0.97), gap: 0.04); pad.move(1, 2, dy: -20)
        suite.expect(pad.events == [.pulledDown], "the two fingers may land a moment apart")
        pad = Pad()
        pad.land((1, 0.45, 0.97), (2, 0.55, 0.97)); pad.move(1, 2, dx: 20)
        suite.expect(pad.events.isEmpty && !pad.recognizer.holdsScrolling, "sideways from there scrolls")
        pad = Pad()
        pad.land((1, 0.45, 0.8), (2, 0.55, 0.8)); pad.move(1, 2, dy: -20)
        suite.expect(pad.events.isEmpty, "a scroll that starts below the edge is a scroll")
    }

    private static func dial(_ suite: TestSuite) {
        var dial = TrackpadLevelDial(level: 0.533)
        suite.expect(dial.turn(by: 0.1, step: .smooth, sensitivity: 1, fine: false) == nil,
                     "a hair of travel changes nothing")
        var levels: [Double] = []
        for _ in 0..<200 {
            if let change = dial.turn(by: 1, step: .smooth, sensitivity: 1, fine: false) { levels.append(change.level) }
        }
        suite.expect(levels.first == 0.54 && levels == levels.sorted() && levels.last == 1,
                     "turning up only ever goes up, on whole percents, and stops at full")
        suite.expect(dial.turn(by: 5, step: .smooth, sensitivity: 1, fine: false) == nil,
                     "pushing past the end is quiet")
        let back = dial.turn(by: -2, step: .smooth, sensitivity: 1, fine: false)
        suite.expect(back != nil && back!.level < 1, "coming back from the end answers at once")

        dial = TrackpadLevelDial(level: 0)
        var marks = 0
        for _ in 0..<840 where dial.turn(by: 0.1001, step: .smooth, sensitivity: 1, fine: false)?.crossedMark == true {
            marks += 1
        }
        suite.expect(marks == 16 && dial.level == 1, "a full sweep crosses the sixteen marks of the keys")
        dial = TrackpadLevelDial(level: 0.5)
        suite.expect(dial.turn(by: 5.3, step: .key, sensitivity: 1, fine: false)?.level == 0.5625,
                     "key steps land where the keys do")
        dial = TrackpadLevelDial(level: 0)
        for _ in 0..<84 { _ = dial.turn(by: 1, step: .smooth, sensitivity: 1, fine: true) }
        suite.expect(near(dial.level, 0.25, 0.011), "fine control needs four times the travel")
        dial = TrackpadLevelDial(level: 0.02)
        suite.expect(dial.turn(by: -10, step: .smooth, sensitivity: 1, fine: false)
                     == .init(level: 0, crossedMark: false, hitEnd: true), "the bottom is an end too")
        suite.expect(TrackpadLevelDial(level: .nan).level == 0
                     && dial.turn(by: .nan, step: .smooth, sensitivity: 1, fine: false) == nil,
                     "an unreadable level or travel is never written")
    }

    private static func scrollHold(_ suite: TestSuite) {
        var hold = TrackpadScrollHold()
        suite.expect(!hold.swallows(phase: 0, momentum: 0, holding: true, at: 1), "a mouse wheel is never held")
        suite.expect(hold.swallows(phase: 1, momentum: 0, holding: true, at: 1)
                     && hold.swallows(phase: 0, momentum: 1, holding: false, at: 1.5),
                     "a held scroll keeps its momentum too")
        suite.expect(!hold.swallows(phase: 1, momentum: 0, holding: false, at: 2)
                     && !hold.swallows(phase: 0, momentum: 1, holding: false, at: 2.1),
                     "the next scroll and its momentum pass")
        hold.released(at: 3)
        suite.expect(hold.swallows(phase: 2, momentum: 0, holding: false, at: 3.1)
                     && !hold.swallows(phase: 1, momentum: 0, holding: false, at: 3.5),
                     "a flick at the end of a slide is held, and only that")

        // Phases: 1 began, 2 changed, 4 ended.
        hold = TrackpadScrollHold()
        _ = hold.swallows(phase: 1, momentum: 0, holding: true, at: 5)
        suite.expect(!hold.swallows(phase: 2, momentum: 0, holding: false, at: 5.1) && hold.beginsLate,
                     "a scroll let go after its start was held begins for the page there")
        suite.expect(!hold.swallows(phase: 2, momentum: 0, holding: false, at: 5.2) && !hold.beginsLate
                     && !hold.swallows(phase: 4, momentum: 0, holding: false, at: 5.3) && !hold.beginsLate
                     && !hold.swallows(phase: 0, momentum: 1, holding: false, at: 5.4),
                     "it begins once, and its end and momentum follow")
        _ = hold.swallows(phase: 1, momentum: 0, holding: true, at: 6)
        suite.expect(hold.swallows(phase: 4, momentum: 0, holding: false, at: 6.1)
                     && hold.swallows(phase: 0, momentum: 1, holding: false, at: 6.2),
                     "one that only ends never reaches the page")
    }

    private static func settings(_ suite: TestSuite) {
        var saved = TrackpadEdgeSettings()
        saved.layout = .top
        saved.trailing = .keyboardLight
        saved.sections = ["topLeft": TrackpadSectionAction(kind: .command, payload: "say hi")]
        suite.expect(TrackpadEdgeSettings.decode(saved.encoded()) == saved, "settings survive a save")
        suite.expect(TrackpadEdgeSettings.decode(nil) == TrackpadEdgeSettings()
                     && TrackpadEdgeSettings.decode(Data("no".utf8)) == TrackpadEdgeSettings(),
                     "missing or broken settings fall back to the defaults")
        let mixed = TrackpadEdgeSettings.decode(Data("""
        {"layout":"spiral","trailing":"brightness","thickness":9,"sensitivity":0,"reach":0.6,
         "sections":{"topLeft":{"kind":"teleport","payload":""},"topRight":{"kind":"timer","payload":"900"}}}
        """.utf8))
        suite.expect(mixed.layout == .sides && mixed.trailing == .brightness
                     && mixed.thickness == TrackpadEdgeSettings.thicknessRange.upperBound
                     && mixed.sensitivity(for: .volume) == TrackpadEdgeSettings.sensitivityRange.lowerBound
                     && mixed.reach == 0.5,
                     "an unknown choice resets only itself and numbers stay in range")
        let fresh = TrackpadEdgeSettings()
        suite.expect(fresh.sensitivity(for: .brightness) < fresh.sensitivity(for: .volume),
                     "brightness starts out calmer than volume")
        var tuned = fresh
        tuned.setSensitivity(0.5, for: .brightness)
        tuned.setSensitivity(9, for: .volume)
        let read = TrackpadEdgeSettings.decode(tuned.encoded())
        suite.expect(read == tuned && read.sensitivity(for: .brightness) == 0.5
                     && read.sensitivity(for: .volume) == TrackpadEdgeSettings.sensitivityRange.upperBound
                     && read.sensitivity(for: .keyboardLight) == fresh.sensitivity(for: .keyboardLight),
                     "each level keeps a sensitivity of its own")
        let chosen = TrackpadEdgeSettings.decode(Data(#"{"sensitivity":2}"#.utf8))
        suite.expect(chosen.sensitivity(for: .brightness) == 2 && chosen.sensitivity(for: .volume) == 2
                     && TrackpadEdgeSettings.decode(Data(#"{"sensitivity":1.25}"#.utf8)) == fresh,
                     "a sensitivity chosen before the levels had their own is kept")
        suite.expect(mixed.sections.keys.sorted() == ["topRight"] && mixed.action(for: .topRight).minutes == 180,
                     "an action from a newer version drops alone, and minutes stay in range")
    }
}
