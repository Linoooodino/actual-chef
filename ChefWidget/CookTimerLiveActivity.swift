//
//  CookTimerLiveActivity.swift
//  ChefWidget
//
//  Lock Screen and Dynamic Island countdown for a cooking-step timer.
//  AlarmKit needs this for timers with a countdown; the ringing itself is done by the system.
//

import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

struct CookTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<CookTimerMetadata>.self) { context in
            // Lock Screen
            HStack(spacing: 12) {
                Image(systemName: "timer").font(.title2).foregroundStyle(context.attributes.tintColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.metadata?.label ?? "Cooking timer")
                        .font(.headline)
                        .lineLimit(2)
                    if let dish = context.attributes.metadata?.dish, !dish.isEmpty {
                        Text(dish).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                TimeLeft(mode: context.state.mode)
                    .font(.title.monospacedDigit().bold())
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "timer").foregroundStyle(context.attributes.tintColor)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimeLeft(mode: context.state.mode).font(.title2.monospacedDigit().bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.attributes.metadata?.label ?? "Cooking timer").lineLimit(1)
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(context.attributes.tintColor)
            } compactTrailing: {
                TimeLeft(mode: context.state.mode).monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(context.attributes.tintColor)
            }
        }
    }
}

/// Counts down by itself; the system updates the state when the timer is paused or rings.
private struct TimeLeft: View {
    let mode: AlarmPresentationState.Mode

    var body: some View {
        switch mode {
        case .countdown(let countdown):
            Text(timerInterval: Date.now...countdown.fireDate, countsDown: true)
                .multilineTextAlignment(.trailing)
        case .paused:
            Text("Paused")
        default:
            Text("Done!")
        }
    }
}
