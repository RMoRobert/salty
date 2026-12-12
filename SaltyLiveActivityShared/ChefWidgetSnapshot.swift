//
//  ChefWidgetSnapshot.swift
//  Salty
//
//  What the Now Cooking widget shows: the Chef View step being cooked, if any, and the last few
//  recipes opened in Chef View. Compiled into both the app (which writes it, through ChefWidgetFeed)
//  and SaltyLiveActivity (which draws it). A widget can't see the Live Activity or the app's memory,
//  so this copy sits in the App Group (ChefWidgetStore).
//
//  The cooking part mirrors the Live Activity: it is there exactly while the app has one running,
//  with the same content, so the widget's Next and Previous run the activity's own intents. It goes
//  stale on the same schedule, since a killed app can't take it down when the system ends the activity.
//

import Foundation

struct ChefWidgetSnapshot: Codable, Hashable, Sendable {
    /// The widget's kind, for `StaticConfiguration` and for the app's reload requests.
    static let widgetKind = "ChefNowCooking"
    /// How many recipes the widget remembers. The large sizes list them all; the medium, the first three.
    static let recentLimit = 5
    /// How many recent recipes fit in a medium widget.
    static let mediumRecentCount = 3

    struct Cooking: Codable, Hashable, Sendable {
        var recipeId: String
        /// Chef View on this recipe, at the scale it's being cooked at: the Live Activity's own link.
        var openLink: URL
        var state: ChefActivityAttributes.ContentState
        /// The Live Activity's stale date. After it the widget stops showing the step, since the app may
        /// no longer be keeping it current.
        var freshUntil: Date
        /// The current step with more room than the Live Activity's copy in `state` (ActivityKit caps
        /// that at about 4KB), for the large and full-page sizes. Nil falls back to `state.stepText`.
        var stepText: String? = nil
        /// The step after this one, for the large sizes' "Up Next". Nil on the last step.
        var nextStepText: String? = nil
    }

    struct RecentRecipe: Codable, Hashable, Sendable, Identifiable {
        var id: String
        var name: String
        /// Chef View on this recipe.
        var openLink: URL
    }

    var cooking: Cooking?
    /// Most recent first, at most `recentLimit`.
    var recentRecipes: [RecentRecipe] = []

    /// This snapshot with `recipe` first in the recent list: moved up if it was already there (taking
    /// its new name), and the oldest dropped past the limit.
    func recording(_ recipe: RecentRecipe) -> ChefWidgetSnapshot {
        var copy = self
        copy.recentRecipes.removeAll { $0.id == recipe.id }
        copy.recentRecipes.insert(recipe, at: 0)
        copy.recentRecipes = Array(copy.recentRecipes.prefix(Self.recentLimit))
        return copy
    }

    /// The step to show at `date`, or nil once it has gone stale.
    func cooking(at date: Date) -> Cooking? {
        guard let cooking, cooking.freshUntil > date else { return nil }
        return cooking
    }

    /// When the widget should next redraw on its own, given it was built at `now`: when the step goes
    /// stale. Every other change comes from the app asking for a reload.
    func nextRefresh(after now: Date) -> Date? {
        cooking(at: now)?.freshUntil
    }
}
