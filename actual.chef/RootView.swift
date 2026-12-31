//
//  RootView.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//


import SwiftUI
import SwiftData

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
    @AppStorage("lastTab") private var tab = Mode.cook.rawValue
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var swipes = 0

    var body: some View {
        content
            // Always the whole screen, so the wall never shrinks to narrow content (it did on Cook).
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollContentBackground(.hidden)
            .foregroundStyle(.primary, Color.inkSecondary)     // grey secondary text is too faint on paint
            .background { PaintedWall(mode: mode) }
            .chefToolbar()
            .tint(mode.color)       // buttons in this tab's own accent, not the previous tab's
            // Swipe sideways to the next or previous tab. Only on the tab's first screen,
            // so inside a dish or a form swiping still means "back".
            .gesture(TabSwipe { step in
                let tabs = Mode.tabs
                guard let index = tabs.firstIndex(of: mode) else { return }
                let next = index + (layoutDirection == .rightToLeft ? -step : step)
                guard tabs.indices.contains(next) else { return }
                tab = tabs[next].rawValue
                swipes += 1
            })
            .sensoryFeedback(.selection, trigger: swipes)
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

/// A sideways swipe across a tab screen. Calls `onSwipe(+1)` for a swipe to the left (next tab)
/// and `onSwipe(-1)` for a swipe to the right (previous tab).
///
/// Written with UIKit because it has to step aside for the things that already use sideways swipes:
/// rows with swipe actions ("Clear chat", delete) and rows of chips that scroll sideways.
/// Up-and-down scrolling never starts it.
struct TabSwipe: UIGestureRecognizerRepresentable {
    let onSwipe: (Int) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        guard pan.state == .ended, let view = pan.view else { return }
        let moved = pan.translation(in: view).x
        let speed = pan.velocity(in: view).x
        // Far enough, or a quick flick.
        if moved < -60 || speed < -600 { onSwipe(1) }
        else if moved > 60 || speed > 600 { onSwipe(-1) }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Only clearly sideways movements; anything mostly up or down is scrolling.
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, let view = pan.view else { return false }
            let velocity = pan.velocity(in: view)
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }

        /// Lists that scroll up and down keep working while we watch the sideways movement.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            guard let scrollView = other.view as? UIScrollView else { return false }
            return !Self.scrollsSideways(scrollView)
        }

        /// Sideways chip rows and row swipe actions win: we only act if they don't.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            guard other is UIPanGestureRecognizer, other !== recognizer else { return false }
            if let scrollView = other.view as? UIScrollView, other === scrollView.panGestureRecognizer {
                return Self.scrollsSideways(scrollView)
            }
            return !(other is UIScreenEdgePanGestureRecognizer)
        }

        private static func scrollsSideways(_ scrollView: UIScrollView) -> Bool {
            scrollView.contentSize.width > scrollView.bounds.width + 1
        }
    }
}


/// The real tabs (with their painted walls), to check the background in light and dark mode.
#Preview("Tabs") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self,
                                        ProjectPlan.self, FriendRating.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return MainView().modelContainer(container)
}

#Preview("Cook, nothing at home") {
    NavigationStack { ModeScreen(mode: .cook) }
        .modelContainer(for: [Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self], inMemory: true)
}
