//
//  ChefWidgetCookingView.swift
//  SaltyLiveActivity
//
//  The Now Cooking widget while a recipe is cooking: the Live Activity's content, with its Next and
//  Previous buttons, which run in the app just as they do on the Lock Screen (ChefStepIntents). The
//  medium size is the Lock Screen layout; the small one stacks it tighter; the large and full-page
//  sizes have their own (ChefWidgetLargeCookingView). A tap elsewhere opens Chef View.
//

import SwiftUI
import WidgetKit

struct ChefWidgetCookingView: View {
    let cooking: ChefWidgetSnapshot.Cooking
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                VStack(alignment: .leading) {
                    HStack {
                        ChefActivityIcon(height: 18)
                        Spacer()
                        ChefActivityProgressText(state: cooking.state, isCompact: true)
                    }
                    Text(cooking.state.recipeName)
                        .font(.headline)
                        .lineLimit(1)
                    ChefActivityStepText(state: cooking.state, isStale: false, lineLimit: 2)
                        .font(.footnote)
                    Spacer(minLength: 0)
                    if cooking.state.totalStepCount > 0 {
                        ChefActivityStepButtons(recipeId: cooking.recipeId, state: cooking.state)
                            .controlSize(.small)
                    }
                }
            case .systemMedium:
                ChefActivityLockScreenView(
                    recipeId: cooking.recipeId, state: cooking.state, isStale: false, stepLineLimit: 3
                )
            case .systemLarge:
                ChefWidgetLargeCookingView(cooking: cooking, isFullPage: false)
            default:
                // The iOS 27 full-page portrait size, named only behind an availability check.
                ChefWidgetLargeCookingView(cooking: cooking, isFullPage: true)
            }
        }
        .widgetURL(cooking.openLink)
    }
}
