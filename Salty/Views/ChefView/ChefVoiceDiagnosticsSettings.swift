//
//  ChefVoiceDiagnosticsSettings.swift
//  Salty
//
//  Debug builds only. The settings the phase 0 diagnostics panel compares: early vs. final results,
//  the pause an early result must stand for, and (iOS) the headset microphone.
//

#if DEBUG
import SwiftUI

@available(iOS 26.0, macOS 26.0, *)
struct ChefVoiceDiagnosticsSettings: View {
    @Bindable var listener: ChefVoiceListener

    var body: some View {
        Toggle("Early results", isOn: $listener.firesOnVolatileResults)
        #if os(iOS)
        Toggle("Headset mic", isOn: $listener.usesBluetoothHeadsetMicrophone)
        #endif
        Stepper(
            "Pause \(listener.pauseMilliseconds) ms",
            value: $listener.pauseMilliseconds, in: 0...1000, step: 50
        )
        .fixedSize()
        .disabled(!listener.firesOnVolatileResults)
    }
}
#endif
