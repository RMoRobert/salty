//
//  ChefActivityIcon.swift
//  SaltyLiveActivity
//
//  The glyph that says "Salty, cooking" in the Dynamic Island and beside the recipe name: a solid
//  salt-shaker silhouette traced from the app icon (Salty/SaltyGlassIcon.icon), cap and body split by a
//  gap the way an SF Symbol would be. A template image, so it will take tint like a symbol. Drawn
//  in the icon background's blue (SaltyBlue).
//

import SwiftUI

struct ChefActivityIcon: View {
    /// The shaker is tall and narrow, so it's sized by height; this tracks the recipe name's text size.
    @ScaledMetric private var height: CGFloat

    /// - Parameter height: the height at the default text size (22 beside a headline; smaller inside
    ///   the minimal presentation's progress ring).
    init(height: CGFloat = 22) {
        _height = ScaledMetric(wrappedValue: height, relativeTo: .headline)
    }

    var body: some View {
        Image(.saltShaker)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .foregroundStyle(.saltyBlue)
            .accessibilityLabel("Cooking")
    }
}
