//
//  ChefActivityCompactTrailing.swift
//  SaltyLiveActivity
//
//  The compact presentation's trailing side: "3/9". Empty where width is limited, so the system hides
//  it and shows the leading side's ring alone, as the HIG asks (see ChefActivityCompactLeading).
//

import SwiftUI

struct ChefActivityCompactTrailing: View {
    let state: ChefActivityAttributes.ContentState

    @Environment(\.self) private var environment

    var body: some View {
        if !environment.isLimitedInWidth {
            ChefActivityProgressText(state: state, isCompact: true)
        }
    }
}
