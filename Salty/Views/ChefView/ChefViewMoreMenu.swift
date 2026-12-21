//
//  ChefViewMoreMenu.swift
//  Salty
//
//  Chef View's More menu: the display style, Mark as Prepared, Start Over, and (debug builds) the
//  voice diagnostics switch.
//

import SwiftUI
import SaltyCore

struct ChefViewMoreMenu: View {
    let viewModel: ChefViewModel
    @Binding var displayStyle: ChefViewDisplayStyle
    /// True where voice commands are offered, which is where their diagnostics make sense.
    let showsVoiceDiagnosticsItem: Bool
    /// In the iPhone/iPad header bar (a square bordered icon) rather than the Mac window toolbar.
    var isInHeaderBar = true

    #if DEBUG
    @AppStorage(ChefVoiceSupport.diagnosticsStorageKey) private var showsVoiceDiagnostics = false
    #endif

    var body: some View {
        Menu {
            Picker("Display", selection: $displayStyle) {
                ForEach(ChefViewDisplayStyle.allCases) { style in
                    Label(style.displayName, systemImage: style.systemImage).tag(style)
                }
            }
            .pickerStyle(.inline)

            Divider()

            // The only place this action lives, so it also has to carry the feedback: once the date
            // is stamped it settles into a filled, disabled "Prepared Today" rather than a greyed-out
            // invitation to do something already done.
            Button(
                viewModel.didMarkAsMade ? "Prepared Today" : "Mark as Prepared",
                systemImage: viewModel.didMarkAsMade ? "checkmark.circle.fill" : "checkmark.circle"
            ) {
                viewModel.requestMarkAsMade()
            }
            .disabled(viewModel.isMarkingAsMade || viewModel.didMarkAsMade)

            Button("Start Over", systemImage: "arrow.counterclockwise") {
                withAnimation {
                    viewModel.startOver()
                }
            }
            .disabled(!viewModel.hasProgress)

            #if DEBUG
            if showsVoiceDiagnosticsItem {
                Divider()
                Toggle("Voice Diagnostics", systemImage: "waveform.badge.magnifyingglass", isOn: $showsVoiceDiagnostics)
            }
            #endif
        } label: {
            Label("More", systemImage: isLiquidGlassAvailable() ? "ellipsis" : "ellipsis.circle")
                .chefControlIcon(isSquare: isInHeaderBar)
        }
        .menuIndicator(.hidden)
        // Avoid stretching to fill on macOS 15 (OK on 26 without this):
        .fixedSize()
        #if os(macOS)
        .help("More")
        #endif
    }
}
