import Domain
import PracticeAudio
import SwiftUI

/// The tuner (plan PLS-104): the string being tuned as a big note with its cents, a meter from 50 cents flat to 50 cents sharp with a green
/// in-tune zone and a marker, the word that says which way to turn the peg, and the strings of the chosen instrument on a headstock beside
/// their pegs. A string that has held in tune shows a large tick for a second, then the page calls the next one (`TuningRound`; design
/// `TunerFinish`). Tapping a string picks it and the tuner goes on from there by itself; Auto listens for any string.
struct TunerTool: View {
    let tuner: Tuner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var picking = false
    @State private var round: TuningRound
    @State private var ear = TunerEar()
    @State private var demo: TunerDemo?
    /// Finished strings, each of which taps the phone twice, and the last strings of a round, each of which adds a third tap.
    @State private var finishes = 0
    @State private var lastFinishes = 0

    /// How long after the first of the two taps the third one comes.
    private static let thirdTapSeconds = 0.28
    /// The large tick's second (the design's `finish_seconds`).
    private static let finishSeconds = 1.0

    init(tuner: Tuner) {
        self.tuner = tuner
        _round = State(initialValue: TuningRound(notes: tuner.tuning.notes))
        _demo = State(initialValue: TunerDemo(state: Tuner.demoState, tuning: tuner.tuning))
    }

    var body: some View {
        let shown = demo?.shown ?? TunerShown(tuner)
        VStack(spacing: PLSpace.s5) {
            PLCard(padding: 14) {
                VStack(spacing: 0) {
                    if tuner.strum.isOpen {
                        header
                        StrumResultsView(tuner: tuner) { send(.pick($0)) }.padding(.top, 10)
                    } else {
                        // At the accessibility sizes the tick and its words come first, so they show without scrolling.
                        if !typeSize.isAccessibilitySize { header }
                        TunerStage(
                            words: TunerWords(round: round, shown: shown, tuning: tuner.tuning, isListening: demo != nil || tuner.status == .listening),
                            round: round, shown: shown, tuning: tuner.tuning, isShort: tuner.kind.headstock == .sixInLine, reduceMotion: reduceMotion,
                            strum: openStrum)
                        if typeSize.isAccessibilitySize { header.padding(.top, 14) }
                        if let layout = tuner.kind.headstock {
                            TunerHeadstock(tuning: tuner.tuning, layout: layout, round: round, reduceMotion: reduceMotion || demo?.isStill == true) { pick($0) }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .sensoryFeedback(.success, trigger: finishes)
            .sensoryFeedback(.impact(weight: .heavy), trigger: lastFinishes)
            .plSheet(isPresented: $picking, detent: .large) { TunerPickerSheet(tuner: tuner) { picking = false } }
            if tuner.status == .denied {
                PLBanner(tone: .danger, title: "Microphone is off", message: "Allow the microphone for PraiseLineup in Settings to tune.") {
                    PLButton(title: "Open Settings", variant: .secondary, size: .sm) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } else if tuner.status == .unavailable {
                PLBanner(tone: .info, title: "No microphone", message: "This device has no input to listen with.")
            } else {
                Text(hint).plText(.footnote, color: PLColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PLSpace.s3)
            }
        }
        .onChange(of: shown) { listen() }
        .onChange(of: start) { startAgain() }
        .task(id: round.phase) {
            guard case .finished = round.phase, demo?.isStill != true else { return }
            try? await Task.sleep(for: .seconds(Self.finishSeconds))
            if !Task.isCancelled { send(.finishShown) }
        }
        .task(id: start) { await playDemo() }
    }

    @ViewBuilder private var header: some View {
        // The strum check's switch never shrinks, so at the accessibility sizes the sound button has a line of its own.
        let isStacked = typeSize.isAccessibilitySize && tuner.strum.isOpen
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 2))
        let controls = layout {
            TunerSoundButton(isOn: tuner.isSoundOn) { tuner.setSound(on: !tuner.isSoundOn) }
            TunerModeControl(tuner: tuner, round: round, auto: { send(.auto) }, strum: openStrum)
        }
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                TunerPickerRow(tuner: tuner) { picking = true }
                controls
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack {
                TunerPickerRow(tuner: tuner) { picking = true }
                Spacer()
                controls
            }
        }
    }

    /// What the round starts again with: an instrument or tuning, and the end of the tuner's session, which forgets the picked string. Stage mode over
    /// the page ends it too, and SwiftUI calls no `onDisappear` under its cover.
    private var start: String { "\(tuner.kind.rawValue) \(tuner.tuning.id) \(tuner.sessionsEnded)" }

    private var hint: LocalizedStringKey {
        if tuner.strum.isOpen { return "Strum all strings, then tap a string to start tuning from it." }
        if tuner.tuning.isChromatic { return "Play any note. The marker rests in the green when it is in tune." }
        return "Play one string at a time. Turn its peg until the marker rests in the green."
    }

    private func openStrum() {
        send(.strum)
        tuner.openStrum()
    }

    /// Hands the round what the tuner reads now.
    private func listen() {
        guard demo == nil, !tuner.strum.isOpen else { return }
        send(ear.reading(of: tuner).map { .heard($0) } ?? .quiet)
    }

    private func startAgain() {
        ear = TunerEar()
        send(.start(notes: tuner.tuning.notes))
        demo = TunerDemo(state: Tuner.demoState, tuning: tuner.tuning)
    }

    private func pick(_ string: Int) {
        send(.pick(string))
        demo?.pick()
    }

    private func send(_ event: TuningRound.Event) {
        for effect in round.handle(event) {
            switch effect {
            case .listenToAll: tuner.useAuto()
            case .hold(let string): tuner.lock(to: string)
            case .finished(let string, let next):
                let isLast = next == nil && !tuner.tuning.isChromatic
                tuner.playFinish(ofString: string, isLast: isLast)
                tap(isLast: isLast)
                AccessibilityNotification.Announcement(TunerWords.finished(string, next: next, tuning: tuner.tuning)).post()
            }
        }
    }

    /// An iPhone taps with each finish, whether or not the sound is on; an iPad cannot.
    private func tap(isLast: Bool) {
        finishes += 1
        guard isLast else { return }
        Task {
            try? await Task.sleep(for: .seconds(Self.thirdTapSeconds))
            lastFinishes += 1
        }
    }

    private func playDemo() async {
        guard let demo else { return }
        for event in demo.opening { send(event) }
        while self.demo?.isStill == false, !Task.isCancelled {
            if let event = self.demo?.step() { send(event) }
            try? await Task.sleep(for: .seconds(TunerDemo.stepSeconds))
        }
    }
}

/// What the page draws of the tuner's reading, from the microphone or from a demo.
struct TunerShown: Equatable {
    var target: StringReading?
    var isInTune = false
    var isHeld = false
    var cents: Int?
    var trail: [TunerDisplay.Sample] = []
    /// The reading VoiceOver's line is made from: the tuner's, once a second; nil takes the one shown.
    var spoken: StringReading?
}

extension TunerShown {
    @MainActor init(_ tuner: Tuner) {
        let cents = tuner.display.cents ?? tuner.target.map { Int($0.cents.rounded()) }
        self.init(target: tuner.target, isInTune: tuner.isInTune, isHeld: tuner.isHeld, cents: cents, trail: tuner.display.trail, spoken: tuner.spoken)
    }
}

/// The words of each state, in one place.
struct TunerWords: Equatable {
    enum Tone { case plain, off, good }
    var word: String
    var sub: String
    var tone = Tone.plain
    var spoken: String

    @MainActor init(round: TuningRound, shown: TunerShown, tuning: Tuning, isListening: Bool) {
        // The words come from the number shown, so both change together, at most six times a second.
        let cents = shown.cents ?? 0
        let flat = cents == 0 ? shown.target?.isFlat ?? false : cents < 0
        let centsWords = StringReading.centsText(abs(cents), flat: flat)
        let count = tuning.stringCount
        let peg = { (string: Int) in tuning.pegName(ofString: string) }
        func set(_ word: String, _ sub: String = "", _ tone: Tone = .plain, spoken: String? = nil) {
            (self.word, self.sub, self.tone) = (word, sub, tone)
            self.spoken = spoken ?? (sub.isEmpty ? word : "\(word), \(sub)")
        }
        (word, sub, spoken) = ("", "", "")
        switch round.phase {
        case .waiting where !isListening: set(String(localized: "Not listening"))
        case .waiting:
            if tuning.isChromatic {
                set(String(localized: "Play a note"))
            } else if let picked = round.picked {
                set(String(localized: "Play the \(peg(picked)) string"), String(localized: "Bring the marker into the green"))
            } else {
                set(String(localized: "Play a string"), String(localized: "Start with any string"))
            }
        case .tuning, .holding:
            let isHolding = if case .holding = round.phase { true } else { false }
            let word = isHolding ? String(localized: "Let it ring") : StringReading.instruction(flat: flat)
            let line = (shown.spoken ?? shown.target).map { Self.spokenLine($0, isHeld: shown.isHeld, tuning: tuning) } ?? ""
            set(word, centsWords, isHolding ? .good : .off, spoken: shown.isHeld ? String(localized: "Last reading: \(line)") : line)
        case .again(let string):
            let sub =
                tuning.isChromatic
                ? String(localized: "Play the next note")
                : round.next(after: string).map { String(localized: "Next, the \(peg($0)) string") } ?? String(localized: "All \(count) strings in tune")
            let name = shown.target?.pegName ?? ""
            let line = tuning.isChromatic ? String(localized: "\(name), in tune") : String(localized: "\(name) string, in tune")
            set(String(localized: "In tune"), sub, .good, spoken: shown.isHeld ? String(localized: "Last reading: \(line)") : line)
        case .calling(nil): set(String(localized: "Play the next note"))
        case .calling(let next?):
            set(
                String(localized: "Now play the \(peg(next)) string"),
                round.picked == nil ? String(localized: "Or any other string") : String(localized: "\(round.done.count) of \(count) strings done"))
        case .finished(let string):
            let next = round.next(after: string)
            set(
                String(localized: "\(Self.sentenceName(string, tuning: tuning)) is in tune"),
                next.map { String(localized: "Next, the \(peg($0)) string") } ?? String(localized: "Play the next note"), .good,
                spoken: Self.finished(string, next: next, tuning: tuning))
        case .allDone:
            set(String(localized: "All \(count) strings in tune"), String(localized: "Strum them once to check them together"), .good)
        }
    }

    /// What VoiceOver reads of a string being tuned. All of it comes from one reading, so the line changes no more often than the tuner's `spoken` does.
    private static func spokenLine(_ reading: StringReading, isHeld: Bool, tuning: Tuning) -> String {
        let word = !isHeld && abs(reading.cents) < InTuneHold().window ? String(localized: "Let it ring") : reading.instruction
        return tuning.isChromatic
            ? String(localized: "\(reading.pegName), \(word.lowercased()), \(reading.centsText)")
            : String(localized: "\(reading.pegName) string, \(word.lowercased()), \(reading.centsText)")
    }

    /// What VoiceOver says as a string finishes.
    static func finished(_ string: Int, next: Int?, tuning: Tuning) -> String {
        let name = sentenceName(string, tuning: tuning)
        if tuning.isChromatic { return String(localized: "\(name) in tune") }
        guard let next else { return String(localized: "All \(tuning.stringCount) strings in tune") }
        return String(localized: "\(name) in tune, next, the \(tuning.pegName(ofString: next)) string")
    }

    /// "Low E" at the start of a sentence and on the mode button; a Chromatic note by its name alone.
    static func sentenceName(_ string: Int, tuning: Tuning) -> String {
        let name = tuning.isChromatic ? StringReading(string: 0, cents: 0, tuning: tuning, midi: string).name : tuning.pegName(ofString: string)
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}

/// The note, the meter, the words and the pitch line; or the large tick in their place. Both share one frame, so nothing under them moves.
private struct TunerStage: View {
    let words: TunerWords
    let round: TuningRound
    let shown: TunerShown
    let tuning: Tuning
    /// The six-in-line headstock is the tallest: its card leaves out the pitch line and draws the rest smaller.
    let isShort: Bool
    let reduceMotion: Bool
    let strum: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    /// A held reading fades only the letter, the marker and the trail; the number and the words stay at full strength so they stay readable.
    static let heldOpacity = 0.55

    private var isFinish: Bool {
        switch round.phase {
        case .finished, .allDone: true
        default: false
        }
    }
    private var isReading: Bool {
        switch round.phase {
        case .tuning, .holding, .again: shown.target != nil
        default: false
        }
    }
    private var isAgain: Bool { if case .again = round.phase { true } else { false } }
    private var isGood: Bool { words.tone == .good }
    private var isHeld: Bool { isReading && shown.isHeld }

    var body: some View {
        ZStack {
            reading.opacity(isFinish ? 0 : 1)
            if isFinish { finish }
        }
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }

    /// Its spoken parts are each hidden during the finish: `accessibilityHidden(false)` round the whole shows VoiceOver the parts hidden inside it.
    private var reading: some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize { lastReadingTag.frame(minHeight: 44) }
            HStack(alignment: .bottom, spacing: 0) {
                Group { if typeSize.isAccessibilitySize { Color.clear.frame(height: 1) } else { lastReadingTag } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                note
                cents.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: isShort ? 74 : 82)
            TunerMeter(
                cents: isReading ? (isAgain ? 0 : shown.target?.cents) : nil, isGood: isGood, isAgain: isAgain, held: isHeld,
                hold: isHolding && !reduceMotion ? TunerEar.holdShare(shown.trail) ?? 0 : 0, reduceMotion: reduceMotion
            )
            .padding(.top, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Flat to sharp meter")
            .accessibilityValue(meterValue)
            .accessibilityHidden(isFinish)
            status.padding(.top, 6)
            if !isShort {
                PitchTrail(samples: isReading ? shown.trail : [], isGood: isGood)
                    .opacity(isHeld ? Self.heldOpacity : 1).padding(.top, 6)
                    .accessibilityHidden(true)
            }
        }
    }

    private var isHolding: Bool { if case .holding = round.phase { true } else { false } }

    private var meterValue: String {
        guard isReading, let cents = shown.cents else { return String(localized: "No reading") }
        return StringReading.centsText(abs(cents), flat: cents < 0)
    }

    private var toneColor: Color {
        switch words.tone {
        case .plain: PLColor.textPrimary
        case .off: PLColor.palette(colorScheme == .dark ? "dawn-300" : "dawn-600")
        case .good: PLColor.accent
        }
    }

    /// The tag keeps its place whether or not it shows, so nothing moves when a string goes quiet; VoiceOver hears it as the start of the status line instead.
    private var lastReadingTag: some View {
        Text("Last reading").font(PLFont.sans(600, 12, relativeTo: .caption)).lineLimit(1).fixedSize()
            .foregroundStyle(PLColor.textPrimary)
            .padding(.horizontal, 9).frame(minHeight: 24)
            .background(PLColor.surfaceSunken, in: Capsule())
            .opacity(isHeld ? 1 : 0)
            .accessibilityHidden(true)
            .accessibilityIdentifier("tuner-last-reading")
    }

    /// The letter to show: the string being read, picked or called; nil while any will do.
    private var letter: (name: String, octave: Int)? {
        if isReading, let target = shown.target { return (target.name, target.octave) }
        guard let string = round.current, !tuning.isChromatic else { return nil }
        return (tuning.noteName(ofString: string), tuning.octave(ofString: string))
    }

    private var note: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            PLFont.sansText(letter?.name ?? "–", 700, 70, relativeTo: .largeTitle, typeSize: .large)
            if let letter { Text(verbatim: "\(letter.octave)").font(PLFont.sans(600, 20, relativeTo: .title3)).foregroundStyle(PLColor.textSecondary) }
        }
        // The letter is far over any text size already, so it keeps the design's size and its row.
        .dynamicTypeSize(.large)
        .foregroundStyle(letter == nil ? PLColor.textTertiary : PLColor.textPrimary)
        .opacity(isHeld ? Self.heldOpacity : 1)
        .fixedSize().contentTransition(.identity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(letter.map { "\($0.name)\($0.octave)" } ?? String(localized: "No note"))
        .accessibilityIdentifier("tuner-note")
        .accessibilityHidden(isFinish)
    }

    /// The cents in whole numbers, in one fixed place right of the note. `TunerDisplay` changes the number at most six times a second; it never
    /// fades or slides between values, whatever Reduce Motion says. VoiceOver reads the status line instead.
    private var cents: some View {
        Text(verbatim: isReading ? shown.cents.map(TunerDisplay.text)?.replacingOccurrences(of: "-", with: "−") ?? "" : "")
            .font(PLFont.sans(700, 30, relativeTo: .title)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            .foregroundStyle(toneColor)
            .padding(.leading, 14).padding(.bottom, 8)
            .contentTransition(.identity)
            .transaction { $0.animation = nil }
            .accessibilityHidden(true)
            .accessibilityIdentifier("tuner-cents")
    }

    private var status: some View {
        VStack(spacing: 0) {
            Text(verbatim: words.word).font(PLFont.sans(700, 22, relativeTo: .title3)).foregroundStyle(toneColor).frame(minHeight: 26)
            Text(verbatim: words.sub).plText(.subhead, color: PLColor.textSecondary).frame(minHeight: 20)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.spoken)
        .accessibilityIdentifier(isFinish ? "" : "tuner-status")
        .accessibilityHidden(isFinish)
    }

    private var finish: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                TunerTick(size: typeSize.isAccessibilitySize ? 88 : isShort ? 84 : 112, reduceMotion: reduceMotion).id(round.phase)
                Text(verbatim: words.word).font(PLFont.sans(700, 25, relativeTo: .title2)).foregroundStyle(PLColor.accent)
                    .frame(minHeight: 30).padding(.top, isShort ? 10 : 14)
                Text(verbatim: words.sub).plText(.subhead, color: PLColor.textSecondary).frame(minHeight: 20)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(words.spoken)
            .accessibilityIdentifier("tuner-status")
            if case .allDone = round.phase {
                PLButton(title: "Strum all strings", action: strum).multilineTextAlignment(.center).padding(.top, 12)
                    .accessibilityIdentifier("tuner-strum-check")
            }
        }
    }
}

/// The large tick: it grows while its check draws and one ring leaves it. With Reduce Motion it is there whole.
private struct TunerTick: View {
    let size: CGFloat
    let reduceMotion: Bool
    @State private var isDrawn = false

    var body: some View {
        let drawn = isDrawn || reduceMotion
        ZStack {
            Circle().fill(PLColor.accentFill)
            Circle().strokeBorder(PLColor.accent, lineWidth: 3)
            TickMark().trim(from: 0, to: drawn ? 1 : 0)
                .stroke(PLColor.textOnAccent, style: StrokeStyle(lineWidth: size * 10 / 112, lineCap: .round, lineJoin: .round))
                .animation(.easeOut(duration: 0.26).delay(0.1), value: isDrawn)
        }
        .scaleEffect(drawn ? 1 : 0.55)
        .animation(.timingCurve(0.34, 1.4, 0.64, 1, duration: 0.36), value: isDrawn)
        .background {
            if !reduceMotion {
                Circle().strokeBorder(PLColor.accent, lineWidth: 3).scaleEffect(isDrawn ? 1.32 : 1).opacity(isDrawn ? 0 : 0.8)
                    .animation(.easeOut(duration: 0.6).delay(0.08), value: isDrawn)
            }
        }
        .frame(width: size, height: size)
        .onAppear { isDrawn = true }
    }
}

private struct TickMark: Shape {
    func path(in rect: CGRect) -> Path {
        let point = { (x: CGFloat, y: CGFloat) in CGPoint(x: rect.minX + x / 112 * rect.width, y: rect.minY + y / 112 * rect.height) }
        var path = Path()
        path.move(to: point(33, 58))
        path.addLine(to: point(50, 74))
        path.addLine(to: point(80, 41))
        return path
    }
}

/// The meter: -50 to +50 cents left to right, the green zone at the center, the marker where the string is. Past 50 the marker stops at the
/// edge. Chevrons point to the center while off. The ring closes round the zone as the string holds in it.
private struct TunerMeter: View {
    let cents: Double?
    let isGood: Bool
    let isAgain: Bool
    let held: Bool
    /// How much of the half second has passed, 0 to 1.
    let hold: Double
    let reduceMotion: Bool

    private static let middle: CGFloat = 31

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in track(width: geo.size.width) }.frame(height: 62)
            HStack {
                Text("Flat")
                Spacer()
                Text("Sharp")
            }
            .font(PLFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(PLColor.textSecondary)
            .padding(.horizontal, 12)
        }
    }

    private func track(width: CGFloat) -> some View {
        let center = width / 2
        let half = center - 18
        let x = { (c: Double) in center + CGFloat(max(-50, min(50, c)) / 50) * half }
        let window = InTuneHold().window
        // Four cents are drawn no narrower than the marker needs to be seen resting in them.
        let zone = max(14, half * window / 50)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10).fill(PLColor.accentSoft).frame(width: 2 * zone, height: 46).offset(x: center - zone, y: 8)
            Capsule().fill(PLColor.borderStrong).frame(width: half * 2, height: 2).offset(x: center - half, y: Self.middle - 1)
            ForEach(Array(stride(from: -50, through: 50, by: 10)), id: \.self) { t in
                if t != 0 {
                    let tall: CGFloat = abs(t) % 20 != 0 ? 16 : 12
                    Rectangle().fill(PLColor.borderStrong).frame(width: 1.5, height: tall).offset(x: x(Double(t)) - 0.75, y: Self.middle - tall / 2)
                }
            }
            Rectangle().fill(PLColor.accent).frame(width: 2.5, height: 46).offset(x: center - 1.25, y: 8)
            if let cents {
                if !isGood && !held {
                    let direction: CGFloat = cents < 0 ? 1 : -1
                    ForEach(0..<3, id: \.self) { i in
                        let at = x(cents) + direction * (24 + CGFloat(i) * 11)
                        if direction * (center - direction * (zone + 8) - at) > 0 {
                            Chevron(direction: direction)
                                .stroke(PLColor.palette("dawn-400"), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                                .frame(width: 6, height: 12).opacity([1, 0.6, 0.35][i]).offset(x: at - 3, y: Self.middle - 6)
                        }
                    }
                }
                let size: CGFloat = isAgain ? 44 : 22
                ZStack {
                    RoundedRectangle(cornerRadius: 11).fill(isGood ? PLColor.accentFill : PLColor.palette("dawn-400"))
                    // The volt fill alone is too faint on a white card.
                    if isGood { RoundedRectangle(cornerRadius: 11).strokeBorder(PLColor.accent, lineWidth: 1.5) }
                    if isAgain { Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(PLColor.textOnAccent) }
                }
                .frame(width: size, height: 30).offset(x: x(cents) - size / 2, y: Self.middle - 15)
                .opacity(held ? TunerStage.heldOpacity : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: cents)
            }
            if hold > 0 {
                HoldRing().trim(from: 0, to: hold).stroke(PLColor.accent, lineWidth: 4)
                    .frame(width: 2 * zone + 10, height: 56).offset(x: center - zone - 5, y: 3)
                    .animation(.linear(duration: 0.1), value: hold)
            }
        }
    }
}

/// A rounded box drawn clockwise from the middle of its top, so a trimmed one closes like a clock's hand.
private struct HoldRing: Shape {
    func path(in rect: CGRect) -> Path {
        let r: CGFloat = 14
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: r)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: r)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: r)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: r)
        path.closeSubpath()
        return path
    }
}

/// The last 4 seconds of measured cents as a line, flat below and sharp above the middle, the green band the in-tune window. Drawn whole at every
/// change, with nothing sliding, so Reduce Motion has nothing to stop.
private struct PitchTrail: View {
    let samples: [TunerDisplay.Sample]
    let isGood: Bool

    var body: some View {
        Canvas { ctx, size in
            let mid = size.height / 2
            let scale = (size.height / 2 - 2) / 50
            let window = InTuneHold().window
            ctx.fill(
                Path(roundedRect: CGRect(x: 0, y: mid - window * scale, width: size.width, height: window * 2 * scale), cornerRadius: 3),
                with: .color(PLColor.accentSoft))
            var center = Path()
            center.move(to: CGPoint(x: 0, y: mid))
            center.addLine(to: CGPoint(x: size.width, y: mid))
            ctx.stroke(center, with: .color(PLColor.borderStrong), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            guard let last = samples.last else { return }
            let point = { (s: TunerDisplay.Sample) in
                CGPoint(x: (size.width - 4) * (1 - CGFloat((last.at - s.at) / TunerDisplay.trailSeconds)), y: mid - CGFloat(max(-50, min(50, s.cents))) * scale)
            }
            var line = Path()
            for (i, s) in samples.enumerated() { i == 0 ? line.move(to: point(s)) : line.addLine(to: point(s)) }
            let color = isGood ? PLColor.accent : PLColor.textSecondary
            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            let end = point(last)
            ctx.fill(Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)), with: .color(color))
        }
        .frame(height: 30)
    }
}

private struct Chevron: Shape {
    let direction: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let a = direction > 0 ? rect.minX : rect.maxX
        let b = direction > 0 ? rect.maxX : rect.minX
        p.move(to: CGPoint(x: a, y: rect.minY))
        p.addLine(to: CGPoint(x: b, y: rect.midY))
        p.addLine(to: CGPoint(x: a, y: rect.maxY))
        return p
    }
}

/// The tuner without a microphone, for pictures and UI tests (`-plState tuner=demo...`): one still page, or strings played by a script through the
/// same round, timer and views as the microphone's.
struct TunerDemo {
    static let stepSeconds = 0.05
    /// One string of a script: where it starts, and how long it stays there before the peg turns it into tune.
    private struct Play {
        var string: Int
        var cents: Double
        var wait = 0.3
    }

    /// What brings the round to where the demo starts.
    private(set) var opening: [TuningRound.Event] = []
    private(set) var shown = TunerShown()
    private var plays: [Play] = []
    /// What plays once a string is tapped, so a UI test decides when it starts.
    private var playsOnPick: [Play] = []
    private var time = 0.0
    private var playedAt = 0.0
    private var restsAt: Double?
    private var hold = InTuneHold()
    private var isFirstStep = true
    private let tuning: Tuning
    var isStill: Bool { plays.isEmpty && playsOnPick.isEmpty }

    @MainActor init?(state: String?, tuning: Tuning) {
        guard let state, let still = Tuner.demo(state: state, tuning: tuning) else { return nil }
        self.tuning = tuning
        let last = max(0, tuning.stringCount - 1)
        // Chromatic names its notes by number; its demo plays the A string's A.
        let first = tuning.isChromatic ? 45 : 0
        func finish(_ strings: some Sequence<Int>) -> [TuningRound.Event] {
            strings.flatMap { string -> [TuningRound.Event] in [.heard(.init(string: string, cents: 0, isInTune: true)), .finishShown] }
        }
        let pick: [TuningRound.Event] = tuning.isChromatic ? [] : [.pick(0)]
        switch state {
        case "demo-wait": opening = pick
        case "demo-listen": break
        case "demo-hold":
            opening = pick + [.heard(.init(string: first, cents: 1, isHolding: true))]
            shown = Self.shown(first, cents: 1, tuning: tuning)
            shown.trail = (0...80).map { i in .init(at: Double(i) * 0.05, cents: i >= 74 ? 1 : -44 + Double(i) * 0.53) }
        case "demo-finish": opening = pick + finish([first]).dropLast()
        case "demo-call": opening = pick + finish([first])
        case "demo-call-auto": opening = finish([first])
        case "demo-all": opening = finish(tuning.isChromatic ? [first] : Array(0...last))
        case "demo-run":
            opening = pick
            plays = tuning.isChromatic ? [Play(string: first, cents: -28)] : (0...last).map { Play(string: $0, cents: $0 % 2 == 0 ? -28 : 21) }
        case "demo-last": (opening, plays) = (finish(0..<last), [Play(string: last, cents: 30)])
        case "demo-one": (opening, plays) = (pick, [Play(string: first, cents: -28)])
        case "demo-slip": (opening, plays, playsOnPick) = (pick, [Play(string: first, cents: -28)], [Play(string: first, cents: 9, wait: .infinity)])
        default:
            let target = still.target
            let string = tuning.isChromatic ? first : target.string
            let reading = TuningRound.Reading(string: string, cents: target.cents, isInTune: still.isInTune)
            let plucked = TuningRound.Reading(string: string, cents: target.cents, isInTune: still.isInTune, isNewPluck: true)
            opening = (still.isInTune ? [.heard(reading), .finishShown] : []) + [.heard(reading), .heard(plucked)]
            shown = TunerShown(target: target, isInTune: still.isInTune, isHeld: still.isHeld, cents: still.display.cents, trail: still.display.trail)
        }
    }

    private static func shown(_ string: Int, cents: Double, tuning: Tuning) -> TunerShown {
        let target =
            tuning.isChromatic
            ? StringReading(string: 0, cents: cents, tuning: tuning, midi: string) : StringReading(string: string, cents: cents, tuning: tuning)
        return TunerShown(target: target, cents: Int(cents.rounded()))
    }

    mutating func pick() {
        guard !playsOnPick.isEmpty else { return }
        plays = playsOnPick
        playsOnPick = []
        restsAt = nil
        playedAt = time
        hold.reset()
        isFirstStep = true
        shown.trail = []
    }

    /// Plays the script on for one step.
    mutating func step() -> TuningRound.Event? {
        guard let play = plays.first else { return nil }
        time += Self.stepSeconds
        if let restsAt, time >= restsAt {
            plays.removeFirst()
            self.restsAt = nil
            playedAt = time
            hold.reset()
            isFirstStep = true
            shown.trail = []
            return nil
        }
        let turning = max(0, time - playedAt - play.wait)
        let cents = play.cents * exp(-turning * 2.2)
        var next = Self.shown(play.string, cents: cents, tuning: tuning)
        next.trail = shown.trail.filter { time - $0.at < TunerDisplay.trailSeconds } + [.init(at: time, cents: cents)]
        next.isInTune = hold.update(cents: cents, at: Date(timeIntervalSince1970: time))
        shown = next
        // The string rings on through the large tick and the call.
        if next.isInTune, restsAt == nil { restsAt = time + 2.2 }
        let isPluck = isFirstStep
        isFirstStep = false
        return .heard(TunerEar.reading(string: play.string, cents: cents, isInTune: next.isInTune, isHeld: false, isNewPluck: isPluck, trail: next.trail))
    }
}
