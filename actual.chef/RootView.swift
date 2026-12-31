//
//  RootView.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//


import SwiftUI

struct RootView: View {
    @AppStorage("onboarded") private var onboarded = false
    @State private var showSplash = true
    @State private var showQuote = false
    @State private var splashTimer: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if onboarded { MainView() } else { OnboardingView() }
            if showSplash {
                SplashView(showQuote: showQuote)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onOpenURL { url in
            // chef://shop (from the widget) opens that tab.
            if url.scheme == "chef", let host = url.host(), Mode(rawValue: host) != nil {
                UserDefaults.standard.set(host, forKey: "lastTab")   // shown once the quote is done
            }
        }
        .onChange(of: scenePhase, initial: true) {
            // Count only from when the app is really on screen, so a slow launch
            // (e.g. with Xcode attached) can't use up the time behind iOS's launch screen.
            guard scenePhase == .active, showSplash, splashTimer == nil else { return }
            splashTimer = Task {
                // 1 s hat only → quote fades in (0.8 s) → quote fully readable for at least 3 s.
                // No tap-to-skip, so it always gets those 3 seconds.
                try? await Task.sleep(for: .seconds(SplashView.quoteDelay))
                showQuote = true
                try? await Task.sleep(for: .seconds(SplashView.fadeIn + SplashView.minimumReadTime))
                hideSplash()
            }
        }
    }

    private func hideSplash() {
        withAnimation(.easeOut(duration: 0.4)) { showSplash = false }
    }
}

struct MainView: View {
    @AppStorage("lastTab") private var tab = Mode.cook.rawValue

    var body: some View {
        TabView(selection: $tab) {
            ForEach(Mode.tabs) { mode in
                Tab(mode.title, systemImage: mode.symbol, value: mode.rawValue) {
                    NavigationStack { ModeScreen(mode: mode) }
                }
            }
        }
        .tint((Mode(rawValue: tab) ?? .cook).color)
        .onAppear {
            // A hidden tab may still be saved from an earlier version.
            if !Mode.tabs.contains(where: { $0.rawValue == tab }) { tab = Mode.cook.rawValue }
        }
    }
}

/// Picks the real screen for each tab and adds the shared background and Chef pill.
struct ModeScreen: View {
    let mode: Mode

    var body: some View {
        content
            .scrollContentBackground(.hidden)
            .foregroundStyle(.primary, Color.inkSecondary)     // grey secondary text is too faint on paint
            .background { PaintedWall(mode: mode) }
            .chefToolbar()
    }

    @ViewBuilder private var content: some View {
        switch mode {
        case .cook: CookView()
        case .shop: ShopView()
        case .journal: JournalView()
        case .friends: FriendsView()
        }
    }
}

extension View {
    /// Chef pill in the top left that opens Settings.
    func chefToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink { SettingsView() } label: { ChefPill() }
            }
        }
    }
}

/// Avatar, name and cooking level, top left.
struct ChefPill: View {
    @AppStorage("chefName") private var name = ""
    @AppStorage("level") private var level = "Home cook"
    @AppStorage("lastTab") private var tab = Mode.cook.rawValue
    /// Avatar grows with the user's text size.
    @ScaledMetric(relativeTo: .footnote) private var avatarSize = 28

    private var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Chef" : "Chef \(trimmed)"
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(String(name.trimmingCharacters(in: .whitespaces).first ?? "C").uppercased())
                .font(.footnote.bold())
                .foregroundStyle((Mode(rawValue: tab) ?? .cook).onAccent)
                .frame(width: avatarSize, height: avatarSize)
                .background((Mode(rawValue: tab) ?? .cook).color, in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text(displayName).font(.footnote.weight(.semibold))
                Text(level).font(.caption2).foregroundStyle(Color.inkSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(displayName), \(level)")
        .accessibilityHint("Opens Settings")
    }
}