//
//  ChefVoiceCommandsModifier.swift
//  Salty
//
//  Attaches voice commands to Chef View's step area: owns the listener, starts and stops it with
//  the toggle and the app's activity, routes what it hears to the view model, and shows the status
//  strip above the steps (plus, in Debug builds, the phase 0 diagnostics panel below them).
//
//  OS 26+ only, applied through `chefVoiceCommands(viewModel:isEnabled:)`, which is a no-op on
//  earlier systems, so Chef View itself stays available on iOS 18 and macOS 15.
//

import SwiftUI
import SaltyCore

extension View {
    /// Voice commands for Chef View's steps, where the OS supports them.
    @ViewBuilder
    func chefVoiceCommands(
        viewModel: ChefViewModel, speaker: ChefStepSpeaker, isEnabled: Binding<Bool>
    ) -> some View {
        if #available(iOS 26.0, macOS 26.0, *), ChefVoiceSupport.isAvailable {
            modifier(ChefVoiceCommandsModifier(viewModel: viewModel, speaker: speaker, isEnabled: isEnabled))
        } else {
            self
        }
    }
}

@available(iOS 26.0, macOS 26.0, *)
private struct ChefVoiceCommandsModifier: ViewModifier {
    let viewModel: ChefViewModel
    let speaker: ChefStepSpeaker
    @Binding var isEnabled: Bool

    @State private var listener = ChefVoiceListener()
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsRunning

    #if os(macOS)
    /// macOS: listen only while this Chef View's window is the active one.
    @Environment(\.appearsActive) private var appearsActive
    #else
    /// iOS: listen while the app is on screen, including when it's inactive beside another app in
    /// Split View or under Control Center; stop once it's in the background.
    @Environment(\.scenePhase) private var scenePhase
    #endif

    #if DEBUG
    @AppStorage(ChefVoiceSupport.diagnosticsStorageKey) private var showsDiagnostics = false
    #endif

    private var shouldListen: Bool {
        #if os(macOS)
        isEnabled && appearsActive
        #else
        isEnabled && scenePhase != .background
        #endif
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if isEnabled {
                    ChefVoiceStatusBar(listener: listener)
                }
            }
            #if DEBUG
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isEnabled && showsDiagnostics {
                    ChefVoiceDiagnosticsPanel(listener: listener)
                }
            }
            #endif
            .onAppear {
                // Captures this value's binding and view model, which is all the handler needs.
                listener.onCommand = { command in perform(command) }
            }
            .onChange(of: shouldListen, initial: true) { _, listen in
                Task {
                    if listen {
                        await listener.start()
                    } else {
                        await listener.stop()
                    }
                }
            }
            .onDisappear {
                Task { await listener.stop() }
            }
            .onChange(of: speaker.isSpeaking, initial: true) { _, speaking in
                listener.isSpeakingAloud = speaking
            }
            .onChange(of: listener.lastHeard) { _, heard in
                guard let heard else { return }
                let message = heard.acted ? heard.summary : "\(heard.summary): nothing to do"
                AccessibilityNotification.Announcement(message).post()
            }
            .onChange(of: listener.status) { _, status in
                if status == .listening {
                    AccessibilityNotification.Announcement("Listening for voice commands").post()
                }
            }
    }

    private func perform(_ command: ChefVoiceCommand) -> Bool {
        switch command {
        case .stopListening:
            isEnabled = false
            return true
        case .readStep:
            guard let text = viewModel.readAloudText else { return false }
            speaker.speak(text, voiceOverIsRunning: voiceOverIsRunning)
            return true
        case .next, .previous, .goToStep:
            break
        }
        var acted = false
        withAnimation(.smooth) {
            acted = viewModel.perform(command)
        }
        return acted
    }
}
