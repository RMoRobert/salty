//
//  MainView.swift
//  Salty
//
//  Created by Robert on 6/6/25.
//

import SwiftUI
import SaltyCore

struct MainView: View {
    // Own the root view model here (created once) rather than re-instantiating it inside `body`
    // on every render. `isNewLaunch` is set via the initializer so it's applied to the persisted
    // instance, not a throwaway one.
    @State private var viewModel = RecipeNavigationSplitViewModel(isNewLaunch: true)

    // Confirmation for a .saltyRecipe opened/AirDropped into Salty (the manual "Import from File…"
    // menu uses its own picker + sheet).
    @State private var importConfirmURL: URL?
    @State private var importConfirmNames: [String] = []
    @State private var showingImportConfirm = false

    /// Why a `salty://` link couldn't be followed, shown as an alert; nil when there is nothing to say.
    @State private var linkProblem: String?

    @State private var autoSync = AutoSyncCoordinator.shared

    /// Links an App Intent asked the app to open (Open Recipe, Import Recipe from Web); see `SaltyLinkInbox`.
    @State private var linkInbox = SaltyLinkInbox.shared

    #if os(iOS)
    /// Fires as the share extension leaves a page in `ImportInbox`; see `ImportInboxWatcher`.
    @State private var importInboxWatcher = ImportInboxWatcher.shared
    #endif

    // Raised when a user-initiated sync stopped because this device isn't connected to the server yet.
    // Hosted here rather than at each trigger so pull-to-refresh, the "Last synced" footer and the Sync
    // Now menu command all get the same prompt -- the same one Settings uses, so the app asks for a
    // password in exactly one voice.
    @State private var manualSync = ManualSyncRunner.shared
    @State private var syncService = SaltySyncService.shared

    #if os(macOS)
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.openWindow) private var openWindow
    #else
    @Environment(\.scenePhase) private var scenePhase
    #endif

    /// The sync runner and coordinator are app-wide, but their prompt and banner belong in one
    /// window at a time: bound in every main window, the password sheet and the failure banner
    /// used to appear in all of them at once.
    private var isFrontmostWindow: Bool {
        #if os(macOS)
        controlActiveState == .key
        #else
        scenePhase == .active
        #endif
    }

    /// The enrolment prompt, shown by the frontmost window only. Dismissing clears the request.
    private var showingEnrolmentPrompt: Binding<Bool> {
        Binding(
            get: { manualSync.needsEnrolment && isFrontmostWindow },
            set: { if !$0 { manualSync.needsEnrolment = false } }
        )
    }

    var body: some View {
        RecipeNavigationSplitView(viewModel: viewModel)
            .task { autoSync.start() }
            .overlay(alignment: .top) {
                if autoSync.showFailureBanner && isFrontmostWindow {
                    AutoSyncFailureBanner(
                        onRetry: { Task { await autoSync.retryNow() } },
                        onDismiss: { autoSync.dismissFailureBanner() },
                        onPause: { autoSync.pauseForOneDay() }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: autoSync.showFailureBanner)
            .syncPasswordPrompt(isPresented: showingEnrolmentPrompt,
                                username: syncService.serverUsername) { password in
                // Connect, then finish the sync the user actually asked for.
                Task { await manualSync.connectAndSync(password: password) }
            }
            .onOpenURL { handleIncomingURL($0) }
            // The same requests from inside the app, for the frontmost window: as they arrive, or once
            // a window comes to the front (an intent can run before the app has finished opening).
            .onAppear { openRequestedLink() }
            .onChange(of: linkInbox.pending) { openRequestedLink() }
            .onChange(of: isFrontmostWindow) { openRequestedLink() }
            .alert("Import Recipe", isPresented: $showingImportConfirm) {
                Button("Cancel", role: .cancel) { importConfirmURL = nil }
                Button("Add") {
                    if let url = importConfirmURL {
                        Task { await viewModel.importOpenedRecipeFile(url) }
                    }
                    importConfirmURL = nil
                }
            } message: {
                Text(importConfirmMessage)
            }
            // A page from the share sheet or a salty://import link: ask before opening Web Import on it. Asking user because may have
            // done this a while ago, forgotten, and don't want to take over the next launch. (Shortcuts action skips this since it's immediate.)
            .alert("Import shared recipe from web?", isPresented: showingWebImportOffer,
                   presenting: viewModel.webImportOffer) { page in
                Button("Cancel", role: .cancel) { viewModel.declineWebImportOffer() }
                Button("Import") { viewModel.acceptWebImportOffer(page) }
                    .keyboardShortcut(.defaultAction)
            } message: { page in
                Text("The page at \(page.host() ?? page.absoluteString) you shared to Salty will be opened in the Web Import dialog and scanned for recipe data.")
            }
            .alert("Can't Open Link", isPresented: showingLinkProblem) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(linkProblem ?? "")
            }
            #if os(iOS)
            // Pages shared to Salty from the share sheet wait in `ImportInbox` (the extension can't open
            // the app itself). Offered one at a time: when the app comes to the front (`initial`, in case
            // the scene is already active on the first pass), as the extension drops one in while the
            // app is in front beside it, then as each offer is declined or each import closes.
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { openNextSharedPage() }
            }
            .onChange(of: importInboxWatcher.appendCount) { openNextSharedPage() }
            .onChange(of: viewModel.isWebImporterPresented) { _, isUp in
                if !isUp { openNextSharedPageAfterDismissal() }
            }
            .onChange(of: viewModel.webImportOffer) { _, offer in
                if offer == nil { openNextSharedPageAfterDismissal() }
            }
            #endif
    }

    #if os(iOS)
    private func openNextSharedPage() {
        // A page being asked about, or a request already made but not yet presented, counts as presented,
        // or two triggers landing in the same update would each take a page and the first would be lost.
        guard viewModel.webImportOffer == nil, viewModel.webImportRequest == nil,
              !viewModel.isWebImporterPresented,
              let page = ImportInbox.takeNext() else {
            return
        }
        open(.importFromWeb(page), askBeforeImport: true)
    }

    /// The next shared page, once the alert just answered or the Web Import cover just closed has
    /// finished leaving. Asked any sooner, the next question never appears -- UIKit refuses a presentation
    /// while a dismissal is still animating and SwiftUI doesn't retry (seen on the iOS 27 simulator, even
    /// a turn later) -- and the page already taken out of the inbox for it would be stranded.
    private func openNextSharedPageAfterDismissal() {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            openNextSharedPage()
        }
    }
    #endif

    /// Opens what an App Intent left in `SaltyLinkInbox`, in the frontmost window only. An import asked
    /// for in Shortcuts opens without the question: running the action already answered it.
    private func openRequestedLink() {
        guard isFrontmostWindow, let link = linkInbox.take() else { return }
        open(link, askBeforeImport: false)
    }

    /// The "Import shared recipe from web" question. On iOS it waits while the Web Import cover is up (a link can arrive
    /// then) and is asked once the cover closes. Dismissing counts as Cancel; Import's own action has the
    /// page, so it still opens whichever order SwiftUI runs the two in.
    private var showingWebImportOffer: Binding<Bool> {
        Binding(
            get: {
                #if os(iOS)
                viewModel.webImportOffer != nil && !viewModel.isWebImporterPresented
                #else
                viewModel.webImportOffer != nil
                #endif
            },
            set: { if !$0 { viewModel.declineWebImportOffer() } }
        )
    }

    private var showingLinkProblem: Binding<Bool> {
        Binding(
            get: { linkProblem != nil },
            set: { if !$0 { linkProblem = nil } }
        )
    }

    private var importConfirmMessage: String {
        switch importConfirmNames.count {
        case 0: return "Add this recipe to your library?"
        case 1: return "Add “\(importConfirmNames[0])” to your library?"
        default: return "Add these \(importConfirmNames.count) recipes to your library?"
        }
    }

    /// Everything the system hands this window to open: `salty://` links (see `SaltyURL`) and
    /// .saltyRecipe files (opened from Finder or Files, or AirDropped).
    private func handleIncomingURL(_ url: URL) {
        if let link = SaltyURL(url) {
            // On macOS the Shortcuts action arrives this way too (see SaltyLinkInbox); only that one
            // link, claimed once, skips the import question.
            open(link, askBeforeImport: !linkInbox.claimIntentLink(link))
        } else if url.pathExtension.lowercased() == "saltyrecipe" {
            importConfirmURL = url
            importConfirmNames = RecipeFileImportHelper.peekRecipeNames(url)
            showingImportConfirm = true
        }
    }

    /// `askBeforeImport`: whether an import link waits for "Import shared recipe from web?" -- true for
    /// the share sheet and links from outside, false for the Shortcuts action.
    private func open(_ link: SaltyURL, askBeforeImport: Bool) {
        switch link {
        case .importFromWeb(let page):
            // Web Import is built on SwiftUI's WebView, so there is nothing to open it in before OS 26.
            if #available(iOS 26.0, macOS 26.0, *) {
                viewModel.receiveWebImport(page, askFirst: askBeforeImport)
            } else {
                linkProblem = "Web Import requires iOS 26 or macOS 26 or later."
            }
        case .recipe(let id):
            if !viewModel.showRecipe(id: id) {
                linkProblem = Self.missingRecipeMessage
            }
        case .chefView(let id, let scale):
            guard viewModel.showRecipe(id: id) else {
                linkProblem = Self.missingRecipeMessage
                return
            }
            let launch = ChefViewLaunch(recipeId: id, scalePercent: scale ?? 1.0)
            #if os(macOS)
            openWindow(id: "chef-view-window", value: launch)
            #else
            // The recipe's detail view presents it; see ChefViewRequest.
            ChefViewRequest.shared.request(launch)
            #endif
        }
    }

    private static let missingRecipeMessage =
        "That recipe isn't in this library. If it was added on another device, it may not have synced yet."
}

#Preview {
    MainView()
        .environment(ChefViewSessionStore())
}
