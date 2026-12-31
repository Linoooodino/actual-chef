//
//  CookTimerMetadata.swift
//  Shared by the app and the widget extension.
//
//  Describes a cooking-step timer that runs on the iPhone's own timer (AlarmKit),
//  so the Lock Screen and Dynamic Island can show which step it belongs to.
//

import AlarmKit

nonisolated struct CookTimerMetadata: AlarmMetadata {
    /// 1-based step number, e.g. 2.
    var step: Int
    /// What to do in that step, e.g. "Cook the spaghetti".
    var task: String
    /// The dish, e.g. "Tomato & Basil Pasta".
    var dish: String

    /// "Step 2: Cook the spaghetti"
    var label: String { "Step \(step): \(task)" }
}
