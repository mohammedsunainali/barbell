import BarbellCore
import SwiftUI

/// Sends a workout back to the app that asked for it. For every other workout there is nothing here.
struct ReturnButton: View {
    @Environment(AppStore.self) private var store
    let workout: Workout
    var sent: () -> Void = {}
    @State private var failed = false
    var body: some View {
        if let app = workout.origin?.app {
            VStack(spacing: Space.s) {
                Button { Task { if await store.sendBack(workout) { sent() } else { failed = true } } } label: { Label("Send to \(app.name)", systemImage: "arrow.up.forward.app") }
                    .buttonStyle(.secondary).accessibilityIdentifier("send-back")
                Text("Sends the start and end time, the type and your sets.").style(.caption, Palette.muted).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .alert("\(app.name) did not open", isPresented: $failed) { Button("OK") {} } message: { Text("Your workout is saved here. You can send it later from History.") }
        }
    }
}
