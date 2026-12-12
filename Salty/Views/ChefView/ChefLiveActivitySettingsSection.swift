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
            Text("While you have a recipe open in Chef View, the current step shows in the Dynamic Island and on the lock screen, even while locked. (Live Activities must also be allowed for Salty.)")
                .font(.caption)
        }
    }
}
#endif
