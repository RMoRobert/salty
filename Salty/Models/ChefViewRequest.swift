//
//  ChefViewRequest.swift
//  Salty
//
//  A request to open Chef View for a recipe, from a `salty://recipe/<id>?chef=1` link (the Chef View
//  Live Activity's tap). iOS only: there Chef View is a full-screen cover owned by the recipe's
//  RecipeDetailView, which the link can't reach directly. MainView selects the recipe and leaves the
//  request here; the detail view for that recipe takes it and presents Chef View. macOS opens the
//  Chef View window straight from MainView instead.
//

#if os(iOS)
import Observation

@MainActor
@Observable
final class ChefViewRequest {
    static let shared = ChefViewRequest()

    /// The Chef View waiting to be opened, if any. A newer request replaces an unopened one.
    private(set) var pending: ChefViewLaunch?

    func request(_ launch: ChefViewLaunch) {
        pending = launch
    }

    /// Removes and returns the request if it's for `recipeId`, so exactly one detail view acts on it.
    func take(for recipeId: String) -> ChefViewLaunch? {
        guard let launch = pending, launch.recipeId == recipeId else { return nil }
        pending = nil
        return launch
    }
}
#endif
