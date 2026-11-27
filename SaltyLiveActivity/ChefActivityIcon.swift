//
//  ChefActivityIcon.swift
//  SaltyLiveActivity
//
//  The glyph that says "Salty, cooking" in the Dynamic Island and beside the recipe name.
//

import SwiftUI

struct ChefActivityIcon: View {
    var body: some View {
        Image(systemName: "fork.knife")
            .foregroundStyle(.orange)
            .accessibilityLabel("Cooking")
    }
}
