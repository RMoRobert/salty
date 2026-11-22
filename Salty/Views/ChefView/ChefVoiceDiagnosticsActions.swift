//
//  ChefVoiceDiagnosticsActions.swift
//  Salty
//
//  Debug builds only. Share or clear the phase 0 diagnostics log.
//

#if DEBUG
import SwiftUI

@available(iOS 26.0, macOS 26.0, *)
struct ChefVoiceDiagnosticsActions: View {
    let listener: ChefVoiceListener

    var body: some View {
        ShareLink("Share Log", item: listener.diagnosticsLog)
        Button("Clear", action: listener.clearDiagnostics)
    }
}
#endif
