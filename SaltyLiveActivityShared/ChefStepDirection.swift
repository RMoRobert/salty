//
//  ChefStepDirection.swift
//  Salty
//
//  Which way a Live Activity button moves Chef View. Shared by the app and SaltyLiveActivity so the
//  button intents (ChefStepIntents) can name it in both.
//

enum ChefStepDirection: Sendable {
    case next
    case previous
}
