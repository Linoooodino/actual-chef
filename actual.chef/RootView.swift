//
//  RootView.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//


import SwiftUI

struct RootView: View {
    @AppStorage("onboarded") private var onboarded = false

    var body: some View {
        if onboarded { MainView() } else { OnboardingView() }
    }
}

struct MainView: View {
    @AppStorage("lastTab") private var tab = Mode.cook.rawValue

    var body: some View {
        TabView(selection: $tab) {
            ForEach(Mode.allCases) { mode in
                Tab(mode.title, systemImage: mode.symbol, value: mode.rawValue) {
                    NavigationStack { ModeScreen(mode: mode) }
                }
            }
        }
        .tint((Mode(rawValue: tab) ?? .cook).color)
    }
}

/// Placeholder screen; each session replaces one of these.
struct ModeScreen: View {
    let mode: Mode

    var body: some View {
        ZStack {
            LiquidBackground(color: mode.color)
            ContentUnavailableView(mode.title, systemImage: mode.symbol, description: Text(mode.note))
        }
        .toolbar {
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

    var body: some View {
        HStack(spacing: 8) {
            Text(String(name.first ?? "C").uppercased())
                .font(.footnote.bold())
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(.tint, in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text("Chef \(name)").font(.footnote.weight(.semibold))
                Text(level).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}