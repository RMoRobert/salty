//
//  RecipeImageView.swift
//  Salty
//
//  Created by Robert on 5/31/23.
//

import SwiftUI
import SaltyCore

/// The square photo tile in the recipe detail header.
struct RecipeImageView: View {
    let recipe: Recipe
    var imageFrameSize: CGFloat = 125
    /// Changed to make `AsyncImage` start over; see `onDisappear` below.
    @State private var reloadID = 0

    var body: some View {
        if let imageURL = recipe.fullImageURL {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case .empty:
                    ProgressView()
                        .frame(width: imageFrameSize, height: imageFrameSize)
                case .success(let image):
                    // Fill the square and crop to avoid smashing/stretching (tap will show full image)
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: imageFrameSize, height: imageFrameSize, alignment: .center)
                        .clipShape(.rect(cornerRadius: 5, style: .continuous))
                case .failure:
                    MissingPhotoTile(size: imageFrameSize)
                @unknown default:
                    MissingPhotoTile(size: imageFrameSize)
                }
            }
            // Tag so replacing image will also reload it here:
            .id(recipe.lastModifiedImageDate)
            .id(reloadID)
            // Addresses bug where tapping out of and back into recipe too quickly calls `onDisappear`
            // on *new* view (probably waiting for animation to end), leaving spinner showing indefinitely.
            // New ID will make it load again (`.task` gets cancelled similarly and doesn't help problem either):
            .onDisappear { reloadID += 1 }
        } else {
            MissingPhotoTile(size: imageFrameSize)
        }
    }
}

private struct MissingPhotoTile: View {
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(.quaternary)
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.regularMaterial, style: StrokeStyle(lineWidth: 4))
            )
    }
}

#Preview {
    let r = SampleData.sampleRecipes[0]
    RecipeImageView(recipe: r)
}
