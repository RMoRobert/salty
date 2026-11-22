//
//  MicrophoneSettingsURL.swift
//  Salty
//
//  Where to send someone who declined microphone access: Salty's own page in Settings on iOS (which
//  carries the Microphone switch), the Microphone privacy pane in System Settings on macOS.
//
//  The iOS constant is UIKit's, imported for nothing else: SwiftUI has no equivalent, and spelling out
//  its value instead would rely on an undocumented string.
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif

enum MicrophoneSettingsURL {
    static var url: URL? {
        #if os(macOS)
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        #else
        URL(string: UIApplication.openSettingsURLString)
        #endif
    }
}
