//
//  ChefWidgetFeed.swift
//  Salty
//
//  The app's side of the Now Cooking widget: keeps its snapshot (ChefWidgetSnapshot) current and asks
//  WidgetKit to redraw when it changes. Driven by ChefLiveActivityCoordinator, so the widget's step is
//  always the Live Activity's step. iOS only.
//
//  Reloads requested while the app is in the background count against the widget's daily budget; one
//  per step change is well inside it, and nothing is saved or reloaded when nothing changed.
//

#if os(iOS)
import Foundation
import WidgetKit

@MainActor
final class ChefWidgetFeed {
    private var snapshot: ChefWidgetSnapshot

    init() {
        snapshot = ChefWidgetStore.load()
    }

    /// A recipe opened in Chef View: first in the widget's recent list.
    func chefViewOpened(recipeId: String, name: String, openLink: URL) {
        save(snapshot.recording(.init(id: recipeId, name: name, openLink: openLink)))
    }

    /// What the Live Activity shows now, or nil when none is running.
    func show(cooking: ChefWidgetSnapshot.Cooking?) {
        var updated = snapshot
        updated.cooking = cooking
        save(updated)
    }

    /// Brings the recent list in line with the library: renamed recipes take their new names and
    /// deleted ones (or ones from another library) drop out. `names` holds the ids still there.
    func refreshRecentRecipes(names: [String: String]) {
        var updated = snapshot
        updated.recentRecipes = snapshot.recentRecipes.compactMap { recipe in
            names[recipe.id].map { .init(id: recipe.id, name: $0, openLink: recipe.openLink) }
        }
        save(updated)
    }

    /// The recipe ids in the recent list, for `refreshRecentRecipes(names:)`.
    var recentRecipeIds: [String] {
        snapshot.recentRecipes.map(\.id)
    }

    private func save(_ updated: ChefWidgetSnapshot) {
        guard updated != snapshot else { return }
        snapshot = updated
        ChefWidgetStore.save(updated)
        WidgetCenter.shared.reloadTimelines(ofKind: ChefWidgetSnapshot.widgetKind)
    }
}
#endif
