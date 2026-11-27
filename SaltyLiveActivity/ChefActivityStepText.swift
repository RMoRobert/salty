//
//  ChefActivityStepText.swift
//  SaltyLiveActivity
//
//  The body of the activity: the current step (led by its section heading), the done state, or -- once the
//  content has gone stale because the app hasn't updated it in hours -- a nudge to open Salty.
//

import SwiftUI

struct ChefActivityStepText: View {
    let state: ChefActivityAttributes.ContentState
    let isStale: Bool
    let lineLimit: Int

    var body: some View {
        VStack(alignment: .leading) {
            if isStale {
                Text("Open Salty to continue cooking.")
                    .foregroundStyle(.secondary)
            } else if state.isFinished {
                Text("All steps done. Open Salty to finish up.")
            } else if let step = state.stepText {
                // The section heading leads the step, greyed, rather than taking a line of its own:
                // iOS caps the activity's height, and that line is better spent on the step. Shrinks
                // a little before it truncates; the app sends more than fits (see ChefActivityText),
                // so the cut lands wherever this screen runs out of lines.
                Group {
                    if let heading = state.sectionHeading {
                        Text("\(Text(heading).foregroundStyle(.secondary)) · \(step)")
                    } else {
                        Text(step)
                    }
                }
                .lineLimit(lineLimit)
                .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
