//
//  MusicMix.swift
//  MyApp
//
//  A playlist for what you're cooking: Prep, Cook and Eat, from real songs only.
//  Songs come from Apple's iTunes Search (only artist names are sent). The AI may pick the
//  genres and the mood, but it never names a song.
//

import Foundation
import MediaPlayer

/// One real song from Apple's store.
struct Song: Codable, Hashable, Identifiable {
    let id: Int             // store ID
    let title: String
    let artist: String
    let seconds: Int
    let explicit: Bool
    let storeURL: String?

    /// "Title – Artist", what's saved on a planned meal and searched in other apps.
    var query: String { "\(title) – \(artist)" }
}

/// What the mix should be: up to 2 genres, and calm or lively for each part of the meal.
struct MusicBrief: Hashable {
    var genres: [String]
    var prep: Mood = .calm
    var cook: Mood = .lively
    var eat: Mood = .calm
}

/// One part of the meal and how long its music should last.
struct MixPhase: Hashable, Identifiable {
    let name: String        // Prep, Cook, Eat
    let symbol: String
    let mood: Mood
    let minutes: Int
    var id: String { name }
}

/// A song in the mix, with the part of the meal it plays in.
struct MixSong: Hashable, Identifiable {
    let phase: String
    let song: Song
    var id: String { "\(phase)-\(song.id)" }
}

/// The playlist rules, as plain functions so they can be tested.
enum MixRules {
    static let eatingMinutes = 30
    static let maxArtistsToSearch = 10
    static let maxSongsPerArtist = 2

    /// At most 2 genres, each once, only ones Chef knows.
    static func genres(_ genres: [String]) -> [String] {
        var seen: [String] = []
        for genre in genres.map({ $0.trimmingCharacters(in: .whitespaces) })
        where MusicCatalog.byGenre[genre] != nil && !seen.contains(genre) {
            seen.append(genre)
        }
        return Array(seen.prefix(2))
    }

    /// Prep, Cook and Eat. The step times are split a third for prep and the rest for cooking
    /// (at least 20 minutes together), plus 30 minutes for eating.
    static func phases(for brief: MusicBrief, stepMinutes: Int) -> [MixPhase] {
        let cooking = max(stepMinutes, 20)
        let prep = Int((Double(cooking) / 3).rounded())
        return [MixPhase(name: "Prep", symbol: "carrot", mood: brief.prep, minutes: prep),
                MixPhase(name: "Cook", symbol: "flame", mood: brief.cook, minutes: cooking - prep),
                MixPhase(name: "Eat", symbol: "fork.knife", mood: brief.eat, minutes: eatingMinutes)]
    }

    /// Artists to look up: at most 10, from the chosen genres, the ones matching the moods first.
    static func artistsToSearch(for brief: MusicBrief, seed: UInt64) -> [CatalogArtist] {
        var generator = SeededGenerator(seed: seed)
        let all = genres(brief.genres).flatMap(MusicCatalog.artists(for:))
        var unique: [CatalogArtist] = []
        for artist in all.shuffled(using: &generator) where !unique.contains(where: { $0.name == artist.name }) {
            unique.append(artist)
        }
        // Make sure both moods are there if the brief needs both.
        let moods = Set([brief.prep, brief.cook, brief.eat])
        var picked: [CatalogArtist] = []
        for mood in Mood.allCases where moods.contains(mood) {
            picked += unique.filter { $0.mood == mood }.prefix(maxArtistsToSearch / moods.count)
        }
        for artist in unique where picked.count < maxArtistsToSearch && !picked.contains(artist) {
            picked.append(artist)
        }
        return Array(picked.prefix(maxArtistsToSearch))
    }

    /// A song Chef may use: really by that artist (exact name), not explicit, has a length.
    static func allowed(_ song: Song, by artist: CatalogArtist) -> Bool {
        song.artist == artist.name && !song.explicit && song.seconds > 0
    }

    /// Builds the mix: Prep, Cook, Eat in that order, each long enough for its minutes.
    /// No explicit or duplicate songs, at most 2 per artist, never the same artist twice in a row.
    static func build(phases: [MixPhase], artists: [CatalogArtist], songs: [String: [Song]],
                      seed: UInt64) -> [MixSong] {
        var generator = SeededGenerator(seed: seed)
        var mix: [MixSong] = []
        for phase in phases {
            let pool = candidates(for: phase, artists: artists, songs: songs).shuffled(using: &generator)
            var seconds = 0
            for song in pool where seconds < phase.minutes * 60 {
                if fits(song, after: mix) {
                    mix.append(MixSong(phase: phase.name, song: song))
                    seconds += song.seconds
                }
            }
        }
        return mix
    }

    /// Swaps one song for another one that follows the same rules, or leaves the mix unchanged.
    static func swap(_ index: Int, in mix: [MixSong], phases: [MixPhase], artists: [CatalogArtist],
                     songs: [String: [Song]], seed: UInt64) -> [MixSong] {
        guard mix.indices.contains(index), let phase = phases.first(where: { $0.name == mix[index].phase })
        else { return mix }
        var generator = SeededGenerator(seed: seed)
        var others = mix
        let old = others.remove(at: index)
        for song in candidates(for: phase, artists: artists, songs: songs).shuffled(using: &generator)
        where song.id != old.song.id {
            var trial = others
            trial.insert(MixSong(phase: phase.name, song: song), at: index)
            if isValid(trial) { return trial }
        }
        return mix
    }

    /// Every rule at once; used by `swap` and the tests.
    static func isValid(_ mix: [MixSong]) -> Bool {
        var seen: [MixSong] = []
        for item in mix {
            guard fits(item.song, after: seen) else { return false }
            seen.append(item)
        }
        let order = ["Prep", "Cook", "Eat"]
        let indices = mix.compactMap { order.firstIndex(of: $0.phase) }
        return indices == indices.sorted()
    }

    static func totalSeconds(_ mix: [MixSong]) -> Int { mix.map(\.song.seconds).reduce(0, +) }

    /// "1 h 12 min" or "48 min".
    static func durationText(seconds: Int) -> String {
        let minutes = Int((Double(seconds) / 60).rounded())
        return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    // MARK: Helpers

    private static func candidates(for phase: MixPhase, artists: [CatalogArtist],
                                   songs: [String: [Song]]) -> [Song] {
        var matching = artists.filter { $0.mood == phase.mood }
        if matching.isEmpty { matching = artists }      // a genre with only one mood still plays
        return matching.flatMap { artist in (songs[artist.name] ?? []).filter { allowed($0, by: artist) } }
    }

    private static func fits(_ song: Song, after mix: [MixSong]) -> Bool {
        guard !song.explicit else { return false }
        if mix.contains(where: { $0.song.id == song.id || sameSong($0.song, song) }) { return false }
        if mix.filter({ $0.song.artist == song.artist }).count >= maxSongsPerArtist { return false }
        if mix.last?.song.artist == song.artist { return false }
        return true
    }

    /// Same title by the same artist (e.g. the album and the single version).
    private static func sameSong(_ a: Song, _ b: Song) -> Bool {
        func plain(_ title: String) -> String {
            title.lowercased().components(separatedBy: " (").first?
                .components(separatedBy: " - ").first?.trimmingCharacters(in: .whitespaces) ?? title
        }
        return a.artist == b.artist && plain(a.title) == plain(b.title)
    }
}

/// Repeatable shuffling: the same seed gives the same mix, a new seed a new mix.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Apple's iTunes Search

/// Looks up an artist's songs. Sends only the artist's name. Results are kept for a week,
/// so a new mix doesn't search again (Apple allows about 20 searches a minute).
enum ITunesSearch {
    struct Response: Decodable {
        struct Item: Decodable {
            let trackId: Int?
            let trackName: String?
            let artistName: String?
            let trackTimeMillis: Int?
            let trackExplicitness: String?
            let trackViewUrl: String?
        }
        let results: [Item]
    }

    static func url(for artist: String) -> URL? {
        var parts = URLComponents(string: "https://itunes.apple.com/search")
        parts?.queryItems = [
            URLQueryItem(name: "term", value: artist),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "attribute", value: "artistTerm"),
            URLQueryItem(name: "country", value: "de"),
            URLQueryItem(name: "limit", value: "15"),
        ]
        return parts?.url
    }

    /// Turns Apple's answer into songs, skipping anything incomplete.
    static func songs(from data: Data) throws -> [Song] {
        try JSONDecoder().decode(Response.self, from: data).results.compactMap { item in
            guard let id = item.trackId, let title = item.trackName, let artist = item.artistName else { return nil }
            return Song(id: id, title: title, artist: artist, seconds: (item.trackTimeMillis ?? 0) / 1000,
                        explicit: item.trackExplicitness == "explicit", storeURL: item.trackViewUrl)
        }
    }

    static func songs(by artist: String) async throws -> [Song] {
        if let cached = Cache.load(artist) { return cached }
        guard let url = url(for: artist) else { return [] }
        let (data, _) = try await URLSession.shared.data(from: url)
        let songs = try songs(from: data)
        Cache.save(songs, for: artist)
        return songs
    }

    /// Small file cache in the app's Caches folder.
    private enum Cache {
        static let maxAge: TimeInterval = 7 * 24 * 3600

        static func file(_ artist: String) -> URL? {
            let safe = artist.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "_" }.joined()
            return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appendingPathComponent("itunes-\(safe).json")
        }

        static func load(_ artist: String) -> [Song]? {
            guard let file = file(artist),
                  let date = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date,
                  Date.now.timeIntervalSince(date) < maxAge,
                  let data = try? Data(contentsOf: file) else { return nil }
            return try? JSONDecoder().decode([Song].self, from: data)
        }

        static func save(_ songs: [Song], for artist: String) {
            guard let file = file(artist), let data = try? JSONEncoder().encode(songs) else { return }
            try? data.write(to: file)
        }
    }
}

// MARK: - Playing in Apple's Music app

/// Queues songs in the Music app. Saves no playlist. Needs Apple Music on the phone; with a free
/// account Apple may refuse, then Chef says so and the song links still work.
@MainActor
enum AppleMusicPlayer {
    /// Returns nil when playing started, otherwise a message for the screen.
    static func play(_ songs: [Song]) async -> String? {
        guard !songs.isEmpty else { return "No songs to play." }
        let status = await withCheckedContinuation { continuation in
            MPMediaLibrary.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else {
            return "Chef isn't allowed to use Apple Music. You can allow it in Settings › Apps › Chef."
        }
        let player = MPMusicPlayerController.systemMusicPlayer
        player.setQueue(with: songs.map { String($0.id) })
        let error: Error? = await withCheckedContinuation { continuation in
            player.prepareToPlay { continuation.resume(returning: $0) }
        }
        if let error {
            print("Apple Music couldn't prepare:", error.localizedDescription)
            return "Apple Music couldn't play these songs. This may need an Apple Music subscription."
        }
        player.play()
        return nil
    }
}

// MARK: - Making a mix

/// Makes, keeps and changes the mix for one dish. Used in Cook and when planning a meal.
@MainActor @Observable
final class MixMaker {
    var brief = MusicBrief(genres: [])
    var mix: [MixSong] = []
    var isWorking = false
    var message: String?

    private(set) var phases: [MixPhase] = []
    private var artists: [CatalogArtist] = []
    private var songs: [String: [Song]] = [:]
    private var seed = UInt64.random(in: 0...UInt64.max)

    var totalText: String {
        "\(mix.count) songs · " + MixRules.durationText(seconds: MixRules.totalSeconds(mix))
    }

    /// The AI's brief when it's available, otherwise your genre with calm–lively–calm.
    func make(dish: String, stepMinutes: Int, pickedGenre: String?, savedGenres: String) async {
        isWorking = true
        message = nil
        defer { isWorking = false }
        seed = UInt64.random(in: 0...UInt64.max)

        var brief = MusicBrief(genres: [pickedGenre ?? ""])
        // Chef chooses: first music that fits the dish (ragù → Italian classics), otherwise your genres.
        var dishGenre: String? = pickedGenre == nil ? DishMusic.genre(for: dish) : nil
        if pickedGenre == nil, dishGenre == nil { dishGenre = await ChefAI.dishGenre(for: dish) }
        if let dishGenre {
            brief = MusicBrief(genres: [dishGenre])
        } else if pickedGenre == nil {
            let mine = savedGenres.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
            brief.genres = mine.isEmpty ? ["Jazz"] : mine
            if ChefAI.unavailableReason == nil,
               var draft = try? await ChefAI.musicBrief(for: dish, minutes: stepMinutes, genres: brief.genres) {
                if draft.genres.isEmpty { draft.genres = brief.genres }    // keep your genres if it picked none
                brief = draft
            }
        }
        brief.genres = MixRules.genres(brief.genres)
        if brief.genres.isEmpty { brief.genres = ["Jazz"] }
        self.brief = brief
        phases = MixRules.phases(for: brief, stepMinutes: stepMinutes)
        artists = MixRules.artistsToSearch(for: brief, seed: seed)

        var found: [String: [Song]] = [:]
        var failed = 0
        for artist in artists {
            do { found[artist.name] = try await ITunesSearch.songs(by: artist.name) } catch { failed += 1 }
        }
        songs = found
        mix = MixRules.build(phases: phases, artists: artists, songs: songs, seed: seed)
        if mix.isEmpty {
            message = failed > 0 ? "Couldn't reach Apple's music search. Check your internet and try again."
                                 : "No songs found for \(brief.genres.joined(separator: " and ")). Try another genre."
        }
    }

    func swap(_ item: MixSong) {
        guard let index = mix.firstIndex(of: item) else { return }
        seed &+= 1
        let swapped = MixRules.swap(index, in: mix, phases: phases, artists: artists, songs: songs, seed: seed)
        if swapped == mix { message = "No other song fits here." } else { message = nil; mix = swapped }
    }
}
