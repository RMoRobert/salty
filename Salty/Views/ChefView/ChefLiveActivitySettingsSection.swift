//
//  ChefLiveActivitySettingsSection.swift
//  Salty
//
//  The Settings toggle for the Chef View Live Activity. iOS only (macOS has no Live Activities).
//

#if os(iOS)
import SwiftUI

struct ChefLiveActivitySettingsSection: View {
    @AppStorage(ChefLiveActivitySettings.enabledStorageKey) private var isEnabled = true

    var body: some View {
        Section {
            Toggle("Show Cooking on Lock Screen", isOn: $isEnabled)
                .onChange(of: isEnabled) {
                    ChefLiveActivityCoordinator.shared.settingDidChange()
                }
        } header: {
            Text("Chef View")
        } footer: {
            Text("While you cook in Chef View, the current step shows on the Lock Screen and in the Dynamic Island. Anyone who can see your phone can see it. Live Activities must also be allowed for Salty in the Settings app.")
                .font(.caption)
        }
    }
}
#endif
