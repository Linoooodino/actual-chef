//
//  Units.swift
//  Chef
//
//  Metric or imperial. Amounts are saved as typed (usually metric, like "500 g") and only
//  shown converted, so switching back and forth never changes your saved data.
//

import Foundation

enum UnitSystem: String, CaseIterable, Identifiable {
    case metric, imperial
    var id: String { rawValue }

    /// What the iPhone's region uses, e.g. imperial in the US.
    static var localDefault: UnitSystem { Locale.current.measurementSystem == .us ? .imperial : .metric }

    /// The Chef's choice in Settings, or the region's default.
    static var current: UnitSystem {
        UnitSystem(rawValue: UserDefaults.standard.string(forKey: "units") ?? "") ?? localDefault
    }

    var title: String {
        switch self {
        case .metric: "Metric"
        case .imperial: "Imperial"
        }
    }

    var examples: String {
        switch self {
        case .metric: "g, kg, ml, l, °C"
        case .imperial: "oz, lb, cups, fl oz, °F"
        }
    }

    /// Told to the on-device AI so steps and answers use the right units.
    var promptHint: String {
        switch self {
        case .metric: "Use metric units: grams, kilograms, millilitres, litres and °C."
        case .imperial: "Use US units: ounces, pounds, cups, tablespoons, teaspoons, fluid ounces and °F."
        }
    }
}

/// Shows a saved amount in the chosen units.
enum AmountText {
    /// "500 g" → "18 oz", "1 kg" → "2.2 lb", "200 ml" → "6.8 fl oz", "1 l" → "1.1 qt", "2×" stays "2×".
    /// In metric the text is shown exactly as saved.
    static func display(_ amount: String, in system: UnitSystem) -> String {
        guard system == .imperial, !amount.isEmpty else { return amount }
        let pattern = /(\d+(?:[.,]\d+)?)\s*(kg|g|ml|l)\b/
        return amount.replacing(pattern) { match in
            let number = Double(match.output.1.replacingOccurrences(of: ",", with: ".")) ?? 0
            return imperial(number, unit: String(match.output.2))
        }
    }

    private static func imperial(_ value: Double, unit: String) -> String {
        switch unit {
        case "g": return value >= 454 ? "\(format(value / 453.592)) lb" : "\(format(value / 28.3495)) oz"
        case "kg": return "\(format(value * 2.20462)) lb"
        case "ml": return value >= 946 ? "\(format(value / 946.353)) qt" : "\(format(value / 29.5735)) fl oz"
        case "l": return "\(format(value * 1.05669)) qt"
        default: return "\(format(value)) \(unit)"
        }
    }

    /// Whole numbers from 10 up, one decimal below ("3.5", "18"), never "2.0".
    private static func format(_ value: Double) -> String {
        if value >= 10 { return String(Int(value.rounded())) }
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }
}
