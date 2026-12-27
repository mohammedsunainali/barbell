import BarbellCore
import SwiftUI

@main
struct BarbellApp: App {
    @State private var store: AppStore
    @Environment(\.scenePhase) private var phase

    init() {
        Appearance.apply()
        #if DEBUG
        let store = TestSetup.store() ?? AppStore()
        #else
        let store = AppStore()
        #endif
        store.alerts.activate()
        WorkoutCommands.run = { [weak store] in await store?.run($0) }
        _store = State(initialValue: store)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark).tint(Palette.yellow)
                .task { await store.load() }
                .onOpenURL { url in Task { await store.open(url) } }
                .onChange(of: phase) { _, now in
                    if now == .background { store.finishSavingInBackground() }
                    if now == .active, store.isLoaded { store.cameBack() }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Accepting a plan completes onboarding on disk straight away; the "ready" screen stays until it is left.
    @State private var isOnboarding = false

    var body: some View {
        ZStack {
            if store.isLoaded {
                if isOnboarding || Onboarding.isNeeded(store.state) {
                    OnboardingView { isOnboarding = false; store.openWaitingLink() }.onAppear { isOnboarding = true }.transition(.asymmetric(insertion: .identity, removal: .opacity))
                } else { MainTabs().transition(.opacity) }
            }
            // The welcome screen's own mark starts where this one stands, so there this one simply goes.
            LaunchView().opacity(store.isLoaded ? 0 : 1).animation(Onboarding.isNeeded(store.state) ? nil : Motion.calm(Motion.gentle, reduce), value: store.isLoaded)
                .allowsHitTesting(false).accessibilityHidden(store.isLoaded)
        }
        .animation(Motion.calm(Motion.gentle, reduce), value: store.isLoaded)
        .animation(Motion.calm(Motion.gentle, reduce), value: isOnboarding)
        .page()
        // Reduce Motion: whatever would spring or slide settles with a short fade instead.
        .transaction { if reduce, $0.animation != nil { $0.animation = Motion.fade } }
        .modifier(StorageNotices())
    }
}

/// The launch screen's mark, in the same place, until the training is read.
private struct LaunchView: View {
    var body: some View { Image(.brandIcon).resizable().scaledToFit().frame(width: 120, height: 120).frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea().accessibilityLabel("BARBELL") }
}

/// Everything the person must know about their data, said once and in plain words.
private struct StorageNotices: ViewModifier {
    @Environment(AppStore.self) private var store
    @State private var showsOrigin = false
    func body(content: Content) -> some View {
        content
            .onChange(of: store.isLoaded) { _, loaded in showsOrigin = loaded && store.origin != .fresh && store.origin != .saved }
            .alert(title, isPresented: $showsOrigin) { Button("OK") {} } message: { Text(message) }
            .alert("Not saved", isPresented: Binding { store.saveFailure != nil } set: { if !$0 { store.saveFailure = nil } }) {
                Button("Try again") { store.retrySave() }
                Button("Not now", role: .cancel) {}
            } message: { Text("Your iPhone could not save the last change. It may be out of storage. Keep BARBELL open and try again.\n\n\(store.saveFailure ?? "")") }
    }
    private var title: String {
        switch store.origin { case .migrated: "Welcome to the new BARBELL"; case .recovered: "Training recovered"; default: "Your training could not be read" }
    }
    private var message: String {
        switch store.origin {
        case .migrated: "Your workouts, routines and settings moved over from the previous version."
        case .recovered: "The latest file was damaged, so BARBELL opened the copy saved just before it. Check your last workout."
        default: "The saved files are damaged. They are kept on this iPhone and nothing was deleted. If you have a backup, import it from Profile."
        }
    }
}

struct MainTabs: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) { HomeView() }
            Tab("Plan", systemImage: "calendar", value: AppTab.plan) { PlanView() }
            Tab("Workout", systemImage: "dumbbell.fill", value: AppTab.train) { TrainView() }
            Tab("Progress", systemImage: "chart.bar.fill", value: AppTab.progress) { ProgressTab() }
            Tab("Profile", systemImage: "person.fill", value: AppTab.profile) { ProfileView() }
        }
        .modifier(WorkoutBar())
        .fullScreenCover(isPresented: $store.isWorkoutOpen) { WorkoutView() }
        .sheet(item: $store.summary) { FinishSummaryView(summary: $0) }
    }
}

/// The running workout, always one tap away. It sits on the tab bar where the system has a place for it.
private struct WorkoutBar: ViewModifier {
    @Environment(AppStore.self) private var store
    func body(content: Content) -> some View {
        let shows = store.active != nil && !store.isWorkoutOpen
        if #available(iOS 26.1, *) { content.tabViewBottomAccessory(isEnabled: shows) { WorkoutBarContent() } }
        else {
            content.overlay(alignment: .bottom) {
                if shows { WorkoutBarContent().padding(.vertical, Space.xs).floating(Radius.large).padding(.horizontal, Space.m).padding(.bottom, 58).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
        }
    }
}
private struct WorkoutBarContent: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        if let a = store.active {
            Button { store.isWorkoutOpen = true } label: {
                HStack(spacing: Space.m) {
                    ProgressRing(value: a.units == 0 ? 0 : Double(a.doneUnits) / Double(a.units), line: 3).frame(width: 26, height: 26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(a.name).font(TextStyle.label.font).foregroundStyle(Palette.text).lineLimit(1)
                        Text(a.entries.indices.contains(a.cur) ? store.library.name(a.entries[a.cur].exercise) : "No exercises yet").font(TextStyle.caption.font).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    Spacer(minLength: Space.s)
                    SessionClock(active: a).font(.metric(16, .body)).foregroundStyle(Palette.yellow)
                    Image(systemName: "chevron.up").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true)
                }
                .padding(.horizontal, Space.l).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Opens the running workout").accessibilityIdentifier("workout-bar")
        }
    }
}

/// Rest left, or time trained. The system redraws the digits, so nothing else on screen updates.
struct SessionClock: View {
    let active: ActiveWorkout
    var body: some View {
        if active.backfill != nil { Text("Past workout") }
        else if let r = active.rest, r.endsAt > Date() { Text(timerInterval: r.startedAt...r.endsAt, countsDown: true) }
        else { Text(timerInterval: active.startDate...active.startDate.addingTimeInterval(12 * 3600), countsDown: false) }
    }
}
