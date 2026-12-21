//
//  SaltyLiveActivityBundle.swift
//  SaltyLiveActivity
//
//  The extension's entry point: the Chef View Live Activity and the Now Cooking widget (see "Chef Live
//  Activity" in FEATURE_PLANS.md). On the Mac (macOS 27.3 or later, this target's minimum there) only the
//  Live Activity, which shows in the menu bar: the widget reads an App Group the Mac app doesn't have.
//

import SwiftUI
import WidgetKit

@main
struct SaltyLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        ChefLiveActivity()
        #if os(iOS)
        ChefNowCookingWidget()
        #endif
    }
}
