//
//  ChefVoiceAudioSession.swift
//  Salty
//
//  Turns the audio session on and off for Chef View voice commands. iOS only (macOS has no
//  AVAudioSession).
//
//  Activating and deactivating a session can take a noticeable moment (longer with Bluetooth audio
//  or another app's audio in play), and the synchronous `setActive` blocks whichever thread calls
//  it. ChefVoiceListener runs on the main actor, so on iOS 27 and later this uses the asynchronous
//  `activate` / `deactivate` instead, which don't block. Earlier systems have only `setActive`.
//
//  The functions are nonisolated and fetch `sharedInstance()` themselves: AVAudioSession isn't
//  Sendable, so the main actor can't hand one to the asynchronous calls.
//

#if os(iOS)
import AVFAudio

enum ChefVoiceAudioSession {
    /// Configures the session for listening and activates it.
    ///
    /// Mixes with whatever is playing (music, a podcast) instead of stopping it, and keeps output on
    /// the speaker rather than the receiver, which `.playAndRecord` would otherwise pick.
    /// - Parameter usingHeadsetMicrophone: Take audio from a Bluetooth headset's microphone
    ///   (switches the headset to its call profile).
    nonisolated static func activate(usingHeadsetMicrophone: Bool) async throws {
        let session = AVAudioSession.sharedInstance()
        var options: AVAudioSession.CategoryOptions = [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP]
        if usingHeadsetMicrophone { options.insert(.allowBluetoothHFP) }
        try session.setCategory(.playAndRecord, mode: .default, options: options)
        if #available(iOS 27.0, *) {
            _ = try await session.activate(options: [])
        } else {
            try session.setActive(true)
        }
    }

    /// Deactivates the session, letting audio another app paused resume. Failure is ignored: there's
    /// nothing useful to do about it once voice commands are off.
    nonisolated static func deactivate() async {
        let session = AVAudioSession.sharedInstance()
        if #available(iOS 27.0, *) {
            _ = try? await session.deactivate(options: .notifyOthersOnDeactivation)
        } else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
#endif
