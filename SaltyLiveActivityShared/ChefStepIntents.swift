//
//  ChefStepIntents.swift
//  Salty
//
//  The Next and Previous buttons on the Chef View Live Activity. iOS, and macOS 27.3 or later.
//
//  Compiled into both targets: SaltyLiveActivity names them in `Button(intent:)`, and the app runs
//  them. A `LiveActivityIntent` runs in the app's process, not the extension's -- the system wakes a
//  suspended Salty, or launches it in the background, and calls `perform()` there without bringing
//  it to the front. So `perform()` hands off to `ChefStepIntentRunner`, which each target defines for
//  itself: the app's moves the step through ChefLiveActivityCoordinator; the extension's does nothing,
//  since the system never calls it there.
//
//  Kept out of Shortcuts (`isDiscoverable`): they only make sense on the activity that carries the
//  recipe id. Siri / Shortcuts step commands are their own later phase.
//

#if os(iOS) || os(macOS)
import AppIntents

@available(macOS 27.3, *)
struct ChefNextStepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Next Step"
    static let description = IntentDescription("Moves Chef View to the next step.")
    static let isDiscoverable = false

    /// The recipe the activity was showing. A tap on a stale activity for another recipe does nothing.
    @Parameter(title: "Recipe ID")
    var recipeId: String

    init() {}

    init(recipeId: String) {
        self.recipeId = recipeId
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await ChefStepIntentRunner.step(.next, recipeId: recipeId)
        return .result()
    }
}

@available(macOS 27.3, *)
struct ChefPreviousStepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Previous Step"
    static let description = IntentDescription("Moves Chef View back a step.")
    static let isDiscoverable = false

    /// The recipe the activity was showing. A tap on a stale activity for another recipe does nothing.
    @Parameter(title: "Recipe ID")
    var recipeId: String

    init() {}

    init(recipeId: String) {
        self.recipeId = recipeId
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await ChefStepIntentRunner.step(.previous, recipeId: recipeId)
        return .result()
    }
}
#endif
