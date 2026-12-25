import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main struct BarbellWidgets: WidgetBundle { var body: some Widget { WorkoutLiveActivity() } }

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivity.self) { c in
            LockScreen(name: c.attributes.name, started: c.attributes.started, state: c.state)
                .activityBackgroundTint(Palette.black).activitySystemActionForegroundColor(Palette.yellow)
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.state.set).font(.caption).foregroundStyle(Palette.muted)
                        Text(c.state.exercise).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) { Clock(started: c.attributes.started, state: c.state).font(.title2.weight(.bold)).padding(.trailing, 4) }
                DynamicIslandExpandedRegion(.bottom) { Actions(state: c.state).padding(.top, 4) }
            } compactLeading: {
                Image(systemName: c.state.isResting(at: .now) ? "timer" : "dumbbell.fill").foregroundStyle(Palette.yellow).accessibilityLabel(c.state.isResting(at: .now) ? "Resting" : "Workout")
            } compactTrailing: {
                Clock(started: c.attributes.started, state: c.state).font(.caption.weight(.semibold)).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: c.state.isResting(at: .now) ? "timer" : "dumbbell.fill").foregroundStyle(Palette.yellow)
            }
            .keylineTint(Palette.yellow)
        }
    }
}

/// Rest left while resting, otherwise how long the workout has run. The system counts, not the app.
private struct Clock: View {
    let started: Date, state: WorkoutActivity.ContentState
    var body: some View {
        if let from = state.restStarted, let to = state.restEnds, to > .now {
            Text(timerInterval: from...to, countsDown: true).monospacedDigit().foregroundStyle(Palette.yellow).multilineTextAlignment(.trailing)
        } else {
            Text(timerInterval: started...started.addingTimeInterval(8 * 3600), countsDown: false).monospacedDigit().foregroundStyle(.white).multilineTextAlignment(.trailing)
        }
    }
}

private struct Actions: View {
    let state: WorkoutActivity.ContentState
    var body: some View {
        HStack(spacing: 10) {
            if state.isResting(at: .now) {
                Button(intent: AddRestIntent()) { Text("+15 s").frame(maxWidth: .infinity) }.tint(.white.opacity(0.25))
                Button(intent: SkipRestIntent()) { Text("Skip rest").frame(maxWidth: .infinity) }.tint(Palette.yellow).foregroundStyle(Palette.ink)
            } else if !state.isFinished, state.total > 0 {
                Text(state.target).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
                Button(intent: CompleteSetIntent()) { Label("Done", systemImage: "checkmark") }.tint(Palette.yellow).foregroundStyle(Palette.ink)
            } else { Text(state.total == 0 ? "Open BARBELL to add an exercise" : "All sets done. Open BARBELL to finish.").font(.subheadline).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .buttonStyle(.borderedProminent).fontWeight(.semibold)
    }
}

private struct LockScreen: View {
    let name: String, started: Date, state: WorkoutActivity.ContentState
    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.isResting(at: .now) ? "Rest, then \(state.set.lowercased())" : state.set.isEmpty ? name : state.set).font(.caption).foregroundStyle(Palette.secondary)
                    Text(state.exercise).font(.headline).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 12)
                Clock(started: started, state: state).font(.title.weight(.bold)).frame(maxWidth: 110, alignment: .trailing)
            }
            ProgressView(value: Double(state.done), total: Double(max(1, state.total))).tint(Palette.yellow).accessibilityLabel("Sets done").accessibilityValue("\(state.done) of \(state.total)")
            Actions(state: state)
        }
        .padding(16)
    }
}
