//
//  ChefVoiceStatusBar.swift
//  Salty
//
//  The slim strip above Chef View's steps while Voice Commands is on: what the listener is doing,
//  and for a moment after each command, what it heard. State is carried by an icon and words, never
//  color alone.
//

import SwiftUI
import SaltyCore

@available(iOS 26.0, macOS 26.0, *)
struct ChefVoiceStatusBar: View {
    let listener: ChefVoiceListener

    /// The command to echo back, cleared a moment after it arrives.
    @State private var echoed: ChefVoiceListener.Heard?
    @Environment(\.openURL) private var openURL
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    /// At iPhone width the Open Settings button goes under the message rather than beside it: beside
    /// it, the button took a third of the row and squeezed the message into four lines.
    private var stacksButtonUnderMessage: Bool {
        #if os(macOS)
        false
        #else
        horizontalSizeClass == .compact
        #endif
    }

    var body: some View {
        let layout = stacksButtonUnderMessage ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            Label {
                // No line limit: these messages are what to do next, and a truncated one (it was
                // "…for voice comman…" on iPhone) loses exactly the part that says it.
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: symbolName)
                    .symbolEffect(.pulse, isActive: listener.status == .listening && echoed == nil)
            }
            // Read as one sentence, but kept apart from the button so the button stays a button.
            .accessibilityElement(children: .combine)

            if listener.status == .microphoneDenied, let url = MicrophoneSettingsURL.url {
                Button("Open Settings") { openURL(url) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .task(id: listener.lastHeard?.id) {
            guard let heard = listener.lastHeard else { return }
            echoed = heard
            try? await Task.sleep(for: .seconds(2))
            if echoed?.id == heard.id { echoed = nil }
        }
    }

    private var message: String {
        if let echoed {
            return echoed.acted
                ? "Heard “\(echoed.summary)”"
                : "Heard “\(echoed.summary)”, but there’s nothing to do"
        }
        switch listener.status {
        case .off, .starting: return "Starting voice command listener…"
        case .downloadingModel: return "Downloading speech recognition model…"
        case .listening: return "Listening. Say phrases like “next,” “go back,” “step 3,” “read step,” or “stop listening.”"
        case .microphoneDenied:
            #if os(macOS)
            return "Salty needs microphone access for voice commands. Turn it on in System Settings."
            #else
            return "Salty needs microphone access for voice commands. Turn it on in Settings."
            #endif
        case .failed(let message): return message
        }
    }

    private var symbolName: String {
        if echoed != nil { return "checkmark.bubble" }
        switch listener.status {
        case .off, .starting: return "mic"
        case .downloadingModel: return "arrow.down.circle"
        case .listening: return "mic.fill"
        case .microphoneDenied: return "mic.slash"
        case .failed: return "exclamationmark.triangle"
        }
    }
}
