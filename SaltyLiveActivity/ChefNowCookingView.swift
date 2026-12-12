//
//  ChefNowCookingView.swift
//  SaltyLiveActivity
//
//  The Now Cooking widget's content: the step being cooked, else the recipes cooked last, else a word
//  on what will show up here.
//

import SwiftUI
import WidgetKit

struct ChefNowCookingView: View {
    let entry: ChefNowCookingEntry

    var body: some View {
        if let cooking = entry.cooking {
            ChefWidgetCookingView(cooking: cooking)
        } else if !entry.snapshot.recentRecipes.isEmpty {
            ChefWidgetRecentView(recipes: entry.snapshot.recentRecipes)
        } else {
            ChefWidgetEmptyView()
        }
    }
}
