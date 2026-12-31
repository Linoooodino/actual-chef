# Chef.

A voice-supported iPhone cooking app that trains tacit cooking knowledge: what food should look, sound and smell like.

**Plan a dish → cook with voice help → photograph it → note what your senses told you → friends rate it → see your note next time.**

> **Status:** early prototype in development. The features below are the goal for 31 January 2027, not all of them are built yet. See [`docs/progress.md`](docs/progress.md).

## Planned features

| Tab | What it does |
|---|---|
| **Cook** | Say what you want to make, get editable steps with timers, answer sense checks |
| **Shop** | Pantry, photo scan of your fridge, shopping list |
| **Journal** | Project plans with a playlist idea, photos, stars, notes, history |
| **Messages** | Share a dish and record your friends' ratings |

## Built with

- SwiftUI and SwiftData, iOS 27, iPhone only
- Apple's on-device model (FoundationModels), Speech, PhotosUI, AVFoundation
- No server, no accounts, no API keys, no third-party packages

## Requirements

- Mac with Apple silicon and Xcode 27
- iPhone 15 Pro or newer with iOS 27 and Apple Intelligence switched on

## Run it

1. Clone the repository.
2. Open `Chef.xcodeproj` in Xcode.
3. Under **Signing & Capabilities**, choose your team (a free Apple ID works).
4. Plug in the iPhone, turn on Developer Mode and press **Run**.

With a free Apple ID the installed app expires after 7 days. Run it again from Xcode.

## Folders

```
Chef/        Swift code
docs/        spec, AI notes, session prompts, progress, recipes
design/      screenshots, sketches, clickable prototype
CLAUDE.md    working rules for Claude Code
```

`design/chef-prototype.html` opens in any browser. It shows the intended design and is not app code.

## Privacy

The AI runs on the iPhone. Your data stays there unless you share it or open a music link.
