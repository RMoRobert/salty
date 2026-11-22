//
//  ChefVoiceDiagnosticsPanel.swift
//  Salty
//
//  Debug builds only. Phase 0 of the voice-command plan: shows every transcription result as it
//  arrives (V = early/volatile, F = final), its lag after the speech ended, and the command it
//  fired, plus the settings being compared: early vs. final results, the pause an early result
//  must stand for before it acts, and (iOS) the headset microphone. "Share Log" sends the log as text.
//

#if DEBUG
import SwiftUI
import SaltyCore

@available(iOS 26.0, macOS 26.0, *)
struct ChefVoiceDiagnosticsPanel: View {
    @Bindable var listener: ChefVoiceListener

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // One row where it fits (iPad, Mac); settings over actions where it doesn't (iPhone).
            ViewThatFits(in: .horizontal) {
                HStack {
                    ChefVoiceDiagnosticsSettings(listener: listener)
                    Spacer()
                    ChefVoiceDiagnosticsActions(listener: listener)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack { ChefVoiceDiagnosticsSettings(listener: listener) }
                    HStack {
                        Spacer()
                        ChefVoiceDiagnosticsActions(listener: listener)
                    }
                }
            }
            .toggleStyle(.button)
            .buttonStyle(.bordered)
            .controlSize(.small)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(listener.diagnostics.reversed()) { entry in
                        Text(entry.logLine)
                            .foregroundStyle(entry.fired == nil ? .secondary : .primary)
                            .bold(entry.fired != nil)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .font(.caption.monospaced())
            .frame(maxHeight: 160)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}
#endif
