//
//  ChefWidgetLargeCookingView.swift
//  SaltyLiveActivity
//
//  The Now Cooking widget's large and full-page (iOS 27 portrait) sizes while a recipe is cooking:
//  the recipe and progress, the section heading on its own line, the whole step in large type, the
//  step after it, and Previous and Next at the bottom. The full-page size is a small Chef View on a
//  Home Screen page of its own, so its type and buttons are bigger still.
//

import SwiftUI
import WidgetKit

struct ChefWidgetLargeCookingView: View {
    let cooking: ChefWidgetSnapshot.Cooking
    /// The full-page portrait size rather than the half-page large one.
    let isFullPage: Bool

    private var state: ChefActivityAttributes.ContentState { cooking.state }

    var body: some View {
        VStack(alignment: .leading) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text(state.recipeName)
                        .font(isFullPage ? .title3 : .headline)
                        .bold()
                        .lineLimit(1)
                } icon: {
                    ChefActivityIcon()
                }
                Spacer()
                ChefActivityProgressText(state: state)
            }
            if state.totalStepCount > 0 {
                ProgressView(value: Double(state.completedStepCount), total: Double(state.totalStepCount))
                    .accessibilityLabel("Steps done")
                    .accessibilityValue("\(state.completedStepCount) of \(state.totalStepCount)")
                    .tint(.saltyBlue)
            }

            ChefWidgetLargeStepText(cooking: cooking, isFullPage: isFullPage)

            if let next = cooking.nextStepText {
                Divider()
                VStack(alignment: .leading) {
                    Text("Up Next")
                        .font(.caption)
                        .bold()
                        .foregroundStyle(.secondary)
                    Text(next)
                        .font(isFullPage ? .body : .footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(isFullPage ? 4 : 2)
                }
            }

            Spacer(minLength: 0)

            if state.totalStepCount > 0 {
                ChefActivityStepButtons(recipeId: cooking.recipeId, state: state)
                    .controlSize(isFullPage ? .extraLarge : .large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
