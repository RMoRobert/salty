//
//  ChefLiveActivityCoordinator.swift
//  Salty
//
//  Starts, updates and ends the Chef View Live Activity: on iOS the Lock Screen and Dynamic Island, on
//  macOS 27.3 or later the menu bar.
//
//  Lifetime, as decided in FEATURE_PLANS.md ("Chef Live Activity"):
//  - Chef View appearing starts one, showing the step Chef View shows. One at a time: the Chef View
//    that appeared most recently wins.
//  - Leaving Chef View ends it if there was no progress (opening and backing out leaves nothing on
//    the Lock Screen) or the recipe is finished; otherwise it stays, so the cook can glance at it.
//  - Every session change for its recipe updates it, whoever made the change. The coordinator hears
//    about them through `ChefViewSessionStore.onSessionChange`.
//  - Editing or deleting the recipe ends it: progress is positions in the recipe's arrays. While
//    Chef View is up the end waits for it to close, since Chef View keeps cooking from its snapshot.
//  - At launch, a running activity is the one surviving copy of progress from a process that was
//    killed. If its recipe is unchanged, progress is restored from it; otherwise it is ended.
//
//  Unlike `ChefExternalDisplayCoordinator`, the activity outlives Chef View on purpose.
//
//  The Mac follows the same rules, plus two: quitting Salty ends the activity (`endForQuit`, from the
//  app delegate), and one found at launch is ended rather than restored. Quitting a Mac app is the
//  cook's own choice, where iOS killing a suspended app isn't, so nothing outlives the app there.
//
//  On iOS it also feeds the Now Cooking widget (ChefWidgetFeed): every recipe opened in Chef View goes
//  on the widget's recent list, and whatever the activity shows, the widget shows too. The Mac has no
//  Now Cooking widget yet.
//

#if os(iOS) || os(macOS)
import ActivityKit
import Foundation
import GRDB
import OSLog
import SQLiteData
import SaltyCore

@available(macOS 27.3, *)
@MainActor
@Observable
final class ChefLiveActivityCoordinator {
    static let shared = ChefLiveActivityCoordinator(store: .shared)

    /// How long an update is fresh. The system ends activities after 8 hours regardless; a stale one
    /// reads "Open Salty to continue". A long braise can sit on one step this long, so not shorter.
    static let staleInterval: TimeInterval = 3 * 60 * 60
    /// How long a recipe finished away from Chef View stays on the Lock Screen.
    static let finishedDismissalDelay: TimeInterval = 30 * 60

    /// Chef Views on screen now, by recipe id, counted: two iPad windows can show the same recipe.
    /// Observed by RecipeDetailView, so a tap on the activity waits for another recipe's Chef View to
    /// close before opening its own.
    private(set) var visibleChefViews: [String: Int] = [:]

    var isAnyChefViewVisible: Bool { !visibleChefViews.isEmpty }

    func isChefViewVisible(recipeId: String) -> Bool {
        visibleChefViews[recipeId, default: 0] > 0
    }

    // MARK: - State

    /// The one activity this coordinator runs, and what it needs to keep it current. Holds the
    /// activity's id rather than the `Activity` itself: that isn't Sendable, so each ActivityKit call
    /// looks it up afresh (see `ActivityCalls`).
    private struct Tracked {
        let activityId: String
        let recipeId: String
        let recipeLastModifiedDate: Date
        var recipeName: String
        let openLink: URL
        let navigator: ChefStepNavigator
        var lastState: ChefActivityAttributes.ContentState
        /// The stale date sent with `lastState`.
        var freshUntil: Date

        init(
            activity: Activity<ChefActivityAttributes>,
            recipeName: String,
            navigator: ChefStepNavigator,
            lastState: ChefActivityAttributes.ContentState,
            freshUntil: Date
        ) {
            activityId = activity.id
            recipeId = activity.attributes.recipeId
            recipeLastModifiedDate = activity.attributes.recipeLastModifiedDate
            openLink = activity.attributes.openLink
            self.recipeName = recipeName
            self.navigator = navigator
            self.lastState = lastState
            self.freshUntil = freshUntil
        }

        /// The same content, for the Now Cooking widget, plus the longer step and the one after it that
        /// its large sizes have room for.
        var widgetCooking: ChefWidgetSnapshot.Cooking {
            let session = ChefActivityContent.session(from: lastState, recipeLastModifiedDate: recipeLastModifiedDate)
            return .init(
                recipeId: recipeId,
                openLink: openLink,
                state: lastState,
                freshUntil: freshUntil,
                stepText: ChefActivityContent.widgetStepText(navigator: navigator, session: session),
                nextStepText: ChefActivityContent.nextStepText(navigator: navigator, session: session)
            )
        }

        /// Whether the activity is still on screen; the user can swipe it away.
        var isActive: Bool {
            Activity<ChefActivityAttributes>.activities.first { $0.id == activityId }?.activityState == .active
        }
    }

    @ObservationIgnored private let store: ChefViewSessionStore
    @ObservationIgnored @Dependency(\.defaultDatabase) private var database
    @ObservationIgnored private let logger = Logger(subsystem: "Salty", category: "LiveActivity")

    #if os(iOS)
    @ObservationIgnored private let widgetFeed = ChefWidgetFeed()
    #endif

    @ObservationIgnored private var tracked: Tracked? {
        didSet {
            #if os(iOS)
            widgetFeed.show(cooking: tracked?.widgetCooking)
            #endif
        }
    }
    /// Watches the tracked recipe's row for edits and deletion.
    @ObservationIgnored private var recipeWatch: Task<Void, Never>?
    /// Set when the recipe changed while its Chef View was on screen; the activity ends when it closes.
    @ObservationIgnored private var recipeChangedWhileVisible = false
    /// ActivityKit calls, one after another, so a later update can't land before an earlier one.
    @ObservationIgnored private var activityCalls: Task<Void, Never>?
    /// The launch-time rebuild. A button press that launched the app waits for it, since until then
    /// there is no session to move.
    @ObservationIgnored private var restoreTask: Task<Void, Never>?

    init(store: ChefViewSessionStore) {
        self.store = store
    }

    /// Called once at launch: listens for session changes and restores, or ends, whatever activity a
    /// previous run of the app left behind.
    func start() {
        store.onSessionChange = { [weak self] recipeId in
            self?.sessionDidChange(recipeId: recipeId)
        }
        #if os(iOS)
        restoreTask = Task {
            await restoreRunningActivities()
            // A step the widget kept from a previous run with no activity left behind it.
            if tracked == nil { widgetFeed.show(cooking: nil) }
        }
        Task { await refreshWidgetRecipes() }
        #else
        // Normally `endForQuit` already took it down; this catches a crash or a forced quit.
        for activity in Activity<ChefActivityAttributes>.activities {
            logger.info("Ending a Chef View Live Activity left from a previous run")
            end(activityId: activity.id)
        }
        #endif
    }

    /// Whether to show an activity at all: the in-app setting and the system's switch.
    private var isEnabled: Bool {
        ChefLiveActivitySettings.isEnabled && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    // MARK: - Chef View

    func chefViewAppeared(recipe: Recipe, scaleFactor: Double) {
        visibleChefViews[recipe.id, default: 0] += 1
        #if os(iOS)
        // The widget's recent list doesn't depend on the Live Activity setting.
        widgetFeed.chefViewOpened(
            recipeId: recipe.id,
            name: recipe.name,
            openLink: SaltyURL.chefView(recipeId: recipe.id, scale: scaleFactor).url
        )
        #endif
        guard isEnabled else {
            logger.info("No Chef View Live Activity: in-app setting \(ChefLiveActivitySettings.isEnabled), system switch \(ActivityAuthorizationInfo().areActivitiesEnabled)")
            return
        }

        let navigator = ChefStepNavigator(directions: recipe.directions)
        // Nothing to step through, nothing worth a Lock Screen banner.
        guard !navigator.cookableSteps.isEmpty else { return }

        if let tracked, tracked.recipeId == recipe.id,
           tracked.isActive,
           ChefActivityContent.isSameInstant(tracked.recipeLastModifiedDate, recipe.lastModifiedDate) {
            update(recipeName: recipe.name)
            return
        }
        endTracked()
        requestActivity(recipe: recipe, scaleFactor: scaleFactor, navigator: navigator)
    }

    func chefViewDisappeared(recipeId: String) {
        if let count = visibleChefViews[recipeId], count > 1 {
            visibleChefViews[recipeId] = count - 1
        } else {
            visibleChefViews.removeValue(forKey: recipeId)
        }
        guard let tracked, tracked.recipeId == recipeId, !isChefViewVisible(recipeId: recipeId) else { return }

        let session = store.state(for: recipeId)
        if recipeChangedWhileVisible || session.isPristine || tracked.navigator.isFinished(session) {
            endTracked()
        }
    }

    // MARK: - Live Activity buttons

    /// Next / Previous pressed on the activity (ChefStepIntents). Runs in this process whether Salty
    /// was in front, suspended, or launched in the background for it; Chef View, if it's open, and
    /// the activity both follow through the session store.
    func step(_ direction: ChefStepDirection, recipeId: String) async {
        await restoreTask?.value
        guard let tracked, tracked.recipeId == recipeId else {
            // No activity for this recipe any more (ended, replaced, or not restorable because the
            // library couldn't be read). Nothing to move.
            logger.info("Ignored a Live Activity step for \(recipeId): no matching activity")
            return
        }
        let navigator = tracked.navigator
        let stamp = tracked.recipeLastModifiedDate
        store.update(recipeId: recipeId) { session in
            session = navigator.moving(direction, from: session)
            // As ChefViewModel stamps its own changes, so Chef View keeps this progress next time.
            session.recipeLastModifiedDate = stamp
        }
    }

    // MARK: - Settings

    /// The Settings toggle changed. Off ends the running activity; on takes effect at the next Chef View.
    func settingDidChange() {
        if !ChefLiveActivitySettings.isEnabled {
            endTracked()
        }
    }

    // MARK: - Session changes

    private func sessionDidChange(recipeId: String) {
        guard let tracked, tracked.recipeId == recipeId else { return }
        let session = store.state(for: recipeId)
        let isVisible = isChefViewVisible(recipeId: recipeId)

        if session.isPristine, !isVisible {
            // Start Over (or a reset) away from Chef View: nothing left to show.
            endTracked()
        } else if tracked.navigator.isFinished(session), !isVisible {
            // Finished with no Chef View to close: show the done state for a while, then go.
            let state = content(for: tracked, session: session)
            endTracked(final: state, dismissal: .after(.now.addingTimeInterval(Self.finishedDismissalDelay)))
        } else {
            update()
        }
    }

    // MARK: - Recipe edits

    private func recipeRowChanged(recipeId: String, lastModifiedDate: Date?) {
        guard let tracked, tracked.recipeId == recipeId else { return }
        if let lastModifiedDate, ChefActivityContent.isSameInstant(lastModifiedDate, tracked.recipeLastModifiedDate) {
            return
        }
        logger.info("Recipe \(recipeId) was edited or deleted; ending its Chef View Live Activity")
        if isChefViewVisible(recipeId: recipeId) {
            recipeChangedWhileVisible = true
        } else {
            endTracked()
            // The same rule ChefViewModel.recipeDidChange() applies on the next Chef View.
            store.reset(recipeId: recipeId)
        }
    }

    private func watchRecipe(id recipeId: String) {
        recipeWatch?.cancel()
        let database = database
        recipeWatch = Task { [weak self] in
            let observation = ValueObservation.tracking { db in
                try Date.fetchOne(
                    db,
                    sql: #"SELECT "lastModifiedDate" FROM "recipe" WHERE "id" = ?"#,
                    arguments: [recipeId]
                )
            }
            .removeDuplicates()
            do {
                for try await lastModifiedDate in observation.values(in: database) {
                    self?.recipeRowChanged(recipeId: recipeId, lastModifiedDate: lastModifiedDate)
                }
            } catch is CancellationError {
                // Stopped watching.
            } catch {
                self?.logger.error("Stopped watching recipe \(recipeId) for the Live Activity: \(error)")
            }
        }
    }

    // MARK: - Launch

    #if os(iOS)
    /// Rebuilds progress from an activity a killed process left running, or ends it. See the file
    /// header; the rule is in FEATURE_PLANS.md ("The activity is the snapshot").
    private func restoreRunningActivities() async {
        let running = Activity<ChefActivityAttributes>.activities
        logger.info("Launch: \(running.count) Chef View Live Activities left running")
        guard !running.isEmpty else { return }

        var restored = false
        for activity in running {
            guard !restored, tracked == nil, isEnabled, activity.activityState == .active,
                  (activity.content.staleDate ?? .distantFuture) > .now else {
                logger.info("Ending a leftover Chef View Live Activity (duplicate, disabled, inactive or stale)")
                end(activityId: activity.id)
                continue
            }
            let attributes = activity.attributes
            let recipe: Recipe?
            do {
                recipe = try await database.read { db in
                    try Recipe.where { $0.id.eq(attributes.recipeId) }.fetchOne(db)
                }
            } catch {
                // The library couldn't be read (a locked phone, an unreachable folder). Leave the
                // activity alone rather than end what may still be good progress.
                logger.error("Couldn't read recipe \(attributes.recipeId) to restore its Live Activity: \(error)")
                continue
            }
            // Something else may have started an activity while the read was in flight.
            guard tracked == nil, let recipe,
                  ChefActivityContent.isSameInstant(recipe.lastModifiedDate, attributes.recipeLastModifiedDate) else {
                logger.info("Ending the leftover Live Activity for \(attributes.recipeId): recipe edited, deleted, or already replaced")
                end(activityId: activity.id)
                continue
            }

            let state = activity.content.state
            tracked = Tracked(
                activity: activity,
                recipeName: recipe.name,
                navigator: ChefStepNavigator(directions: recipe.directions),
                lastState: state,
                freshUntil: activity.content.staleDate ?? freshUntil()
            )
            restored = true
            watchRecipe(id: recipe.id)
            let session = ChefActivityContent.session(
                from: state, recipeLastModifiedDate: attributes.recipeLastModifiedDate
            )
            logger.info("Restored Chef View progress for \(recipe.id) from its Live Activity")
            // Through the store's normal path, so a pristine or finished session is ended by the usual rules.
            store.update(recipeId: recipe.id) { $0 = session }
        }
    }

    // MARK: - Widget

    /// Brings the widget's recent list in line with the library at launch: names edited since, and
    /// recipes deleted (or from a library no longer open) dropped.
    private func refreshWidgetRecipes() async {
        let ids = widgetFeed.recentRecipeIds
        guard !ids.isEmpty else { return }
        do {
            let names = try await database.read { db in
                var names: [String: String] = [:]
                for id in ids {
                    if let recipe = try Recipe.where({ $0.id.eq(id) }).fetchOne(db) {
                        names[id] = recipe.name
                    }
                }
                return names
            }
            widgetFeed.refreshRecentRecipes(names: names)
        } catch {
            // Leave the list as it is; it's only a shortcut list.
            logger.error("Couldn't check the Now Cooking widget's recipes: \(error)")
        }
    }
    #endif

    #if os(macOS)
    // MARK: - Quit

    /// Whether quitting has an activity to take down, so a plain quit doesn't wait on anything.
    var hasActivity: Bool {
        tracked != nil || !Activity<ChefActivityAttributes>.activities.isEmpty
    }

    /// Ends every Chef View activity and returns once ActivityKit has, so the menu bar doesn't keep a
    /// step for an app that's gone. Called by the app delegate while the quit waits.
    func endForQuit() async {
        let others = Activity<ChefActivityAttributes>.activities.map(\.id).filter { $0 != tracked?.activityId }
        endTracked()
        for id in others {
            end(activityId: id)
        }
        await activityCalls?.value
    }
    #endif

    // MARK: - ActivityKit

    private func requestActivity(recipe: Recipe, scaleFactor: Double, navigator: ChefStepNavigator) {
        let attributes = ChefActivityAttributes(
            recipeId: recipe.id,
            scaleFactor: scaleFactor,
            recipeLastModifiedDate: recipe.lastModifiedDate,
            openLink: SaltyURL.chefView(recipeId: recipe.id, scale: scaleFactor).url
        )
        let state = ChefActivityContent.state(
            recipeName: recipe.name, navigator: navigator, session: store.state(for: recipe.id)
        )
        let staleDate = freshUntil()
        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: staleDate),
                pushType: nil
            )
            tracked = Tracked(
                activity: activity,
                recipeName: recipe.name,
                navigator: navigator,
                lastState: state,
                freshUntil: staleDate
            )
            recipeChangedWhileVisible = false
            watchRecipe(id: recipe.id)
            logger.info("Started the Chef View Live Activity for \(recipe.id)")
        } catch {
            // Off in Settings ▸ Salty, unsupported on this device, or too many activities.
            logger.error("Couldn't start the Chef View Live Activity: \(error)")
        }
    }

    /// Pushes the current session to the running activity, if it changed.
    private func update(recipeName: String? = nil) {
        guard var tracked else { return }
        if let recipeName { tracked.recipeName = recipeName }
        let state = content(for: tracked, session: store.state(for: tracked.recipeId))
        guard state != tracked.lastState else {
            self.tracked = tracked
            return
        }
        tracked.lastState = state
        tracked.freshUntil = freshUntil()
        self.tracked = tracked
        let activityId = tracked.activityId
        let content = ActivityContent(state: state, staleDate: tracked.freshUntil)
        enqueue { await ActivityCalls.update(activityId: activityId, content: content) }
    }

    /// Ends the running activity, if any, and stops watching its recipe.
    private func endTracked(
        final state: ChefActivityAttributes.ContentState? = nil,
        dismissal: ActivityUIDismissalPolicy = .immediate
    ) {
        guard let tracked else { return }
        self.tracked = nil
        recipeWatch?.cancel()
        recipeWatch = nil
        recipeChangedWhileVisible = false
        end(activityId: tracked.activityId, final: state, dismissal: dismissal)
    }

    private func end(
        activityId: String,
        final state: ChefActivityAttributes.ContentState? = nil,
        dismissal: ActivityUIDismissalPolicy = .immediate
    ) {
        let content = state.map { ActivityContent(state: $0, staleDate: nil) }
        enqueue { await ActivityCalls.end(activityId: activityId, content: content, dismissal: dismissal) }
    }

    private func content(for tracked: Tracked, session: ChefSessionState) -> ChefActivityAttributes.ContentState {
        ChefActivityContent.state(recipeName: tracked.recipeName, navigator: tracked.navigator, session: session)
    }

    private func freshUntil() -> Date {
        .now.addingTimeInterval(Self.staleInterval)
    }

    private func enqueue(_ call: @escaping @MainActor () async -> Void) {
        let previous = activityCalls
        activityCalls = Task {
            await previous?.value
            await call()
        }
    }
}

/// The ActivityKit calls, off the main actor. `Activity` isn't Sendable, so the main actor can't hand
/// one it holds to ActivityKit's async methods; each call looks the activity up by id instead, which
/// gives it a reference of its own.
@available(macOS 27.3, *)
private enum ActivityCalls {
    nonisolated static func update(
        activityId: String,
        content: ActivityContent<ChefActivityAttributes.ContentState>
    ) async {
        guard let activity = activity(id: activityId) else { return }
        await activity.update(content)
    }

    nonisolated static func end(
        activityId: String,
        content: ActivityContent<ChefActivityAttributes.ContentState>?,
        dismissal: ActivityUIDismissalPolicy
    ) async {
        guard let activity = activity(id: activityId) else { return }
        await activity.end(content, dismissalPolicy: dismissal)
    }

    nonisolated private static func activity(id: String) -> Activity<ChefActivityAttributes>? {
        Activity<ChefActivityAttributes>.activities.first { $0.id == id }
    }
}
#endif
