//
//  ChefActivityProgressText.swift
//  SaltyLiveActivity
//
//  "Step 3 of 9" where there's room for it; just "3/9" in the compact Dynamic Island, which fits a
//  few characters at most. A check mark once every step is done.
//

import SwiftUI

struct ChefActivityProgressText: View {
    let state: ChefActivityAttributes.ContentState
    var isCompact = false

    var body: some View {
        Group {
            if state.isFinished {
                Image(systemName: "checkmark.circle.fill")
                    .accessibilityLabel("All steps done")
            } else if isCompact, let number = state.currentStepNumber {
                Text("\(number)/\(state.totalStepCount)")
                    .monospacedDigit()
                    .accessibilityLabel(state.progressLabel ?? "")
            } else if let label = state.progressLabel {
                Text(label)
                    .monospacedDigit()
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}
