//
//  ChefVoiceListener.swift
//  Salty
//
//  Created by Robert on 11/6/2026
//
//  Listens for Chef View voice commands: microphone -> `SpeechAnalyzer` (on-device, OS 26+) ->
//  `ChefVoiceCommandParser` -> `onCommand`.
//
//  Usage rules:
//  - One listener per process max; starting one stops any other. Two Chef View windows (macOS or
//    iPad, for example) will therefore not both act on same speech.
//  - `stop()` may arrive while `start()` is still awaiting a permission prompt or a model download.
//    Every await in `start()` is followed by a generation check, and a superseded start tears down
//    whatever it had built rather than coming back.
//  - The analyzer and the audio side are separate. Interruptions and route changes (Siri, a call,
//    AirPods connecting) restart only the audio engine and tap. The analyzer keeps one continuous
//    timeline throughout, keeping lag metrics meaningful.
//
//  Currently in a testing/"phase 0" instrumentation: every result and event goes into `diagnostics` and the unified log
//  (subsystem "Salty", category "ChefVoice"), and `firesOnVolatileResults` switches between acting on
//  early results and waiting for final ones, so both can be compared on a real device.
//

import AVFAudio
import CoreMedia
import Foundation
import OSLog
import SaltyCore
import Speech

@available(iOS 26.0, macOS 26.0, *)
@Observable
@MainActor
final class ChefVoiceListener {

    enum Status: Equatable {
        case off
        case starting
        case downloadingModel
        case listening
        /// The microphone permission was declined. Its own case, not a `failed` message, so the
        /// status bar can offer a way to Settings.
        case microphoneDenied
        case failed(String)
    }

    /// A command as heard, kept for the "Heard “Next”" feedback. The id makes hearing the same
    /// command twice a change.
    struct Heard: Equatable {
        let id = UUID()
        let command: ChefVoiceCommand
        /// How many times in a row it was said ("next next" is 2).
        let count: Int
        /// False when the command was understood but there was nothing to do (no step 12).
        let acted: Bool

        /// "Back", or "Back 2 times".
        var summary: String {
            count > 1 ? "\(command.spokenName) \(count) times" : command.spokenName
        }
    }

    private(set) var status: Status = .off
    private(set) var lastHeard: Heard?
    private(set) var diagnostics: [ChefVoiceDiagnosticEntry] = []

    /// Carries out a command and says whether anything happened. Set by the owning view.
    @ObservationIgnored var onCommand: ((ChefVoiceCommand) -> Bool)?

    /// Phase 0 comparison: act on early (volatile) results for speed, or wait for final ones for
    /// accuracy. A command acts once per utterance either way (once per repeat, for "next next").
    var firesOnVolatileResults = true {
        didSet { tracker.actsOnEarlyResults = firesOnVolatileResults }
    }

    /// Phase 0 tuning: how long an early result must stand unchanged before it acts. Long enough
    /// that "next we add the garlic" never acts on "next"; short enough to beat the final result,
    /// which arrived 0.4–1.1 s after speech ended in the first iPad test.
    var pauseMilliseconds = 350

    /// Set by the owner while Salty is reading a step aloud. The microphone hears that voice too, so
    /// results covering audio from the moment speech starts until shortly after it ends are dropped:
    /// a step that says "repeat the glaze" must not act. Without echo cancellation this is also why
    /// "stop" can't interrupt the reading.
    var isSpeakingAloud = false {
        didSet {
            guard oldValue != isSpeakingAloud else { return }
            let now = feed?.secondsFed ?? 0
            if isSpeakingAloud {
                ignoredAudio = (from: now, through: nil)
                // Drops a command still waiting out its pause. The tracker keeps its memory of what
                // already acted, so the final version of "read step" doesn't read the step again.
                pauseTask?.cancel()
                pauseTask = nil
            } else if let ignoredAudio {
                self.ignoredAudio = (from: ignoredAudio.from, through: now + Self.speechEchoTail)
            }
        }
    }

    #if os(iOS)
    /// Phase 0 comparison: take audio from a Bluetooth headset's microphone (AirPods). This
    /// switches the headset to its call profile, which also lowers the quality of music playing
    /// through it, so it is off by default. Takes effect at the next audio restart.
    var usesBluetoothHeadsetMicrophone = false {
        didSet {
            guard oldValue != usesBluetoothHeadsetMicrophone, status == .listening else { return }
            restartAudio(reason: "headset microphone setting changed")
        }
    }
    #endif

    // MARK: - Private state

    private let logger = Logger(subsystem: "Salty", category: "ChefVoice")
    private static weak var active: ChefVoiceListener?
    private static let diagnosticsLimit = 200

    private var generation = 0
    private var analyzer: SpeechAnalyzer?
    private var feed: ChefVoiceAudioFeed?
    private var engine: AVAudioEngine?
    private var resultsTask: Task<Void, Never>?
    private var notificationTasks: [Task<Void, Never>] = []

    /// Decides when each result acts: after a pause for early results, once per repeat per
    /// utterance. See ChefVoiceUtteranceTracker.
    private var tracker = ChefVoiceUtteranceTracker()
    /// Runs the pause for the latest early result; cancelled by the next result.
    private var pauseTask: Task<Void, Never>?

    /// The stretch of the audio timeline that holds Salty's own voice; `through` is nil while it is
    /// still speaking. See `isSpeakingAloud`.
    private var ignoredAudio: (from: Double, through: Double?)?
    /// How long after speech ends its echo, and the recognizer's hold on it, can still turn up.
    private static let speechEchoTail = 0.5

    // MARK: - Start and stop

    func start() async {
        switch status {
        case .off, .failed, .microphoneDenied: break
        case .starting, .downloadingModel, .listening: return
        }
        if let other = Self.active, other !== self {
            await other.stop()
        }
        Self.active = self
        generation += 1
        let myGeneration = generation
        status = .starting
        record(.event, "Starting")

        do {
            let isMicrophoneAllowed = await AVAudioApplication.requestRecordPermission()
            guard myGeneration == generation else { return }
            guard isMicrophoneAllowed else {
                await tearDown()
                status = .microphoneDenied
                record(.event, "Microphone access denied")
                return
            }

            guard let locale = await Self.commandLocale() else {
                throw ChefVoiceListenerError.speechModelUnavailable
            }
            guard myGeneration == generation else { return }

            let transcriber = SpeechTranscriber(
                locale: locale,
                transcriptionOptions: [],
                reportingOptions: [.volatileResults, .fastResults],
                attributeOptions: [.audioTimeRange]
            )
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                guard myGeneration == generation else { return }
                status = .downloadingModel
                record(.event, "Downloading the \(locale.identifier) speech model")
                try await request.downloadAndInstall()
                guard myGeneration == generation else { return }
            }

            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                throw ChefVoiceListenerError.noCompatibleAudioFormat
            }
            guard myGeneration == generation else { return }

            let feed = ChefVoiceAudioFeed(analyzerFormat: format)
            let analyzer = SpeechAnalyzer(
                modules: [transcriber],
                options: SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .lingering)
            )
            // Stored before the next await, so a stop() arriving during it has something to tear down.
            self.feed = feed
            self.analyzer = analyzer

            let context = AnalysisContext()
            context.contextualStrings[.general] = ChefVoiceCommandParser.contextualStrings
            try await analyzer.setContext(context)
            try await analyzer.prepareToAnalyze(in: format)
            guard myGeneration == generation else { return }

            resultsTask = Task { [weak self] in
                await self?.consumeResults(of: transcriber, generation: myGeneration)
            }
            try await analyzer.start(inputSequence: feed.inputs)
            guard myGeneration == generation else { return }

            try startAudio()
            observeAudioNotifications()
            status = .listening
            record(.event, "Listening (\(locale.identifier), \(format.sampleRate.formatted()) Hz)")
        } catch {
            guard myGeneration == generation else { return }
            await tearDown()
            status = .failed(error.localizedDescription)
            record(.event, "Could not start: \(error)")
        }
    }

    func stop() async {
        generation += 1
        let wasRunning = status != .off
        await tearDown()
        status = .off
        if Self.active === self { Self.active = nil }
        if wasRunning { record(.event, "Stopped") }
    }

    private func tearDown() async {
        notificationTasks.forEach { $0.cancel() }
        notificationTasks = []
        stopAudio()
        feed?.finish()
        feed = nil
        resultsTask?.cancel()
        resultsTask = nil
        if let analyzer {
            self.analyzer = nil
            await analyzer.cancelAndFinishNow()
        }
        pauseTask?.cancel()
        pauseTask = nil
        tracker = ChefVoiceUtteranceTracker(actsOnEarlyResults: firesOnVolatileResults)
        ignoredAudio = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    // MARK: - Audio

    private func startAudio() throws {
        guard let feed else { return }
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        // Mixes with whatever is playing (music, a podcast) instead of stopping it, and keeps output
        // on the speaker rather than the receiver, which `.playAndRecord` would otherwise pick.
        var options: AVAudioSession.CategoryOptions = [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP]
        if usesBluetoothHeadsetMicrophone { options.insert(.allowBluetoothHFP) }
        try session.setCategory(.playAndRecord, mode: .default, options: options)
        try session.setActive(true)
        #endif
        let engine = AVAudioEngine()
        try ChefVoiceAudioFeed.installTap(on: engine.inputNode, feed: feed)
        engine.prepare()
        try engine.start()
        self.engine = engine
        record(.event, "Audio started: \(Self.describeInput(engine))")
    }

    private func stopAudio() {
        guard let engine else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        self.engine = nil
    }

    private func restartAudio(reason: String) {
        record(.event, "Restarting audio: \(reason)")
        stopAudio()
        do {
            try startAudio()
        } catch {
            status = .failed("Voice commands stopped: \(error.localizedDescription)")
            record(.event, "Audio restart failed: \(error)")
            Task { await tearDown() }
        }
    }

    private func observeAudioNotifications() {
        // A new engine is made on every restart, so the configuration-change observer can't watch
        // one instance; it filters on the engine that's current when it fires.
        notificationTasks.append(Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: .AVAudioEngineConfigurationChange) {
                guard let self else { return }
                guard let engine = self.engine, (note.object as? AVAudioEngine) === engine else { continue }
                self.restartAudio(reason: "audio configuration changed")
            }
        })
        #if os(iOS)
        notificationTasks.append(Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification) {
                guard let self else { return }
                let rawType = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                switch rawType.flatMap(AVAudioSession.InterruptionType.init(rawValue:)) {
                case .began:
                    self.record(.event, "Audio interrupted")
                case .ended:
                    self.restartAudio(reason: "interruption ended")
                default:
                    break
                }
            }
        })
        notificationTasks.append(Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: AVAudioSession.routeChangeNotification) {
                guard let self else { return }
                let rawReason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                let reason = rawReason.flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
                self.record(.event, "Route changed (\(reason.map { String(describing: $0.rawValue) } ?? "?")): \(Self.describeRoute())")
            }
        })
        #endif
    }

    // MARK: - Results

    private func consumeResults(of transcriber: SpeechTranscriber, generation myGeneration: Int) async {
        do {
            for try await result in transcriber.results {
                guard myGeneration == generation else { return }
                handle(result)
            }
        } catch is CancellationError {
            return
        } catch {
            guard myGeneration == generation else { return }
            record(.event, "Transcription ended with an error: \(error)")
            status = .failed("Voice commands stopped: \(error.localizedDescription)")
            await tearDown()
        }
    }

    private func handle(_ result: SpeechTranscriber.Result) {
        let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let end = result.range.end.seconds
        let lag = (feed?.secondsFed ?? 0) - end
        if let ignoredAudio, end > ignoredAudio.from,
           ignoredAudio.through.map({ result.range.start.seconds < $0 }) ?? true {
            record(result.isFinal ? .final : .volatile, text, lag: lag, note: "ignored: Salty was speaking")
            return
        }
        let outcome = tracker.receive(
            text: text, start: result.range.start.seconds, end: end, isFinal: result.isFinal
        )

        // Every result cancels the pause in progress: it either replaces the early result that
        // was waiting, or shows the speaker kept talking.
        pauseTask?.cancel()
        pauseTask = nil
        if outcome.waitsForPause {
            let milliseconds = pauseMilliseconds
            pauseTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(milliseconds))
                guard !Task.isCancelled, let self else { return }
                self.pauseTask = nil
                let elapsed = self.tracker.pauseElapsed()
                guard elapsed.fire != nil || elapsed.note != nil else { return }
                let actNote = self.act(on: elapsed.fire)
                self.record(
                    .volatile, text, lag: (self.feed?.secondsFed ?? 0) - end, fired: elapsed.fire,
                    note: Self.joined(["after \(milliseconds) ms pause", elapsed.note, actNote])
                )
            }
        }

        let actNote = act(on: outcome.fire)
        record(
            result.isFinal ? .final : .volatile, text, lag: lag, fired: outcome.fire,
            note: Self.joined([outcome.note, actNote])
        )
    }

    /// Carries out a match, once per repeat, and echoes it. Returns a note when some or all of it
    /// had nothing to do (Next on the last step).
    private func act(on match: ChefVoiceCommandMatch?) -> String? {
        guard let match else { return nil }
        var actedCount = 0
        for _ in 0..<match.count {
            if onCommand?(match.command) ?? false { actedCount += 1 }
        }
        lastHeard = Heard(command: match.command, count: match.count, acted: actedCount > 0)
        if actedCount == match.count { return nil }
        return actedCount == 0 ? "nothing to do" : "acted \(actedCount) of \(match.count) times"
    }

    private static func joined(_ notes: [String?]) -> String? {
        let present = notes.compactMap { $0 }
        return present.isEmpty ? nil : present.joined(separator: "; ")
    }

    // MARK: - Diagnostics

    private func record(
        _ kind: ChefVoiceDiagnosticEntry.Kind, _ text: String, lag: Double? = nil,
        fired: ChefVoiceCommandMatch? = nil, note: String? = nil
    ) {
        let entry = ChefVoiceDiagnosticEntry(kind: kind, text: text, lagSeconds: lag, fired: fired, note: note)
        diagnostics.append(entry)
        if diagnostics.count > Self.diagnosticsLimit {
            diagnostics.removeFirst(diagnostics.count - Self.diagnosticsLimit)
        }
        // Everything the microphone hears is in this line: kitchen conversation, song lyrics. Readable
        // in the system log only in Debug builds, where it's needed to tune the matcher; a release
        // build redacts it there (and keeps the in-memory list, which only the Debug panel shows).
        #if DEBUG
        logger.info("\(entry.logLine, privacy: .public)")
        #else
        logger.info("\(entry.logLine, privacy: .private)")
        #endif
    }

    func clearDiagnostics() {
        diagnostics = []
    }

    /// The whole log as text, oldest first, for sharing from the diagnostics panel.
    var diagnosticsLog: String {
        diagnostics.map(\.logLine).joined(separator: "\n")
    }

    // MARK: - Helpers

    /// The command phrases are English, so the transcriber runs in English whatever the device
    /// language: the user's own English variant when they have one, otherwise US English.
    private static func commandLocale() async -> Locale? {
        let current = Locale.current
        if current.language.languageCode == .english,
           let match = await SpeechTranscriber.supportedLocale(equivalentTo: current) {
            return match
        }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
    }

    private static func describeInput(_ engine: AVAudioEngine) -> String {
        let format = engine.inputNode.outputFormat(forBus: 0)
        var description = "\(format.sampleRate.formatted()) Hz, \(format.channelCount) ch"
        #if os(iOS)
        description += ", \(describeRoute())"
        #endif
        return description
    }

    #if os(iOS)
    private static func describeRoute() -> String {
        let route = AVAudioSession.sharedInstance().currentRoute
        let inputs = route.inputs.map(\.portName).joined(separator: ", ")
        let outputs = route.outputs.map(\.portName).joined(separator: ", ")
        return "in: \(inputs.isEmpty ? "none" : inputs); out: \(outputs.isEmpty ? "none" : outputs)"
    }
    #endif
}
