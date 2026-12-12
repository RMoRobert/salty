//
//  ChefWidgetRecentView.swift
//  SaltyLiveActivity
//
//  The Now Cooking widget when nothing is cooking: the recipes last opened in Chef View, each a tap
//  away from Chef View again. The small size has room for one, the medium for three, the large sizes
//  for all of them, in bigger type.
//

import SwiftUI
import WidgetKit

struct ChefWidgetRecentView: View {
    /// Most recent first; never empty.
    let recipes: [ChefWidgetSnapshot.RecentRecipe]
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .systemSmall, let recipe = recipes.first {
            VStack(alignment: .leading) {
                ChefActivityIcon(height: 18)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Text("Last Cooked")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(recipe.name)
                    .font(.headline)
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(recipe.openLink)
        } else {
            VStack(alignment: .leading) {
                Label {
                    Text("Recently Cooked")
                        .font(.headline)
                } icon: {
                    ChefActivityIcon()
                        .accessibilityHidden(true)
                }
                ForEach(recipes.prefix(rowCount)) { recipe in
                    Link(destination: recipe.openLink) {
                        HStack {
                            Text(recipe.name)
                                .font(isLarge ? .title3 : .body)
                                .lineLimit(isLarge ? 2 : 1)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                    }
                    if isLarge {
                        Divider()
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var isLarge: Bool {
        family != .systemSmall && family != .systemMedium
    }

    private var rowCount: Int {
        isLarge ? recipes.count : ChefWidgetSnapshot.mediumRecentCount
    }
}
