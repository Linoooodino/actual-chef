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
    /// Read once when the screen is made: the gold icons get the gold hat, video and background.
    @State private var isGold = AppIconChoice.current.isGold

    var body: some View {
        ZStack {
            // Starts as the plain launch-screen colour, then the icon gradient fades in.
            Color("LaunchBackground").ignoresSafeArea()
            // The videos are drawn on exactly these colours, so no edge shows around them.
            LinearGradient(colors: isGold ? [Color.splashGoldTop, Color.splashGoldBottom]
                                          : [Color.splashTop, Color.splashBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .opacity(appeared ? 1 : 0)

            // The launch screen is only the plain colour (iOS can't switch its picture per icon, so it
            // would flash the chrome hat). The hat fades in here together with the gradient, in the
            // exact screen centre.
            Image(isGold ? "LaunchHatGold" : "LaunchHat")      // chrome or gold hat, light and dark versions
                .resizable()
                .frame(width: 150, height: 174)
                .overlay {
                    // The moving chrome hat. Its hat is drawn at the same size and place as the still
                    // one underneath, so the switch from the launch screen is seamless.
                    if !reduceMotion, let video = HatVideo.url(gold: isGold, dark: colorScheme == .dark) {
                        LoopingVideo(url: video)
                            .frame(width: 263, height: 263)
                            .mask(videoMask)
                            .id(video)                      // restart when light/dark mode changes
                    }
                }
                .opacity(appeared ? 1 : 0)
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
            // Gradient and hat fade in together.
            withAnimation(.easeOut(duration: 0.35)) { appeared = true }
        }
        .accessibilityElement(children: .combine)
    }

    /// Round fade around the video. Gold stays solid up to 80 % of the radius, so the still hat
    /// underneath can't shine through the moving one. Chrome keeps its softer mask.
    private var videoMask: RadialGradient {
        let stops: [Gradient.Stop] = isGold
            ? [.init(color: .black, location: 0), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)]
            : [.init(color: .black, location: 0), .init(color: .black, location: 0.5), .init(color: .clear, location: 1)]
        return RadialGradient(stops: stops, center: .center, startRadius: 0, endRadius: 131)
    }

    private var quoteView: some View {
        VStack(spacing: 10) {
            Text("“\(quote.text)”")
                .font(.system(.title3, design: .serif).italic())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(isGold ? Color.splashGoldQuote : Color.primary)
            Text(quote.chef.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(isGold ? AnyShapeStyle(Color.splashGoldAuthor) : AnyShapeStyle(.secondary))
        }
        .opacity(showQuote ? 1 : 0)
        .offset(y: showQuote || reduceMotion ? 0 : 12)
        .animation(.easeOut(duration: reduceMotion ? 0.2 : Self.fadeIn), value: showQuote)
    }
}

/// The short hat videos in the app: SplashChrome-light/-dark.mp4 and SplashGold-light/-dark.mp4.
enum HatVideo {
    static func name(gold: Bool, dark: Bool) -> String {
        (gold ? "SplashGold" : "SplashChrome") + (dark ? "-dark" : "-light")
    }

    static func url(gold: Bool, dark: Bool) -> URL? {
        Bundle.main.url(forResource: name(gold: gold, dark: dark), withExtension: "mp4")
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
    /// Behind the gold hat: #FFFCF6 → #EAE1D1 in light mode, #28211B → #060403 in dark mode.
    static let splashGoldTop = Color.adaptive(light: 0xFFFCF6, dark: 0x28211B)
    static let splashGoldBottom = Color.adaptive(light: 0xEAE1D1, dark: 0x060403)
    /// Quote and chef's name next to the gold hat: warm beige and bronze tones.
    static let splashGoldQuote = Color.adaptive(light: SplashGold.quoteLight, dark: SplashGold.quoteDark)
    static let splashGoldAuthor = Color.adaptive(light: SplashGold.authorLight, dark: SplashGold.authorDark)
    static let splashTop = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.137, green: 0.137, blue: 0.153, alpha: 1)   // #232327
        : .white })
    static let splashBottom = Color(UIColor { $0.userInterfaceStyle == .dark
        ? .black
        : UIColor(red: 0.902, green: 0.902, blue: 0.918, alpha: 1) }) // #E6E6EA
}

#Preview("Light") { SplashView() }
#Preview("Dark") { SplashView().preferredColorScheme(.dark) }

/// Text colours for the gold starting screen, as hex so the tests can check they're readable.
enum SplashGold {
    static let quoteLight: UInt32 = 0x5E4526    // deep bronze on cream
    static let authorLight: UInt32 = 0x7A5C33   // lighter bronze
    static let quoteDark: UInt32 = 0xEAD5AC     // soft gold beige on dark brown
    static let authorDark: UInt32 = 0xC4A677    // muted gold
}
