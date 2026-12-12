//
//  ChefActivityText.swift
//  Salty
//
//  Shortens text for the Chef View Live Activity. ActivityKit caps the content at about 4KB. The step
//  limit is a budget, not a layout: it's more than any screen shows, so each presentation (a wide iPad
//  Lock Screen, a narrow Dynamic Island) cuts where it runs out of lines. The full step is one tap away
//  in Chef View.
//

import Foundation

enum ChefActivityText {
    /// Step text on the Lock Screen and the expanded Dynamic Island. Four lines on an iPad Lock Screen
    /// hold roughly 300 characters; the view's line limit does the visible cut.
    static let stepLimit = 400
    /// Step text in the Now Cooking widget's large and full-page sizes, which show far more than the
    /// Lock Screen and aren't bound by ActivityKit's budget (the widget reads a file in the App Group).
    static let widgetStepLimit = 1_000
    /// Section headings and the recipe name.
    static let headingLimit = 80

    /// `text` cut to at most `limit` characters, on a word boundary, with an ellipsis when anything was
    /// cut. A single word longer than the limit is cut mid-word rather than dropped. The ellipsis
    /// counts toward the limit.
    static func clipped(_ text: String, to limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        guard limit > 1 else { return String(trimmed.prefix(max(limit, 0))) }

        // Leave room for the ellipsis.
        let room = trimmed.prefix(limit - 1)
        // Back up to the last whitespace inside the kept part -- unless the cut already falls just
        // after a whole word.
        var cut = room
        let endsOnWord = trimmed[room.endIndex].isWhitespace
        if !endsOnWord, let lastSpace = room.lastIndex(where: \.isWhitespace) {
            cut = room[..<lastSpace]
        }
        // A trailing comma or the like reads oddly before an ellipsis.
        let kept = cut
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ",;:-–—"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (kept.isEmpty ? String(room) : kept) + "…"
    }
}
