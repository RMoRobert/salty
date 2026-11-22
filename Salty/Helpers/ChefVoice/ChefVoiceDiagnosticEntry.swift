//
//  ChefVoiceDiagnosticEntry.swift
//  Salty
//
//  One line of the voice-command diagnostics log: a transcription result as it arrived, or an event
//  in the listener's life (started, route changed, interrupted). Phase 0 of the voice-command plan
//  (FEATURE_PLANS.md, Chef View v2) is measured from these, so each result carries its lag and the
//  command it fired, if any.
//

import Foundation
import SaltyCore

struct ChefVoiceDiagnosticEntry: Identifiable, Sendable {
    enum Kind: Sendable {
        /// An early, revisable result.
        case volatile
        /// The recognizer's settled text for a stretch of audio.
        case final
        case event
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    let text: String
    /// Seconds between the end of the speech a result covers and its arrival. Nil for events.
    let lagSeconds: Double?
    /// The command this result fired, if it fired one, and how many times.
    let fired: ChefVoiceCommandMatch?
    /// Anything worth flagging, e.g. an early result that fired and was then revised.
    let note: String?

    init(
        date: Date = .now, kind: Kind, text: String, lagSeconds: Double? = nil,
        fired: ChefVoiceCommandMatch? = nil, note: String? = nil
    ) {
        self.date = date
        self.kind = kind
        self.text = text
        self.lagSeconds = lagSeconds
        self.fired = fired
        self.note = note
    }

    /// One plain-text line, for the shareable log.
    var logLine: String {
        let time = date.formatted(.dateTime.hour().minute().second())
        let marker = switch kind {
        case .volatile: "V"
        case .final: "F"
        case .event: "•"
        }
        var line = "\(time) \(marker) \(text)"
        if let lagSeconds {
            line += " (+\(lagSeconds.formatted(.number.precision(.fractionLength(2))))s)"
        }
        if let fired {
            line += " → \(fired.command.spokenName)"
            if fired.count > 1 { line += " ×\(fired.count)" }
        }
        if let note { line += " [\(note)]" }
        return line
    }
}
