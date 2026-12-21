//
//  ChefLiveActivitySettingsSection.swift
//  Salty
//
//  The Settings toggle for the Chef View Live Activity: on iOS the Lock Screen and Dynamic Island, on
//  macOS 27.3 or later the menu bar. The system's own Live Activities switch for Salty still applies.
//

#if os(iOS) || os(macOS)
import SwiftUI

@available(macOS 27.3, *)
struct ChefLiveActivitySettingsSection: View {
    @AppStorage(ChefLiveActivitySettings.enabledStorageKey) private var isEnabled = true

    var body: some View {
        Section {
            Toggle(toggleTitle, isOn: $isEnabled)
                .onChange(of: isEnabled) {
                    ChefLiveActivityCoordinator.shared.settingDidChange()
                }
        } header: {
            Text("Chef View")
        } footer: {
            Text(footer)
                .font(.caption)
        }
    }

    private var toggleTitle: LocalizedStringKey {
        "Start Live Activity while in Chef Mode"
    }

    private var footer: LocalizedStringKey {
        #if os(macOS)
        "While you have a recipe open in Chef View, the current step shows in the menu bar until you finish it or quit Salty. (Live Activities must also be allowed for Salty in System Settings.)"
        #else
        "While you have a recipe open in Chef View, the current step shows in the Dynamic Island and on the lock screen, even while locked. (Live Activities must also be allowed for Salty in Settings app.)"
        #endif
    }
}
#endif
