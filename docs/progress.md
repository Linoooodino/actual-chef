# Progress (newest first)

## 2 January 2027: Teach Chef what a scan missed, and a suggestions box
- After a scan, "Check what Chef found" has **Show Chef what it missed**. On photos you draw a box around the food and name it. On receipts you tap the line and say which food it is.
- Chef remembers it on the iPhone. For photos it keeps only the cut-out inside your box (max 320 px) and Vision's feature print. For receipts it keeps only a SHA-256 code of the line, never the photo or the text.
- Next scans: taught foods are spotted again and marked "You taught me this". Photos are compared piece by piece (about 90 pieces, off the main thread, only the 40 newest lessons per place). The AI is also told which foods the household usually keeps. Taught receipt lines are recognised by their code.
- Settings → Help Chef get better → **What Chef has learned**: cut-outs and receipt lines. Swipe to forget one, or forget everything.
- Settings → **Suggestions**: write one (Missing drawing, Wrong date, Scan, Other), see foods without a drawing, share all as text. Quick ways in: long-press food at home ("Suggest a drawing", "Suggest: wrong date"), or swipe right on a scan row ("Chef got this wrong").
- Vision's feature prints don't run in the simulator, so the matching test only runs on a real iPhone. The match threshold (0.55) still needs checking with real photos.

## 1 January 2027: Tap outside closes Today, clean Today card, move food at home
- Cook: tapping anywhere outside the Today card now closes it. A short tap and a swipe are handled by one gesture, so they can't block each other.
- The Today card is clean: plain wall colour with no kintsugi seams or brush texture.
- The music note's beige is set on the symbol itself, so it really shows.
- At home: long-press a food, then "Move to" Fridge, Pantry or Freezer. A guessed date is worked out again for the new place (minced meat in the freezer → ~90 days). A date you entered yourself stays.

## 1 January 2027: Real best-by dates, smoother Today card, beige music note
- At home guesses dates from the new list of 750 foods (`ShelfLife.swift`, numbers unchanged). Milk 7 days, minced meat 1, apples 5 weeks, pasta 2 years, salt no date. Foods not on the list still use the cautious rules by food type. Guessed dates keep their "~", and food that already has a date isn't touched.
- Tests: 750 foods with no double names, every shop food (except Household) is found, and the fridge, shelf and freezer examples.
- Today card: the whole Cook screen darkens and eases back a little. Tap anywhere outside the card to close it. The motion is smoother.
- The music note in Cook is now the same beige as the mic and the chef badge.

## 1 January 2027: Today drawer cleaned up
- The Today card is now solid (nothing shows through while you drag) and only as tall as what's on today.
- The pill no longer fades into the header, so no overlapping text. The date stays on one line.
- You can drag anywhere on the card to close it. Tap the dimmed Cook, or the "Today" header, to close too. A short flick up on the pill opens it.

## 1 January 2027: Today drawer swipes up from the bottom of Cook
- The "Today: …" handle now sits at the bottom of Cook. Swipe it up and the Today panel rises with your finger, gives a little at the ends like rubber, and springs open or shut depending on how far and fast you swiped. You feel a tap when it settles.
- Cook dims behind it. Swipe the header down, tap the dimmed part, or tap the header to close. The pull-down version is gone.

## 1 January 2027: Today is its own screen in Cook
- Cook now shows only a small "Today: …" heading. Pull down past a point (you feel a tap) and let go: a separate Today screen drops in with the dishes, meals and calendar events.
- Push up at the bottom of the Today screen, or tap "Back to cooking", to return.

## 1 January 2027: Cook pull-down always works
- The area above the Cook screen is now always there, so pulling down always shows something. On empty days it says "Nothing planned for today".
- Dishes from the Journal for today now show up there too: plans and logged meals, each with "Cook this".

## 2027-01-01 (later) – Long press "How much?", typed foods, today's dishes above Cook
- Shopping list: touch and hold a food on the list opens "How much?" for it (shows the current amount, Save / No amount / Remove from list). Replaces the old context menu and amount alert. `ShopTile.onLongPress` (the tap doesn't fire after a long press).
- Search: misspelled or longer names find their food through `FoodArt.match` ("cherry tomatos" suggests Tomatoes first). The typed-name tile shows the drawing with a small plus. Tapping a tile or pressing Done without an amount opens "How much?"; the search clears after picking.
- Cook: today's dishes sit above the main screen. Pull down (or tap the "Today: …" hint) to see them. Source is the Journal's plans (`ProjectPlan` for today), plus today's iPhone Calendar events when they're turned on in the Journal. "Cook this" on an event lets the Sous chef write the steps.
- 176 tests pass.

## 2027-01-01 (late) – Ink brush food drawings
- Added the Chef's 203 drawings (`Assets.xcassets/Food`, colour + "Ink" template lines) and `FoodIcon.swift`. The lines take the surrounding text colour, so they follow every theme, light and dark.
- Drawings replace emojis on shopping-list tiles (72/52), "How much?" (96), At home tiles (52, saved emoji as fallback), "You'll probably need" chips (26) and aisle names (28, `AisleLabel`: section headers, Browse, Store layout, aisle screen title). Widget, "You're missing…", sample photos and 🧺 unchanged.
- 127 more foods in `GroceryCatalog` (198 total). `emoji(for:)` now uses exact name → `FoodArt.match` → 🛒, so "Unicorn dust" no longer finds Corn.
- `FoodArt.match` remembers names it already looked up (smooth scrolling).
- Recipe ingredient spotting matches whole words only ("hamburger" no longer finds Ham).
- Offers: "Spaghetti" is now its own food instead of counting as Pasta (test updated).
- 173 tests pass.

## 2027-01-01 (night) – Sous chef, German listening, units, Cook fixes
- **Sous chef** (SousChef.swift): one on-device conversation per plan. Tapping the mic again pauses; the Sous chef then answers a question (not added to the notes) or reacts to the plan with tips. When the plan is thought through it writes the steps and makes a mix that fits the dish.
- **Dish music**: `DishMusic` rules (Pad Kra Pao → Asian jazz, ragù → Italian classics, stew → Classical, curry → Bollywood…), AI picks from the catalog for other dishes. New genre "Asian jazz". The Sous chef says where the playlist is.
- **Pausing keeps your words**: paused speech and leaving the tab move the words into the notes; tap the mic to keep talking.
- **German**: the Sous chef listens in Automatic / English / Deutsch (globe chip next to "Type instead", and Settings › Sous chef). Replies and steps come in that language, and the voice follows the text's language (NaturalLanguage detection).
- After listening, speech switches back to the loudspeaker (`ChefAudio.micIsOn`).
- **Music button** top right in Cook opens the playlist sheet (MixMaker now lives in CookView).
- **Planned for today** below the Cook screen: cook a planned dish or open its saved playlist.
- **Units**: Settings › Kitchen › Units (metric / imperial, default from region). Saved amounts stay as typed and are shown converted (`AmountText`); the AI gets the unit system; "oz", "lb", "qt", "cups" are understood when typed.
- Shop, Journal and Friends use small titles; the large title jumped under the pinned picker when a tab came back.
- 166 tests pass.

## 2027-01-01 – Gold starting screen text
- With a gold icon (Gold, Kintsugi, Glaze) the quote is bronze (light) / gold beige (dark), the chef's name a lighter bronze / muted gold (`SplashGold` in SplashView.swift). Chrome keeps the normal colours.
- Kintsugi keeps the gold hat (confirmed by the user).
- Test checks all four colours reach contrast 4.5 on both ends of the gradient (155 pass).

## 2027-01-01 – More human voice
- New `ChefVoice.swift` (Speaker moved out of OnboardingView.swift).
- Skips the robotic Eloquence and novelty voices; ranks Personal Voice > Premium > Enhanced > standard.
- Speaks sentence by sentence with a 0.12 s pause; standard voices a touch slower.
- Settings › Chef's voice › "Choose a voice": every natural English voice grouped by quality, with preview, checkmark, "Automatic", and "Use my Personal Voice".
- Saved as `@AppStorage("voiceID")` (empty = automatic). Voice list refreshes when you download a new voice.
- 4 new tests (154 pass).

## 2027-01-01 – New Kintsugi icon

- `AppIcon-Kintsugi` and `IconKintsugi` replaced with the pictures from ChefKintsugiIcon.zip: a solid clay hat mended with gold seams. Brown on cream in light mode, pale stone on black in dark mode. Same names, so no code changes.
- The starting screen still shows the gold hat for Kintsugi.

## 2027-01-01 – Clay icon renamed Glaze, follows the colour theme

- iOS can only switch to Home Screen icons that are built into the app, so there are now 12 Glaze icons, one per colour theme (`AppIcon-Glaze-I` … `-T`, light and dark, plus `IconGlaze-<ID>` picker pictures). `AppIcon-Clay` and `IconClay` were removed.
- Each Glaze icon is the Clay icon with its brushed background recoloured to the theme's main (Cook) wall colour: light wall for light mode, dark wall for dark mode. The gold hat is untouched; it was found by comparing Clay with Gold. Kiln earth's Glaze matches the old Clay. Made with `Tools/MakeGlazeIcons.swift` from `Tools/GlazeSource/clay-*.png`.
- `AppIconChoice.glaze`:
  - `iconName` and `preview` use the current theme.
  - `choice(forIconName:)` treats any Glaze version, and the old `AppIcon-Clay`, as Glaze.
  - `followTheme()` switches the Home Screen icon when you pick another theme while Glaze is on. iOS shows its short "icon changed" message each time.
  - An old Clay icon is moved to this theme's Glaze the next time More settings opens.
- The build setting lists Gold, Kintsugi and the 12 Glaze sets.
- The app's compiled picture file (Assets.car) is about 31 MB in a Debug build.
- Tests: 150 pass (one Glaze per theme, every picker picture for every theme loads, the old Clay name maps to Glaze).

## 2027-01-01 – App icon picker and gold starting screen, both stages, matched to "Prompt for Claude in Xcode: app icon picker and gold starting screen"

- **Stage 1:**
  - `AppIconChoice.swift` (replaces AppIcons.swift) with `AppIconChoice.current` read from iOS.
  - Build setting `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = AppIcon-Gold AppIcon-Kintsugi AppIcon-Clay` on the MyApp target (the target's own block, so Debug and Release).
  - More settings: **App icon** right under Appearance, with four 62 pt tiles (corner radius 14), and a ring plus checkmark on the chosen one.
    - A tile is marked only after `setAlternateIconName` succeeds; otherwise it says "Couldn't change the icon".
    - The section is hidden if `supportsAlternateIcons` is false. The footer text is as in the prompt. VoiceOver reads "Gold icon", selected.
  - Tests: Chrome's name is nil, the other three differ, every preview picture loads.
- **Stage 2:**
  - `SplashView` reads `AppIconChoice.current` once. It shows `LaunchHatGold` + `HatVideo.url(gold:dark:)` (renamed from ChromeVideo) for gold, or the chrome hat and video.
  - The gold video mask is solid to 80 % of the radius; chrome keeps its mask.
  - Gold background: #FFFCF6→#EAE1D1 in light mode, #28211B→#060403 in dark mode.
  - The launch screen is now only `LaunchBackground` (UIImageName and UIImageRespectsSafeAreaInsets removed), so the chrome hat can't flash. The hat fades in over 0.35 s with the gradient.
  - The quote and its timing are unchanged. Test: all four hat videos are found.
- If the chrome hat still flashes first on the iPhone, restart it: iOS caches launch screens.
- Tests: 149 pass.

## 2027-01-01 – App icons, Siri-like voice feedback, Settings as a sheet

- **App icons** (from ChefIcons.zip): More settings › App icon offers Chrome (main), Gold, Kintsugi and Clay (`AppIcons.swift`, `setAlternateIconName`). The alternate sets are listed in the build setting `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`, added by hand to project.xcproj. The gold icons also switch the starting screen to the gold hat (`LaunchHatGold` + `SplashGold-light/-dark.mp4`). iOS's own launch screen can't change per icon, so it still shows the chrome hat for a moment before the gold splash.
- The "Prompt icons" .md file wasn't in the zip or on the Desktop/Downloads, so this follows the zip's contents.
- **Voice, more like Siri:**
  - The mic reads your loudness (`VoiceLevel`, polled 20×/s from the capture session, nothing recorded). The orb grows a little, rings ripple faster and wider, and a brass halo breathes as you talk.
  - A warm glow runs around the screen edge while Chef listens (`ListeningGlow`).
  - A "start" haptic when listening begins, a "stop" haptic when it ends.
  - While planning, two gold arcs circle the orb (sparkles icon) and the header says "Thinking…".
  - Chef answers in a caption under the orb and out loud, unless coaching is "Quiet": "Got it…", "Here's Risotto: 5 steps…", or "I didn't catch that…" (`ChefReply`). It stops talking when you tap the mic again.
  - Hands-free cooking: the waveform icon fills with your voice, and "start timer" is confirmed out loud.
  - Settings › Chef's voice shows which voice is used and suggests downloading an Enhanced/Premium voice when only the basic one is installed.
  - Reduce Motion stops the swirling and rippling.
- **Settings** now opens as a sheet over the whole app, with Done. No tab bar and no swiping between tabs there.
- Tests: 148 pass.

## 2027-01-01 – Fade-and-slide tabs, tidier Settings, glaze and kintsugi switches, genre headings

- **Tabs:** while you swipe, the screen's content fades as it slides (down to 35 %) and the wall stays solid. The new tab fades in as it glides into place. Tapping a tab in the tab bar now slides it in a quarter of the screen from its side and fades it in (`TabPaging.fade`, `TabPager.tapFade`, `MainView.slideIn`). It's off with Reduce Motion.
- **Settings order:** Chef, Kitchen (with "Cooking gadgets" as its own screen, `GadgetsView`), Music you cook to, Chef's voice, Demo, and **More settings** last. The Apple Music test moved into More settings.
- **Walls:** "Brushed glaze" off now means flat colour with no texture at all (no limewash and no grain either). A separate **Kintsugi** switch shows or hides the gold seams (`ThemeStore.showsKintsugi`, saved as "kintsugi").
- **Genres:** each genre group is a heading you tap to open. It shows "6 subgenres" or "2 of 6 liked". While searching, the matching groups open by themselves. In onboarding each open group has "Like all" / "Unlike all" (`GenrePicks.settingAll`, `likedCount`).
- The Apple Music play test works on the user's iPhone.
- Tests: 144 pass.

## 2027-01-01 – Colour themes stages 1 and 2: 12 themes, More settings, brushed glaze

- **More settings** (Settings → top row): a new screen for extra settings. Later settings go here too.
- **Stage 1, themes:** `Themes.swift` (from ChefThemes.zip) has 12 pottery themes. Each gives every tab its own wall and accent. Dark mode always uses brass accents. `Mode.color`, `wall` and `onAccent` now come from the chosen theme instead of the Paint colour sets. The default is Kiln earth. More settings shows the 12 themes as swatches, plus Appearance (Match iPhone / Light / Dark), applied app-wide with `preferredColorScheme`.
- **Stage 2, glaze:** with "Brushed glaze" on (the default), the walls get the brushed texture (Brushed<Tab>, light and dark) and gold seams (Seam<Tab>) from `Assets.xcassets/Theme`. Off gives the old plain matte limewash.
- Tests: 141 pass. New: 12 unique themes, fallback to Kiln earth, every theme readable at 4.5:1 or better (button text, dark buttons, accent on wall), appearance choices.
- The old `<Tab>Accent/Wall/OnAccent` colour sets in the Paint folder are no longer used by the app. They are kept for now. `PaintInkSecondary` and `PaintCardFill` are still used.
- The theme prompt text wasn't in the zip, so the stage split above is my reading of it.

## 2027-01-01 – Music stages 2–4: real songs, a mix, play it

- **Play test** (Settings → Apple Music test): finds 3 Norah Jones songs with Apple's iTunes search and plays them in the Music app (`MPMusicPlayerController.systemMusicPlayer.setQueue(with:)`). Asks for Music access on the tap (`NSAppleMusicUsageDescription`). Whether it plays with a free Apple account (no Apple Music subscription) still needs checking on the iPhone.
- **The mix** (Cook → Music):
  - The on-device model only writes a brief: up to 2 of your genres, and calm or lively for Prep, Cook and Eat. It never names songs.
  - Songs come from `MusicCatalog.swift` (6–8 real artists per genre, tagged calm or lively) plus the iTunes search. At most 10 artists are looked up. Only the artist name is sent, and answers are cached for 7 days.
  - Rules (`MixRules` in MusicMix.swift, tested): at most 2 genres; exact artist name; at most 2 songs per artist and never two in a row; no explicit or duplicate songs; length = step times + 30 minutes for eating; order Prep, Cook, Eat.
  - Shows the total time, "Swap" per song and "New mix". Without AI you pick the genre from a menu and the same rules apply.
- **Play it:** with Apple Music you get "Play in Music" (a queue, no playlist is saved in your library), and a tapped song opens in Apple Music. With Spotify or YouTube Music, a tapped song opens a search for it.
- **Plan a meal:** "Add playlist" makes a mix and saves it on the plan (`platform`, `playlistQueries`). The plan's ⋯ menu gets "Playlist", which lists the songs.
- Tests: 137 pass (9 new: mix rules, swap, exact artist, iTunes answer parsing, what's sent).
- **Before release:** check Apple's Search API terms (about 20 searches a minute; the results are meant for promoting the iTunes/Apple Music store).
- **Still open:** Spotify login needs your Spotify Client ID and the redirect `chef://spotify-callback`. MusicKit waits for the paid developer program.

## Session, 1 January 2027
- Done: Friends stages 3 and 4. A dish's chat now has a writing bar: "Just you" saves notes; with friends the (↑) opens Apple's Messages with "<dish>: <text>" (and the dish photo if you chose "Send the dish photo"), and only a really sent message becomes a bubble; cancel keeps your text. Without Messages (simulator): Share… or Save as note. (+) menu: Add their reply (pick friend, paste or type, optional stars → their rating), Hand over my phone to rate (full screen: name, stars, one line, Done), Send the dish photo. Top right "Cooked with": tick known names or type a new one. Day lines between days, long-press Copy / Delete. Journal "Ask a friend" and the plan card's "Chat about it" open the chat. 125 tests pass.
- Works on the phone: not checked yet. Check: send a message to yourself; it must arrive and show as a bubble.
- Also: tab swipe is now fluid: the screen follows your finger, the next tab's wall slides in beside it, let go past 40 % (or flick) to switch, otherwise it springs back. Reduce Motion switches without sliding. 128 tests pass. The last simulator check of the glide could not run (simulator sessions kept closing), so check it on the phone.
- Next: Music stages 2-4.

## Session, 31 December 2026 (just before midnight)
- Done: fixed the white (light) / black (dark) strips at the sides of Cook: with nothing at home the Cook screen was only as wide as its text, so the wall was too. Every tab screen now always fills the screen. Swipe sideways on a tab's first screen to go to the next or previous tab (tab bar stays; row swipes like Delete/Clear chat and sideways chip rows still win; inside a dish or form swiping still means Back). Placeholders in text fields use the readable PaintInkSecondary. The "+" on Journal and Friends is teal/plum instead of system green. New "Tabs" and "Cook, nothing at home" previews. Checked in the simulator; 115 tests pass.
- Works on the phone: not checked yet.
- Next: Friends stage 3 (writing messages, "Cooked with"), Music stage 2 (needs Spotify Client ID).

## Session, 31 December 2026 (before midnight)
- Done: paint stage 3. Settings, Onboarding and every sheet and form (add/edit meal, plan, pantry item, rating, friend, store layout, offers, scan review, store) sit on their tab's painted wall with cream cards (PaintCardFill) instead of white or grey. New `paintedList(_:)` helper in Theme.swift. Widget green follows light/dark (#323E20 light, #D6E2B9 dark, because #323E20 is unreadable on a dark widget). Splash and yellow "on offer" tag unchanged. 115 tests pass.
- Broken or open: typed-field placeholders are faint on paint in dark mode. Cook wall looks wrong on the phone (dark mode) — next.
- Works on the phone: not checked yet (light, dark, larger text).
- Next: fix Cook wall, swipe between tabs.

## Session, 31 December 2026 (late night)
- Done: paint stages 1 and 2. Paint colour sets and textures in Assets.xcassets. Each tab has its wall (PaintedWall: matte colour, limewash, grain; the moving blobs are gone) and its accent: Cook ochre, Shop sage, Journal teal, Friends plum. App accent = Cook. Text on accents uses OnAccent (Chef pill letter, genre chips, to-buy tiles, How much? card, filled buttons, mic button, my chat bubbles, friend initials). Stars use PaintStar; use-soon, errors and finished timers use PaintWarn; secondary text uses PaintInkSecondary. The fixed shop green is gone. 115 tests pass.
- Works on the phone: not checked yet.
- Next: paint stage 3 (Settings, Onboarding, sheets, widget), then Friends stage 3.

## Session, 31 December 2026 (night)
- Done: Friends stage 2. Friends tab has Dishes | People. Dishes lists every meal and plan once, newest activity first, with photo, day, last message or rating, friends' average or "Planned". Search finds dish names, friends and message text. Swipe "Clear chat" asks first and keeps the dish and ratings. (+) opens a dish's chat or adds a rating. Tapping a dish opens a read-only chat (writing comes in stage 3). Demo chats in the sample data. 115 tests pass.
- Works on the phone: not checked yet.
- Next: paint colours stages 1 and 2, then Friends stage 3.

## Session, 31 December 2026 (evening)
- Done: Friends chats stage 1 (data only, nothing new on screen). New `ProjectMessage` (text, date, author, photo, meal or plan). Meals and plans have `cookedWith` and `messages` (deleting a dish deletes its messages). "I cooked it" now moves the chat and friends to the journal entry before deleting the plan (`DishChat.journal`). Rules for the chat list in `DishChat.swift`: newest activity, second line, "waiting for". 111 tests pass.
- Also today: chrome icon and moving chrome hat on the starting screen, quote readable 3 s, music stage 1 (grouped genres, YouTube Music, music button in cooking and shopping mode), voice works on silent, centred "How much?" card, amounts and auto-sorting in At home.
- Works on the phone: not checked yet. Check that old meals, plans and ratings survive installing over the old app.
- Next: Friends stage 2 (chat list and search). Paint colours stage 1 waits for OK.

## State on 31 December 2026 (code review of GitHub commit a2a0493, not built or run)
Repo: github.com/Linoooodino/actual-chef. The real app is far beyond the starter code; project is `actual.chef.xcodeproj`, code in `actual.chef/`.

Works in code: 4 tabs, top-left pill, 4-step onboarding, splash quotes, voice/typed plan, step-by-step cooking with read-aloud and hands-free, pantry + fridge scan, shopping list (plus store reminder, widget, Siri), journal + calendar, friend ratings, settings.

Missing from spec.md:
- Project plan: visible "Add project plan" button (only "Plan a meal" in + menu), playlist (model fields unused), Cook/edit on a plan, spoken or recipe steps
- Music: only Spotify and Apple Music; not inside cooking mode
- Cook: next-plan card, inspiration, editable steps, old sense notes on the next cook, Hints/Coach/Teacher behave the same, no sense checks or timers with AI off
- Shop: edit items and best-by date (only sample data sets it), sorting, icon grid, review before adding scans, receipts
- Friends: named "Friends" not Messages, no send button on the tab (share is text only), no per-dish average
- Journal photos from library only; Cook/Friends colours swapped versus spec

Bugs seen: changing step cancels the timer; timer has no sound or notification. README lists folders and a project name that don't exist.

## State on 27 December 2026
- Ticked: Mac and Xcode updated, iPhone on iOS 27, old Xcode project dropped if broken
- Open: empty app on the phone, GitHub repo, starter code added, 3 recipes
- Starter Swift code written but never compiled
- AI risk test: not done yet
- App icon (light and dark) made on 31 December: chef-app-icon.zip. Black and white glass outline of the chef hat, no circle or colour (the coloured version was rejected); flat layers for Icon Composer included

## Entry template
### Session N, date
- Done:
- Works on the phone:
- Broken or open:
- Next:
