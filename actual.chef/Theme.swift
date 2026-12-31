//
//  Theme.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//
import SwiftUI
import UIKit

enum Mode: String, CaseIterable, Identifiable {
    case cook, shop, journal, friends
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .cook: "frying.pan"
        case .shop: "cart"
        case .journal: "book"
        case .friends: "person.2"
        }
    }

    // System colours adapt to dark mode.
    var color: Color {
        switch self {
        case .cook: .purple
        case .shop: .green
        case .journal: .blue
        case .friends: .red
        }
    }

    /// Tabs shown in the app, in order.
    static let tabs: [Mode] = Mode.allCases
}

/// Soft moving blobs behind each screen.
struct LiquidBackground: View {
    let color: Color
    @State private var moved = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(.systemBackground)
            Circle().fill(color.opacity(0.3)).frame(width: 320, height: 320).blur(radius: 60)
                .offset(x: moved ? -60 : -130, y: moved ? -200 : -300)
            Circle().fill(color.opacity(0.22)).frame(width: 320, height: 320).blur(radius: 60)
                .offset(x: moved ? 80 : 150, y: moved ? 180 : 80)
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) { moved = true }
        }
    }
}

