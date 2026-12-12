//
//  WebImportOfferTests.swift
//  SaltyTests
//
//  A page handed to Salty from outside (share sheet, `salty://import` link) is only offered: Web Import
//  opens on it when the user chooses Import, never on arrival, and Cancel drops it. The Shortcuts action
//  is the exception -- running it already said "import this" -- and opens Web Import at once.
//  Import still opens the page when the alert has already cleared the offer as it dismissed, since
//  SwiftUI doesn't promise which of the two runs first. Serialized like the other database suites: the
//  view model's `@FetchAll` properties resolve the database through swift-dependencies.
//

import Testing
import Foundation
import GRDB
import SQLiteData
@testable import Salty

@MainActor
@Suite(.serialized)
struct WebImportOfferTests {

    private let page = URL(string: "https://www.example.com/recipes/pie")!
    private let laterPage = URL(string: "https://www.example.com/recipes/cake")!

    private func withViewModel(_ body: (RecipeNavigationSplitViewModel) throws -> Void) throws {
        let database = try withDependencies {
            $0.context = .test
        } operation: {
            try appDatabase()
        }
        try withDependencies {
            $0.context = .test
            $0.defaultDatabase = database
        } operation: {
            try body(RecipeNavigationSplitViewModel())
        }
    }

    @Test func anOfferDoesNotOpenWebImport() throws {
        try withViewModel { viewModel in
            viewModel.receiveWebImport(page, askFirst: true)
            #expect(viewModel.webImportOffer == page)
            #expect(viewModel.webImportRequest == nil)
        }
    }

    @Test func theShortcutsActionOpensWebImportWithoutAsking() throws {
        try withViewModel { viewModel in
            viewModel.receiveWebImport(page, askFirst: false)
            #expect(viewModel.webImportOffer == nil)
            #expect(viewModel.webImportRequest == page)
        }
    }

    @Test func importOpensTheOfferedPage() throws {
        try withViewModel { viewModel in
            viewModel.receiveWebImport(page, askFirst: true)
            viewModel.acceptWebImportOffer(page)
            #expect(viewModel.webImportOffer == nil)
            #expect(viewModel.webImportRequest == page)
        }
    }

    @Test func importStillOpensWhenTheAlertClearedTheOfferFirst() throws {
        try withViewModel { viewModel in
            viewModel.receiveWebImport(page, askFirst: true)
            viewModel.declineWebImportOffer()  // the alert's binding, set false as it dismisses
            viewModel.acceptWebImportOffer(page)
            #expect(viewModel.webImportRequest == page)
        }
    }

    @Test func cancelDropsThePage() throws {
        try withViewModel { viewModel in
            viewModel.receiveWebImport(page, askFirst: true)
            viewModel.declineWebImportOffer()
            #expect(viewModel.webImportOffer == nil)
            #expect(viewModel.webImportRequest == nil)
        }
    }

    @Test func aNewerPageReplacesOneStillBeingAskedAbout() throws {
        try withViewModel { viewModel in
            viewModel.receiveWebImport(page, askFirst: true)
            viewModel.receiveWebImport(laterPage, askFirst: true)
            #expect(viewModel.webImportOffer == laterPage)
            #expect(viewModel.webImportRequest == nil)
        }
    }
}
