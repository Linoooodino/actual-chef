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
    @AppStorage("appearance") private var appearance = ChefAppearance.system.rawValue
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
        .preferredColorScheme(ChefAppearance(rawValue: appearance)?.colorScheme)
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
    /// How far the current tab screen is pulled sideways while you swipe.
    @State private var pager = TabPager()

    var body: some View {
        TabView(selection: $tab) {
            ForEach(Mode.tabs) { mode in
                Tab(mode.title, systemImage: mode.symbol, value: mode.rawValue) {
                    NavigationStack { ModeScreen(mode: mode) }
                        .offset(x: mode.rawValue == tab ? pager.offset : 0)
                        // The neighbouring tab's wall slides in next to it.
                        .background { NeighbourWall(mode: mode, offset: mode.rawValue == tab ? pager.offset : 0) }
                }
            }
        }
        .environment(pager)
        .tint((Mode(rawValue: tab) ?? .cook).color)
        .onAppear {
            // A hidden tab may still be saved from an earlier version.
            if !Mode.tabs.contains(where: { $0.rawValue == tab }) { tab = Mode.cook.rawValue }
        }
    }
}

/// Shared between the swipe and the tab screens: the sideways pull in points (negative = towards the next tab).
@Observable final class TabPager {
    var offset: CGFloat = 0
}

/// The painted wall of the tab you're swiping towards, sitting right beside the moving screen.
private struct NeighbourWall: View {
    let mode: Mode
    let offset: CGFloat
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            // Pulling left shows the next tab on the right; pulling right shows the previous on the left.
            let step = offset < 0 ? 1 : -1
            let forward = layoutDirection == .rightToLeft ? -step : step
            if offset != 0, let neighbour = TabPaging.neighbour(of: mode, step: forward) {
                PaintedWall(mode: neighbour)
                    .offset(x: offset < 0 ? width + offset : offset - width)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// The rules of the tab swipe, as plain functions so they can be tested.
enum TabPaging {
    /// The tab `step` places away (+1 next, -1 previous), or nil past the ends.
    static func neighbour(of mode: Mode, step: Int, tabs: [Mode] = Mode.tabs) -> Mode? {
        guard let index = tabs.firstIndex(of: mode), tabs.indices.contains(index + step) else { return nil }
        return tabs[index + step]
    }

    /// Where the screen sits for a finger pulled `translation` points: 1:1 while there's a tab
    /// to go to, only a little stretch at the first and last tab.
    static func offset(for translation: CGFloat, hasNeighbour: Bool) -> CGFloat {
        hasNeighbour ? translation : translation * 0.2
    }

    /// On release: +1 next, -1 previous, 0 spring back. Far enough (40 % of the screen) or a quick flick.
    static func decision(translation: CGFloat, velocity: CGFloat, width: CGFloat) -> Int {
        let projected = translation + velocity * 0.1
        let far = width * 0.4
        // Only in the direction you were pulling: flicking back cancels.
        if translation < 0 { return projected < -far || velocity < -800 ? 1 : 0 }
        if translation > 0 { return projected > far || velocity > 800 ? -1 : 0 }
        return 0
    }
}

/// Picks the real screen for each tab and adds the shared background and Chef pill.
struct ModeScreen: View {
    let mode: Mode
    @AppStorage("lastTab") private var tab = Mode.cook.rawValue
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TabPager.self) private var pager: TabPager?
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
            // Swipe sideways to the next or previous tab; the screen follows your finger.
            // Only on the tab's first screen, so inside a dish or a form swiping still means "back".
            .gesture(TabSwipe(onChange: follow, onEnd: finish))
            .sensoryFeedback(.selection, trigger: swipes)
    }

    /// +1 / -1 in screen direction turned into tab order (flipped for right-to-left languages).
    private func tabStep(forScreenStep step: Int) -> Int {
        layoutDirection == .rightToLeft ? -step : step
    }

    private func follow(_ translation: CGFloat) {
        guard let pager, !reduceMotion else { return }
        let screenStep = translation < 0 ? 1 : -1
        let hasNeighbour = TabPaging.neighbour(of: mode, step: tabStep(forScreenStep: screenStep)) != nil
        pager.offset = TabPaging.offset(for: translation, hasNeighbour: hasNeighbour)
    }

    private func finish(_ translation: CGFloat, _ velocity: CGFloat, _ width: CGFloat) {
        let screenStep = TabPaging.decision(translation: translation, velocity: velocity, width: width)
        guard screenStep != 0, let next = TabPaging.neighbour(of: mode, step: tabStep(forScreenStep: screenStep)) else {
            withAnimation(.spring(duration: 0.35, bounce: 0.2)) { pager?.offset = 0 }
            return
        }
        swipes += 1
        guard let pager, !reduceMotion else {
            tab = next.rawValue
            return
        }
        // Swap in the real next screen exactly where its wall already is, then let it glide into place.
        // The old tab's wall keeps sliding out beside it, so nothing jumps.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            tab = next.rawValue
            pager.offset += screenStep > 0 ? width : -width
        }
        // One frame later, once the new tab is on screen, so the glide isn't swallowed by the tab change.
        Task { @MainActor in
            withAnimation(.spring(duration: 0.32, bounce: 0)) { pager.offset = 0 }
        }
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

/// A sideways swipe across a tab screen. Reports the finger's sideways movement while it moves
/// (`onChange`) and when it lets go (`onEnd`: movement, speed, screen width).
///
/// Written with UIKit because it has to step aside for the things that already use sideways swipes:
/// rows with swipe actions ("Clear chat", delete) and rows of chips that scroll sideways.
/// Up-and-down scrolling never starts it.
struct TabSwipe: UIGestureRecognizerRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat, CGFloat, CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        guard let view = pan.view else { return }
        let moved = pan.translation(in: view).x
        switch pan.state {
        case .began, .changed:
            onChange(moved)
        case .ended:
            onEnd(moved, pan.velocity(in: view).x, view.bounds.width)
        case .cancelled, .failed:
            onEnd(0, 0, view.bounds.width)      // springs back
        default:
            break
        }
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
