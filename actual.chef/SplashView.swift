//
//  SplashView.swift
//  MyApp
//
//  Loading screen: the chef hat from the app icon plus a short quote from a chef.
//

import SwiftUI
import UIKit

struct SplashView: View {
    /// Only the hat shows for this long, then the quote fades in.
    static let quoteDelay: Double = 1.0
    /// How long the quote takes to fade in.
    static let fadeIn: Double = 0.8
    /// The quote stays fully visible at least this long before the app continues.
    static let minimumReadTime: Double = 2.5

    /// Picked once per launch.
    @State private var quote = ChefQuote.shown.randomElement() ?? chefQuotes[0]
    /// Set by RootView once the app has been on screen for `quoteDelay` seconds.
    var showQuote = true
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // Starts as the plain launch-screen colour, then the icon gradient fades in.
            Color("LaunchBackground").ignoresSafeArea()
            LinearGradient(colors: [Color.splashTop, Color.splashBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .opacity(appeared ? 1 : 0)

            // Same size and exact screen centre as the launch-screen image (LaunchHat),
            // so the hat doesn't move when iOS hands over to the app.
            Image("ChefHat")
                .resizable()
                .frame(width: 150, height: 174)
                .foregroundStyle(.primary)          // black in light mode, white in dark mode
                .shadow(color: .primary.opacity(appeared ? 0.15 : 0), radius: 12, y: 6)
                .accessibilityLabel("Chef")
                .overlay(alignment: .bottom) {
                    quoteView
                        .frame(width: 320)
                        // Put the quote's top 36 pt below the hat's bottom.
                        .alignmentGuide(.bottom) { $0[.top] - 36 }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.easeOut(duration: reduceMotion ? 0.2 : Self.fadeIn)) { appeared = true }
        }
        .accessibilityElement(children: .combine)
    }

    private var quoteView: some View {
        VStack(spacing: 10) {
            Text("“\(quote.text)”")
                .font(.system(.title3, design: .serif).italic())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(quote.chef.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(.secondary)
        }
        .opacity(showQuote ? 1 : 0)
        .offset(y: showQuote || reduceMotion ? 0 : 12)
        .animation(.easeOut(duration: reduceMotion ? 0.2 : Self.fadeIn), value: showQuote)
    }
}

extension Color {
    static let splashTop = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.137, green: 0.137, blue: 0.153, alpha: 1)   // #232327
        : .white })
    static let splashBottom = Color(UIColor { $0.userInterfaceStyle == .dark
        ? .black
        : UIColor(red: 0.902, green: 0.902, blue: 0.918, alpha: 1) }) // #E6E6EA
}

#Preview("Light") { SplashView() }
#Preview("Dark") { SplashView().preferredColorScheme(.dark) }
