//
//  ChefVoiceAudioFeed.swift
//  Salty
//
//  Carries microphone buffers from the audio engine's tap into the speech analyzer, converting each
//  one to the analyzer's format on the way.
//
//  Runs on the audio engine's real-time thread, not the main actor. That is why this is a plain
//  `@unchecked Sendable` class whose tap closure is formed in a `nonisolated` function: a closure
//  written inside a `@MainActor` type would be main-actor isolated, and Swift 6 traps the moment
//  the audio thread calls it. The running total of audio fed, which the main actor reads, sits
//  behind a `Mutex`; the converter is touched only from the tap, whose calls are serial.
//

import AVFAudio
import Speech
import Synchronization

@available(iOS 26.0, macOS 26.0, *)
final class ChefVoiceAudioFeed: @unchecked Sendable {
    /// What the analyzer reads. Ends when `finish()` is called.
    let inputs: AsyncStream<AnalyzerInput>

    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let analyzerFormat: AVAudioFormat
    /// Shared with the main actor, which reads it for the lag numbers.
    private let fed = Mutex<Double>(0)

    // Touched only from the tap, whose calls are serial; see the file comment.
    private var converter: AVAudioConverter?
    private var converterInputFormat: AVAudioFormat?

    init(analyzerFormat: AVAudioFormat) {
        self.analyzerFormat = analyzerFormat
        (inputs, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
    }

    /// Seconds of audio handed to the analyzer so far: the "now" of the analyzer's timeline, which
    /// starts at zero with the first buffer. A result's lag is this minus the end of its range.
    var secondsFed: Double {
        fed.withLock { $0 }
    }

    /// Installs the tap that feeds `feed`. `nonisolated` so the closure it forms is too (see the
    /// file comment). The input node's format can change between calls (AirPods connecting), so it
    /// is read each time; `append` rebuilds its converter when it does.
    nonisolated static func installTap(on input: AVAudioInputNode, feed: ChefVoiceAudioFeed) throws {
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw ChefVoiceListenerError.noMicrophone
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            feed.append(buffer)
        }
    }

    /// Converts one tap buffer and passes it on. Always converts, even when the formats already
    /// match: the conversion is also the copy, and the engine reuses its tap buffers.
    func append(_ buffer: AVAudioPCMBuffer) {
        if converterInputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: analyzerFormat)
            // No priming: priming pads the start of the stream with silence, which shifts every
            // result's time range.
            converter?.primeMethod = .none
            converterInputFormat = buffer.format
        }
        guard let converter else { return }

        let ratio = analyzerFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
        guard let output = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: capacity) else { return }
        var consumed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, output.frameLength > 0 else { return }
        let seconds = Double(output.frameLength) / analyzerFormat.sampleRate
        fed.withLock { $0 += seconds }
        continuation.yield(AnalyzerInput(buffer: output))
    }

    func finish() {
        continuation.finish()
    }
}
