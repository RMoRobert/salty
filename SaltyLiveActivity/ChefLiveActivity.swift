//
//  ChefLiveActivity.swift
//  SaltyLiveActivity
//
//  The Chef View Live Activity: the current cooking step on the Lock Screen and in the Dynamic Island.
//  Draws only what the app put in the activity's content (ChefActivityAttributes); it never reads the
//  library. A tap opens Chef View on that recipe through the link the app supplied.
//

import SwiftUI
import WidgetKit

struct ChefLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ChefActivityAttributes.self) { context in
            ChefActivityLockScreenView(
                recipeId: context.attributes.recipeId, state: context.state, isStale: context.isStale
            )
                .widgetURL(context.attributes.openLink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ChefActivityIcon()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ChefActivityProgressText(state: context.state)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.recipeName)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack {
                        ChefActivityStepText(state: context.state, isStale: context.isStale, lineLimit: 3)
                        if context.state.totalStepCount > 0 {
                            ChefActivityStepButtons(recipeId: context.attributes.recipeId, state: context.state)
                        }
                    }
                }
            } compactLeading: {
                ChefActivityIcon()
            } compactTrailing: {
                ChefActivityProgressText(state: context.state, isCompact: true)
            } minimal: {
                ChefActivityIcon()
            }
            .widgetURL(context.attributes.openLink)
        }
    }
}
