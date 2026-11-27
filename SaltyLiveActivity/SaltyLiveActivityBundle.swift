//
//  SaltyLiveActivityBundle.swift
//  SaltyLiveActivity
//
//  The extension's entry point. It hosts the Chef View Live Activity and nothing else: no Home Screen
//  widgets in v1 (see "Chef Live Activity" in FEATURE_PLANS.md).
//

import SwiftUI
import WidgetKit

@main
struct SaltyLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        ChefLiveActivity()
    }
}
