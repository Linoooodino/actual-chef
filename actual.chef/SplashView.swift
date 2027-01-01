//
//  SplashView.swift
//  MyApp
//
//  Loading screen: the chef hat from the app icon plus a short quote from a chef.
//

import SwiftUI
import UIKit
import AVFoundation

struct SplashView: View {
    /// Only the hat shows for this long, then the quote fades in.
    static let quoteDelay: Double = 1.0
    /// How long the quote takes to fade in.
    static let fadeIn: Double = 0.8
    /// The quote stays fully visible at least this long before the app continues.
    static let minimumReadTime: Double = 3.0

    /// Picked once per launch.
    @State private var quote = ChefQuote.shown.randomElement() ?? chefQuotes[0]
    /// Set by RootView once the app has been on screen for `quoteDelay` seconds.
    var showQuote = true
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    /// The icon picked in More settings; the gold icons get the gold hat.
    @AppStorage("appIcon") private var appIcon = ChefIcon.chrome.rawValue
    private var isGold: Bool { (ChefIcon(rawValue: appIcon) ?? .chrome).isGold }

    var body: some View {
        ZStack {
            // Starts as the plain launch-screen colour, then the icon gradient fades in.
            Color("LaunchBackground").ignoresSafeArea()
            LinearGradient(colors: [Color.splashTop, Color.splashBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .opacity(appeared ? 1 : 0)

            // Same size and exact screen centre as the launch-screen image (LaunchHat),
            // so the hat doesn't move when iOS hands over to the app.
            Image(isGold ? "LaunchHatGold" : "LaunchHat")      // chrome or gold hat, light and dark versions
                .resizable()
                .frame(width: 150, height: 174)
                .overlay {
                    // The moving chrome hat. Its hat is drawn at the same size and place as the still
                    // one underneath, so the switch from the launch screen is seamless.
                    if !reduceMotion, let video = ChromeVideo.url(dark: colorScheme == .dark, gold: isGold) {
                        LoopingVideo(url: video)
                            .frame(width: 263, height: 263)
                            .mask(RadialGradient(colors: [.black, .black, .clear], center: .center,
                                                 startRadius: 0, endRadius: 131))
                            .id(video)                      // restart when light/dark mode changes
                    }
                }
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

/// The short hat videos in the app: SplashChrome-light/-dark.mp4 and SplashGold-light/-dark.mp4.
enum ChromeVideo {
    static func name(dark: Bool, gold: Bool = false) -> String {
        (gold ? "SplashGold" : "SplashChrome") + (dark ? "-dark" : "-light")
    }

    static func url(dark: Bool, gold: Bool = false) -> URL? {
        Bundle.main.url(forResource: name(dark: dark, gold: gold), withExtension: "mp4")
    }
}

/// Plays a video silently on a loop, with no controls. The videos have no sound,
/// so the music you're listening to keeps playing.
struct LoopingVideo: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        view.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.isUserInteractionEnabled = false
        player.play()
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {}

    static func dismantleUIView(_ view: PlayerView, coordinator: ()) {
        view.playerLayer.player?.pause()
        view.looper = nil
    }

    final class PlayerView: UIView {
        var looper: AVPlayerLooper?
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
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
