//
//  ChefActivityLockScreenView.swift
//  SaltyLiveActivity
//
//  The Lock Screen (and notification banner) presentation: recipe, the current step, then progress
//  beside Previous and Next.
//

import SwiftUI
import WidgetKit

struct ChefActivityLockScreenView: View {
    let recipeId: String
    let state: ChefActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text(state.recipeName)
                        .font(.headline)
                        .lineLimit(1)
                } icon: {
                    ChefActivityIcon()
                }
                Spacer()
                ChefActivityProgressText(state: state)
            }
            ChefActivityStepText(state: state, isStale: isStale, lineLimit: 4)
            if state.totalStepCount > 0 {
                // One row for both, so the step text gets the line a separate progress row would take
                // (iOS caps the Lock Screen presentation's height).
                HStack {
                    ProgressView(value: Double(state.completedStepCount), total: Double(state.totalStepCount))
                        .accessibilityLabel("Steps done")
                        .accessibilityValue("\(state.completedStepCount) of \(state.totalStepCount)")
                        .tint(.saltyBlue)
                    ChefActivityStepButtons(recipeId: recipeId, state: state)
                        .fixedSize()
                }
            }
        }
        // The HIG's standard Lock Screen margin for Live Activities, which lines them up with notifications.
        .padding(14)
    }
}
