//
//  ChefViewRequestHandler.swift
//  Salty
//
//  Opens Chef View when a `salty://recipe/<id>?chef=1` link asked for this recipe (see
//  ChefViewRequest). iOS only, where Chef View is this detail view's full-screen cover.
//
//  Never stacks a second cover: if Chef View for this recipe is already up anywhere, the request is
//  simply used up; if another recipe's Chef View is up, the request waits for it to close.
//

#if os(iOS)
import SwiftUI

struct ChefViewRequestHandler: ViewModifier {
    @Bindable var viewModel: RecipeDetailViewModel
    @State private var request = ChefViewRequest.shared
    @State private var liveActivity = ChefLiveActivityCoordinator.shared

    func body(content: Content) -> some View {
        content
            .onChange(of: request.pending, initial: true) { _, pending in
                // A request for another recipe, while this view has Chef View up: close it so the
                // requested one can open.
                if let pending, pending.recipeId != viewModel.recipeId, viewModel.isChefViewPresented {
                    viewModel.isChefViewPresented = false
                }
                presentIfReady()
            }
            .onChange(of: liveActivity.isAnyChefViewVisible) {
                presentIfReady()
            }
    }

    private func presentIfReady() {
        let recipeId = viewModel.recipeId
        guard request.pending?.recipeId == recipeId else { return }
        if viewModel.isChefViewPresented || liveActivity.isChefViewVisible(recipeId: recipeId) {
            // Already showing; nothing to open.
            _ = request.take(for: recipeId)
            return
        }
        // Another recipe's Chef View is still on its way out.
        guard !liveActivity.isAnyChefViewVisible, let launch = request.take(for: recipeId) else { return }
        viewModel.ingredientScalePercent = launch.scalePercent
        viewModel.isChefViewPresented = true
    }
}
#endif
