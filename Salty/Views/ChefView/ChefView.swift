//
//  ChefView.swift
//  Salty
//
//  Full-screen, large-print view for actually cooking from a recipe — legible from across the
//  kitchen, and (mirrored via AirPlay) from a TV.
//
//  Pure presentation: no new tables, no migrations, no sync. Cooking progress lives in the
//  app-level ChefViewSessionStore for the length of the app session; everything else here is a
//  display preference in @AppStorage.
//
//  Presented as a full-screen cover on iOS and as its own window on macOS (see SaltyApp's
//  "chef-view-window" scene), so the Chef View window can go full screen on a TV while the main
//  app stays usable.
//

import SwiftUI
import SaltyCore

struct ChefView: View {
    @State private var viewModel: ChefViewModel
    @Environment(\.dismiss) private var dismiss
    /// This view's claim on the display staying awake; see `ScreenSleepBlocker`.
    @State private var sleepHold: ScreenSleepBlocker.Hold?
    /// Whether this view has told the Live Activity coordinator it's on screen, so a repeated
    /// `onAppear` doesn't count it twice.
    @State private var isShownToLiveActivity = false

    @AppStorage(ChefViewDisplayStyle.storageKey) private var displayStyle: ChefViewDisplayStyle = .continuous
    @AppStorage(ChefViewTextSize.storageKey) private var textSizeLevel = ChefViewTextSize.defaultLevel
    /// Off at launch; see ChefVoiceCommandsState.
    @State private var voiceCommands = ChefVoiceCommandsState.shared
    /// Reads steps aloud, for the speaker button and the "read step" voice command.
    @State private var speaker = ChefStepSpeaker()

    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    /// The session store is handed in rather than read from the environment here, so the view model
    /// can be built in `init` (the environment isn't available yet at that point).
    init(recipe: Recipe, scaleFactor: Double = 1.0, sessionStore: ChefViewSessionStore) {
        _viewModel = State(
            initialValue: ChefViewModel(recipe: recipe, scaleFactor: scaleFactor, sessionStore: sessionStore)
        )
    }

    /// For the macOS window, whose Codable window value carries only a recipe id.
    init(recipeId: String, scaleFactor: Double = 1.0, sessionStore: ChefViewSessionStore) {
        _viewModel = State(
            initialValue: ChefViewModel(recipeId: recipeId, scaleFactor: scaleFactor, sessionStore: sessionStore)
        )
    }

    /// At compact width the directions take the whole screen and the ingredients move to a drawer:
    /// ingredients matter early, directions dominate mid-cook.
    /// Tells the Live Activity coordinator this Chef View is on screen (the Lock Screen / Dynamic Island
    /// / Mac menu bar activity, which can outlive this view), once its recipe is loaded. At most once
    /// per appearance.
    private func showToLiveActivity() {
        #if os(iOS) || os(macOS)
        guard #available(macOS 27.3, *), !isShownToLiveActivity, let recipe = viewModel.recipe else { return }
        isShownToLiveActivity = true
        ChefLiveActivityCoordinator.shared.chefViewAppeared(recipe: recipe, scaleFactor: viewModel.scaleFactor)
        #endif
    }

    private var isCompact: Bool {
        #if os(macOS)
        false
        #else
        horizontalSizeClass == .compact
        #endif
    }

    private var textSize: DynamicTypeSize {
        ChefViewTextSize.size(for: textSizeLevel)
    }

    var body: some View {
        VStack(spacing: 0) {
            #if !os(macOS)
            ChefViewHeaderBar(
                viewModel: viewModel,
                displayStyle: $displayStyle,
                textSizeLevel: $textSizeLevel,
                isVoiceCommandsEnabled: $voiceCommands.isEnabled,
                isCompact: isCompact,
                showsIngredientsButton: isCompact && viewModel.recipe != nil,
                // Only where there are steps to command, and only on systems that can listen.
                showsVoiceCommandsButton: ChefVoiceSupport.isAvailable && !viewModel.steps.isEmpty,
                onDone: { dismiss() }
            )
            Divider()
            #endif
            content
        }
        .background(
            LinearGradient(
                colors: [Color.recipeDetailPageBackgroundA, Color.recipeDetailPageBackgroundB],
                startPoint: .top, endPoint: .bottom
            )
            // Only the *background* crosses into the safe area; the bars above stay inside it, so
            // nothing lands under a notch or Dynamic Island. Without this the gradient stops at the
            // safe-area edge and leaves a plain strip along the top.
            .ignoresSafeArea()
        )
        .foregroundStyle(Color.recipeDetailBoxForeground)
        .fontDesign(.rounded)
        #if !os(macOS)
        // Cooking is the one screen that earns true full screen: the clock and Wi-Fi glyphs are
        // noise on a recipe being read from across the kitchen or mirrored to a TV, and the home
        // indicator sits directly under the controls bar. Both are requests — the system still
        // shows them when it needs to (during a call, for instance). "Done" stays in the header as
        // the way out, so hiding the system chrome never leaves the view without a visible exit.
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        #endif
        .navigationTitle(viewModel.recipeName)
        #if os(macOS)
        // The Mac's header is the window's unified toolbar, beside the recipe name in the title bar,
        // rather than a second bar repeating the name inside the window.
        .toolbar {
            ChefViewToolbar(
                viewModel: viewModel,
                displayStyle: $displayStyle,
                textSizeLevel: $textSizeLevel,
                isVoiceCommandsEnabled: $voiceCommands.isEnabled,
                showsVoiceCommandsButton: ChefVoiceSupport.isAvailable && !viewModel.steps.isEmpty
            )
        }
        #endif
        .task { await viewModel.loadRecipeIfNeeded() }
        // Paired explicitly rather than relying on task cancellation: the display must come back
        // under the system's control the moment Chef View goes away, on every exit path. The
        // external-display coordinator piggybacks on the same pairing — while this view is up, a
        // mirroring TV shows this recipe (see ExternalChefDisplayView); when it goes, the TV
        // returns to its placeholder.
        .onAppear {
            // One claim per appearance, however many times `onAppear` fires for it.
            if sleepHold == nil {
                sleepHold = ScreenSleepBlocker.shared.hold()
            }
            #if !os(macOS)
            ChefExternalDisplayCoordinator.shared.chefViewAppeared(
                ChefViewLaunch(recipeId: viewModel.recipeId, scalePercent: viewModel.scaleFactor)
            )
            #endif
            showToLiveActivity()
        }
        // A Chef View built from a recipe id (the Mac's Chef View window) loads its recipe after it
        // appears, so the Live Activity hears about it then.
        .onChange(of: viewModel.recipe?.id) {
            showToLiveActivity()
        }
        .onDisappear {
            speaker.stop()
            if let sleepHold {
                ScreenSleepBlocker.shared.release(sleepHold)
                self.sleepHold = nil
            }
            #if !os(macOS)
            ChefExternalDisplayCoordinator.shared.chefViewDisappeared(recipeId: viewModel.recipeId)
            #endif
            #if os(iOS) || os(macOS)
            if #available(macOS 27.3, *), isShownToLiveActivity {
                isShownToLiveActivity = false
                ChefLiveActivityCoordinator.shared.chefViewDisappeared(recipeId: viewModel.recipeId)
            }
            #endif
        }
        .sheet(isPresented: $viewModel.isIngredientsDrawerShowing) {
            ingredientsDrawer
        }
        // One dialog for both offers of the action (the controls bar link and the More menu). Its
        // message is what lets the buttons drop the word "Today" — the date is spelled out here.
        //
        // An alert rather than a confirmationDialog: on iPad a confirmation dialog is presented as a
        // popover, and a popover DROPS the `.cancel`-role button on the assumption that tapping
        // outside will do — so "Do Not Change" simply wouldn't appear there. An alert shows both
        // buttons on every platform and idiom, which is the point of spelling out the safe choice.
        .alert(
            "Mark as Prepared?",
            isPresented: $viewModel.isConfirmingMarkAsMade
        ) {
            Button("Mark as Prepared") {
                Task { await viewModel.markAsMade() }
            }
            // Named for what it does to the data rather than "Cancel": the dialog's whole job is to
            // make clear that confirming overwrites an existing date, so the way out should say the
            // date is left alone. Keeps `.cancel` role, so Esc still picks it.
            Button("Do Not Change", role: .cancel) { }
        } message: {
            Text("Set recipe's  \"Last Prepared\" date to today?")
        }
        // Lives here rather than on the controls bar, which isn't rendered at all for a recipe with
        // no directions — the More menu still offers the action there, so its failure needs to be
        // reportable from the same place the action is.
        .alert(
            "Could Not Save",
            isPresented: Binding(
                get: { viewModel.markAsMadeErrorMessage != nil },
                set: { if !$0 { viewModel.markAsMadeErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.markAsMadeErrorMessage = nil }
        } message: {
            Text(viewModel.markAsMadeErrorMessage ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.recipe == nil {
            ProgressView("Loading recipe…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.steps.isEmpty {
            ContentUnavailableView(
                "No Directions",
                systemImage: "list.number",
                description: Text("No directions in this recipe.")
            )
            // Fill the window like the other states do; left at its own size it shrank the whole
            // view to a band across the middle of the Mac window, with blank window above and below.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 0) {
                if !isCompact {
                    ChefViewIngredientsPane(viewModel: viewModel, scrollSync: .publishes)
                        .containerRelativeFrame(.horizontal) { length, _ in
                            min(max(length / 3, 260), 460)
                        }
                        .dynamicTypeSize(textSize)
                    Divider()
                }
                VStack(spacing: 0) {
                    Group {
                        switch displayStyle {
                        case .continuous:
                            ChefViewDirectionsList(viewModel: viewModel)
                        case .focus:
                            ChefViewFocusStepView(viewModel: viewModel)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .dynamicTypeSize(textSize)
                    Divider()
                    ChefViewControlsBar(viewModel: viewModel, speaker: speaker)
                }
            }
            // On the step area rather than the whole view: voice commands exist only where there
            // are steps, and the status strip belongs just under the header.
            .chefVoiceCommands(viewModel: viewModel, speaker: speaker, isEnabled: $voiceCommands.isEnabled)
            // A reading belongs to the step it was about; moving on cuts it off.
            .onChange(of: viewModel.currentStep?.id) { speaker.stop() }
        }
    }

    private var ingredientsDrawer: some View {
        NavigationStack {
            // Publishes too: at compact width the drawer is the only ingredient list there is, so
            // it's what a connected TV has to follow.
            ChefViewIngredientsPane(viewModel: viewModel, showsTitle: false, scrollSync: .publishes)
                .dynamicTypeSize(textSize)
                .background(Color.recipeDetailPageBackgroundA)
                .foregroundStyle(Color.recipeDetailBoxForeground)
                .fontDesign(.rounded)
                .navigationTitle("Ingredients")
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { viewModel.isIngredientsDrawerShowing = false }
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    ChefView(recipe: SampleData.sampleRecipes[0], sessionStore: ChefViewSessionStore())
}
