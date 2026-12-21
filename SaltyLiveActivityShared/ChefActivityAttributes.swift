//
//  ChefActivityAttributes.swift
//  Salty
//
//  What a Chef View Live Activity carries. Compiled into both the app (which starts, updates and ends
//  the activity) and SaltyLiveActivity (which only draws it), so the two always agree on the shape.
//
//  The content state is display text plus the session itself. The session is there so the activity
//  can rebuild Chef View progress if the app is killed while it runs: cooking progress lives only in
//  memory (ChefSessionState), and the activity on the Lock Screen is then the one copy left. See
//  "The activity is the snapshot" in FEATURE_PLANS.md. ActivityKit allows about 4KB, so the text is
//  clipped before it gets here (ChefActivityText) and there is no photo.
//
//  The type itself is plain Codable, so the app can build and test content on any platform; only the
//  ActivityKit conformance below is iOS-only.
//

import Foundation
#if os(iOS) || os(macOS)
import ActivityKit
#endif

struct ChefActivityAttributes: Codable, Hashable, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        // MARK: Display

        var recipeName: String
        /// "Step 3 of 9"; nil when the recipe has no steps.
        var progressLabel: String?
        /// The 3 in "Step 3 of 9", for the compact Dynamic Island's "3/9".
        var currentStepNumber: Int?
        /// The section the current step falls under, clipped.
        var sectionHeading: String?
        /// The current step, clipped. Nil when the recipe has no steps.
        var stepText: String?
        var completedStepCount: Int
        var totalStepCount: Int
        var isFinished: Bool
        var canGoToPreviousStep: Bool
        var canAdvance: Bool

        // MARK: Session (for rebuilding progress after the app was killed)

        var currentStepId: Int?
        /// Sorted, so equal sessions encode to equal content and an update with nothing new is a no-op.
        var completedStepIds: [Int]
        var checkedIngredientIds: [Int]
    }

    var recipeId: String
    /// Ingredient scale as a fraction (1.0 = unscaled), carried back into Chef View on tap.
    var scaleFactor: Double
    /// The recipe's `lastModifiedDate` when the activity started. Progress is positions in the recipe's
    /// arrays, so it is only good for this exact revision; an edit ends the activity.
    var recipeLastModifiedDate: Date
    /// Where a tap goes: Chef View for this recipe (a `salty://recipe/<id>?chef=1` link). Built by the
    /// app, so the extension doesn't need to know the link format.
    var openLink: URL
}

#if os(iOS) || os(macOS)
/// macOS 27.3 is the first Mac with Live Activities (in the menu bar).
@available(macOS 27.3, *)
extension ChefActivityAttributes: ActivityAttributes {}
#endif
