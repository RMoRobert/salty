//
//  ImportInboxTests.swift
//  SaltyTests
//
//  The share inbox's queueing rule. Tested on the pure `queue(_:adding:)` rather than through the App Group
//  defaults: the test host is the app, which takes pages out of the real inbox as they arrive.
//

#if os(iOS)
import Testing
import Foundation
@testable import Salty

struct ImportInboxTests {
    private let pie = URL(string: "https://example.com/pie")!
    private let soup = URL(string: "https://example.com/soup")!

    @Test func aNewPageGoesToTheBack() {
        #expect(ImportInbox.queue([pie.absoluteString], adding: soup) == [pie.absoluteString, soup.absoluteString])
    }

    @Test func aPageAlreadyWaitingIsNotQueuedAgain() {
        let pages = [pie.absoluteString, soup.absoluteString]
        #expect(ImportInbox.queue(pages, adding: pie) == pages)
    }

    @Test func onlyTheExactAddressCountsAsTheSamePage() {
        let withQuery = URL(string: "https://example.com/pie?ref=share")!
        #expect(ImportInbox.queue([pie.absoluteString], adding: withQuery).count == 2)
    }
}
#endif
