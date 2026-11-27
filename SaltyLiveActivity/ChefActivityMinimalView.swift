//
//  ChefActivityMinimalView.swift
//  SaltyLiveActivity
//
//  The minimal presentation, shown when several Live Activities share the Dynamic Island: the shaker
//  inside a ring of steps done. The HIG prefers live information here over a static logo, as long as
//  the app stays recognizable; the shaker keeps it Salty and the ring keeps it live.
//

import SwiftUI

struct ChefActivityMinimalView: View {
    let state: ChefActivityAttributes.ContentState

    var body: some View {
        ZStack {
            if state.totalStepCount > 0 {
                ProgressView(value: Double(state.completedStepCount), total: Double(state.totalStepCount))
                    .progressViewStyle(.circular)
                    .tint(.saltyBlue)
            }
            ChefActivityIcon(height: 13)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cooking")
        .accessibilityValue(state.totalStepCount > 0 ? "\(state.completedStepCount) of \(state.totalStepCount) steps done" : "")
    }
}
