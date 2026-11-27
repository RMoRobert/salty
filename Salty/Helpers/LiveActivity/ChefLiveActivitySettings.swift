//
//  ChefLiveActivitySettings.swift
//  Salty
//
//  The one user preference for the Chef View Live Activity: whether to show it at all. On by default;
//  the system's own Live Activities switch (Settings ▸ Salty) still applies on top of it.
//

import Foundation

enum ChefLiveActivitySettings {
    /// `@AppStorage` key for the Settings toggle.
    static let enabledStorageKey = "chefLiveActivityEnabled"

    /// The toggle's value, for code outside a view. Unset means on.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledStorageKey) as? Bool ?? true
    }
}
