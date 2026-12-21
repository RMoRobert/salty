//
//  ChefLiveActivity.swift
//  SaltyLiveActivity
//
//  The Chef View Live Activity: the current cooking step on the Lock Screen and in the Dynamic Island,
//  and in the menu bar on a Mac (macOS 27.3), which uses the compact presentation in limited width.
//  Draws only what the app put in the activity's content (ChefActivityAttributes); it does not directly
//  read the DB. A tap opens Chef View on that recipe through the link the app supplied.
//

import SwiftUI
import WidgetKit

struct ChefLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ChefActivityAttributes.self) { context in
            ChefActivityLockScreenView(
                recipeId: context.attributes.recipeId, state: context.state, isStale: context.isStale
            )
                // The HIG's standard Lock Screen margin for Live Activities, which lines them up with
                // notifications.
                .padding(14)
                .widgetURL(context.attributes.openLink)
        } dynamicIsland: { context in
            DynamicIsland {
                // The icon and the step count sit beside the camera, as in the compact presentation,
                // but pushed in against it: the HIG asks for content wrapped tightly around the camera
                // and kept out of the rounded corners, where they were clipped when left at the edges.
                DynamicIslandExpandedRegion(.leading) {
                    ChefActivityIcon()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ChefActivityProgressText(state: context.state)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.recipeName)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack {
                        // Two lines fit: iOS caps the expanded presentation at 160pt high.
                        ChefActivityStepText(state: context.state, isStale: context.isStale, lineLimit: 3)
                        if context.state.totalStepCount > 0 {
                            ChefActivityStepButtons(recipeId: context.attributes.recipeId, state: context.state)
                        }
                    }
                }
            } compactLeading: {
                ChefActivityCompactLeading(state: context.state)
            } compactTrailing: {
                ChefActivityCompactTrailing(state: context.state)
            } minimal: {
                ChefActivityMinimalView(state: context.state)
            }
            .widgetURL(context.attributes.openLink)
            // The HIG: tint the key line (shown around the island in Dark Mode) to match the content.
            .keylineTint(.saltyBlue)
        }
    }
}
