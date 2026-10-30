//
//  SharedPage.swift
//  SaltyShareExtension
//
//  Created by Robert on 10/16/2026
//
//  The web page a host app handed to the share extension.
//

import Foundation
import UniformTypeIdentifiers

enum SharedPage {
    /// The first attachment that is a URL. Nil when none is (a file, say); the caller tells the user.
    /// Only URL attachments: the activation rule in Info.plist offers the extension for web URLs alone,
    /// so an address shared as plain text never reaches it.
    @MainActor
    static func url(in context: NSExtensionContext?) async -> URL? {
        let items = (context?.inputItems as? [NSExtensionItem]) ?? []
        let providers = items.flatMap { $0.attachments ?? [] }

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = await load(provider, as: .url) {
                return url
            }
        }
        return nil
    }

    /// Loads one attachment and reads it as a URL. The completion-handler form rather than the async
    /// one: the item it delivers isn't Sendable, so it is turned into a URL here, where it arrives.
    /// (Main actor like its caller: the provider isn't Sendable either, so it can't change actors.)
    @MainActor
    private static func load(_ provider: NSItemProvider, as type: UTType) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type.identifier) { item, _ in
                continuation.resume(returning: Self.url(from: item))
            }
        }
    }

    private static func url(from item: (any NSSecureCoding)?) -> URL? {
        switch item {
        case let url as URL:
            return url
        case let data as Data:
            // A URL attachment can arrive as its address's UTF-8 bytes.
            guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, !text.contains(where: \.isWhitespace) else {
                return nil
            }
            return URL(string: text)
        default:
            return nil
        }
    }
}
