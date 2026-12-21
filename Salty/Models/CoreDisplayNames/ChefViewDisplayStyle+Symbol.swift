//
//  ChefViewDisplayStyle+Symbol.swift
//  Salty
//

import SaltyCore

extension ChefViewDisplayStyle {
    /// The SF Symbol for this style, in the display-style button and the More menu's picker.
    var systemImage: String {
        switch self {
        case .continuous: "list.number"
        case .focus: "rectangle.on.rectangle"
        }
    }
}
