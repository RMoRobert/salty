//
//  View+ChefControlIcon.swift
//  Salty
//
//  Icon-only labels for Chef View's presentation controls, wherever they sit: the header bar on
//  iPhone and iPad, the window toolbar on the Mac.
//

import SwiftUI

extension View {
    /// Renders a Chef View control's label icon-only; in the header bar, inside a fixed square too.
    ///
    /// A bordered button sizes to its label, and these glyphs are nowhere near the same shape —
    /// `ellipsis` is a flat row of dots, the display-style symbol is a tall rectangle — so left to
    /// themselves the header's capsules came out visibly different heights next to each other. The
    /// square is what makes them one matching set, and it gives every icon the same hit target
    /// regardless of how small its glyph happens to be. A Mac toolbar sizes its own items, so there
    /// the label is left alone.
    func chefControlIcon(isSquare: Bool) -> some View {
        labelStyle(.iconOnly)
            .frame(width: isSquare ? 26 : nil, height: isSquare ? 26 : nil)
    }
}
