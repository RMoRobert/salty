//
//  ChefActivityStepButtons.swift
//  SaltyLiveActivity
//
//  Previous and Next on the Lock Screen and the expanded Dynamic Island. Each runs its intent in the
//  app's process without opening Salty (see ChefStepIntents). Disabled where Chef View's own buttons
//  would be: Previous on the first step, Next once every step is done.
//

import AppIntents
import SwiftUI

struct ChefActivityStepButtons: View {
    let recipeId: String
    let state: ChefActivityAttributes.ContentState

    var body: some View {
        HStack {
            Button(intent: ChefPreviousStepIntent(recipeId: recipeId)) {
                Label("Previous Step", systemImage: "chevron.backward")
                    .labelStyle(.iconOnly)
                    .frame(maxWidth: .infinity)
            }
            .disabled(!state.canGoToPreviousStep)

            Button(intent: ChefNextStepIntent(recipeId: recipeId)) {
                // On the last step Next checks it off, like Chef View's Next.
                Label(state.nextButtonLabel, systemImage: "chevron.forward")
                    .labelStyle(.iconOnly)
                    .frame(maxWidth: .infinity)
            }
            .disabled(!state.canAdvance)
        }
        .buttonStyle(.bordered)
        .tint(.saltyBlue)
    }
}

private extension ChefActivityAttributes.ContentState {
    /// VoiceOver name for Next: "Next Step", or "Finish Last Step" when Next would complete the recipe.
    var nextButtonLabel: String {
        currentStepNumber == totalStepCount ? "Finish Last Step" : "Next Step"
    }
}
