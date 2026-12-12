//
//  SaltyLiveActivityBundle.swift
//  SaltyLiveActivity
//
//  The extension's entry point: the Chef View Live Activity and the Now Cooking widget (see "Chef Live
//  Activity" in FEATURE_PLANS.md).
//

import SwiftUI
import WidgetKit

@main
struct SaltyLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        ChefLiveActivity()
        ChefNowCookingWidget()
    }
}
