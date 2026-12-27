import BarbellCore
import SwiftUI
import UniformTypeIdentifiers

struct ProfileView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [Route] = []
    @State private var editsProfile = false
    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Button { editsProfile = true } label: { ProfileHeader() }.accessibilityIdentifier("edit-profile")
                }
                .listRowBackground(Palette.surface)
                Section("Training") {
                    NavigationLink(value: Route.history) { Label("Workout history", systemImage: "clock.arrow.circlepath") }
                    NavigationLink(value: Route.bodyWeight) { Label("Body weight", systemImage: "scalemass") }
                    NavigationLink(value: Route.library) { Label("Exercises", systemImage: "list.bullet") }
                    NavigationLink(value: Route.equipment) { Label("Equipment", systemImage: "dumbbell") }
                    NavigationLink(value: Route.coach) { Label("Coach", systemImage: "sparkles") }
                }
                .listRowBackground(Palette.surface)
                WorkoutSettings().listRowBackground(Palette.surface)
                DisplaySettings().listRowBackground(Palette.surface)
                ReminderSettings().listRowBackground(Palette.surface)
                DataSettings().listRowBackground(Palette.surface)
                Section("About") {
                    ForEach(LegalPage.allCases) { p in NavigationLink(value: Route.legal(p)) { Text(p.title) } }
                    Link("Help and feedback", destination: Links.help).foregroundStyle(Palette.text).accessibilityIdentifier("help")
                    Link("Source code", destination: Links.source).foregroundStyle(Palette.text).accessibilityIdentifier("source")
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
                .listRowBackground(Palette.surface)
            }
            .font(TextStyle.body.font).scrollContentBackground(.hidden).page().navigationTitle("Profile").modifier(Routes())
            .sheet(isPresented: $editsProfile) { ProfileEditor() }
        }
    }
}
private struct ProfileHeader: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        let p = store.state.personalization
        HStack(spacing: Space.l) {
            Text(p.displayName.first.map { String($0).uppercased() } ?? "B").font(.metric(26, .title)).foregroundStyle(Palette.ink).frame(width: 60, height: 60).background(Palette.yellow, in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.displayName.isEmpty ? "Your profile" : p.displayName).style(.heading)
                Text([p.goals.first, p.experience, p.daysPerWeek.map { "\($0)× a week" }].compactMap { $0 }.joined(separator: " · ")).style(.callout, Palette.muted)
            }
            Spacer(minLength: 0); Text("Edit").style(.callout, Palette.yellow)
        }
    }
}
private struct ProfileEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var p = Profile()
    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Name") { TextField("Your name", text: $p.displayName).textContentType(.givenName).accessibilityIdentifier("profile-name") }
                Section("Goals, in order of priority") { ForEach(Copy.goals) { g in let i = p.goals.firstIndex(of: g.id); Button { p.toggle(goal: g.id) } label: { HStack { Text(g.title).foregroundStyle(Palette.text); Spacer(); if let i { Text("\(i + 1)").font(.metric(15, .body)).foregroundStyle(Palette.yellow) } } }.disabled(i == nil && p.goals.count >= PlanChoices.maxGoals).accessibilityAddTraits(i == nil ? [] : .isSelected) } }
                Section { Picker("Experience", selection: $p.experience) { Text("Not set").tag(String?.none); ForEach(PlanChoices.levels, id: \.self) { Text($0).tag(String?.some($0)) } } }
                Section("Work around") { ForEach(Copy.limits) { l in Toggle(l.title, isOn: Binding { p.limits.contains(l.id) } set: { on in p.limits.removeAll { $0 == l.id }; if on { p.limits.append(l.id) } }) } }
                Section { NumberField(label: "Height", unit: "cm", value: $p.heightCm, range: 90...260).listRowInsets(EdgeInsets()) } footer: { Text("Changing these does not change your current plan. Build a new plan to use them.") }
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden).page().navigationTitle("Your profile").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { p.displayName = Onboarding.clean(name: p.displayName); store.update { $0.personalization = p }; dismiss() }.accessibilityIdentifier("save-profile") }
            }
            .onAppear { p = store.state.personalization }
        }
    }
}

private struct WorkoutSettings: View {
    @Environment(AppStore.self) private var store
    @State private var asksForAlerts = false
    var body: some View {
        let s = store.state
        Section {
            Stepper(value: store.setting(\.restSec), in: 0...600, step: 15) { LabeledContent("Rest between sets", value: s.restSec == 0 ? "Off" : Format.clock(s.restSec)) }
            Stepper(value: store.setting(\.restPauseSec), in: 5...60, step: 5) { LabeledContent("Rest-pause", value: "\(Int(s.restPauseSec)) s") }
            Picker("Rate effort", selection: store.setting(\.effort)) { Text("Off").tag(String?.none); Text("Reps left (RIR)").tag(String?.some("rir")); Text("Effort (RPE)").tag(String?.some("rpe")) }
            Toggle("Rest alerts when away", isOn: Binding { asksForAlerts } set: { on in if on { Task { asksForAlerts = await store.alerts.isUndecided() ? store.alerts.ask() : store.alerts.isAllowed(); if !asksForAlerts { openSettings() } } } else { openSettings() } })
            Toggle("Show on Lock Screen", isOn: store.setting(\.liveActivity)).onChange(of: s.liveActivity) { if let a = store.active { store.setActive(a) } }
            Toggle("Ask body weight before training", isOn: store.setting(\.weighIn))
            Toggle("Keep screen on", isOn: store.setting(\.keepAwake))
            Toggle("Haptics", isOn: store.setting(\.haptics)); Toggle("Sounds", isOn: store.setting(\.sound))
        } header: { Text("During a workout") }
        .task { asksForAlerts = await store.alerts.isAllowed() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in Task { asksForAlerts = await store.alerts.isAllowed() } }
    }
}
func openSettings() { if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) } }

private struct DisplaySettings: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        Section("Units and display") {
            Picker("Weight unit", selection: Binding { store.state.unit } set: { store.setUnit($0) }) { Text("Kilograms").tag("kg"); Text("Pounds").tag("lb") }.accessibilityIdentifier("unit")
            Picker("Week starts on", selection: store.setting(\.weekStart)) { ForEach([1, 0, 6], id: \.self) { Text(Day.names[$0]).tag($0) } }
            Picker("Body diagram", selection: store.setting(\.body)) { Text("Male").tag("male"); Text("Female").tag("female") }
            Picker("Weight decimals", selection: store.setting(\.wdec)) { Text("0").tag(0); Text("1").tag(1); Text("2").tag(2) }
        }
    }
}
private struct ReminderSettings: View {
    @Environment(AppStore.self) private var store
    @State private var isDenied = false
    var body: some View {
        Section {
            Toggle("Remind me on training days", isOn: Binding { store.state.reminder.on } set: { on in Task { await set(on) } })
            if store.state.reminder.on {
                DatePicker("At", selection: Binding { time } set: { d in let c = Calendar.current.dateComponents([.hour, .minute], from: d); store.update { $0.reminder.time = String(format: "%02d:%02d", c.hour ?? 8, c.minute ?? 0) }; Task { await store.alerts.syncReminders(store.state) } }, displayedComponents: .hourAndMinute)
            }
        } header: { Text("Reminders") } footer: { if isDenied { Text("Notifications are off for BARBELL. Turn them on in Settings.") } }
    }
    private var time: Date { let p = store.state.reminder.time.split(separator: ":").compactMap { Int($0) }; return Calendar.current.date(bySettingHour: p.first ?? 8, minute: p.count > 1 ? p[1] : 0, second: 0, of: Date()) ?? Date() }
    private func set(_ on: Bool) async {
        if on { let ok = await store.alerts.isUndecided() ? store.alerts.ask() : store.alerts.isAllowed(); guard ok else { isDenied = true; openSettings(); return } }
        isDenied = false; store.update { $0.reminder.on = on; $0.reminder.tz = TimeZone.current.identifier }; await store.alerts.syncReminders(store.state)
    }
}

struct BackupFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
private struct DataSettings: View {
    @Environment(AppStore.self) private var store
    @State private var export: BackupFile?
    @State private var isImporting = false
    @State private var backup: Snapshot?
    @State private var history: ImportedHistory?
    @State private var message: String?
    @State private var erases = false

    var body: some View {
        Section {
            Button("Export a backup") { do { export = BackupFile(data: try store.snapshotData()) } catch { message = error.localizedDescription } }.accessibilityIdentifier("export")
            Button("Import a backup or CSV") { isImporting = true }.accessibilityIdentifier("import")
            Button("Reset everything", role: .destructive) { erases = true }.accessibilityIdentifier("reset")
        } header: { Text("Your data") } footer: { Text("Everything stays on this iPhone. A backup is the only way to move it to another phone without an iPhone backup. CSV files from Strong, Hevy and FitNotes work too.") }
        .fileExporter(isPresented: Binding { export != nil } set: { if !$0 { export = nil } }, document: export, contentType: .json, defaultFilename: Backup.fileName()) { r in if case .failure(let e) = r { message = e.localizedDescription } }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json, .commaSeparatedText, .plainText]) { r in
            do { try read(r.get()) } catch { message = error.localizedDescription }
        }
        .confirmationDialog("Replace everything with this backup?", isPresented: Binding { backup != nil } set: { if !$0 { backup = nil } }, titleVisibility: .visible, presenting: backup) { b in
            Button("Replace", role: .destructive) { Task { do { try await store.replace(with: b, keepingCopy: "import"); message = "Your backup is in place." } catch { message = error.localizedDescription } } }
        } message: { b in Text("\(b.state.workouts.count) workouts and \(b.state.routines.count) routines. A copy of what is here now stays on this iPhone.") }
        .confirmationDialog("Add this history?", isPresented: Binding { history != nil } set: { if !$0 { history = nil } }, titleVisibility: .visible, presenting: history) { h in
            Button("Add") { add(h) }
        } message: { h in Text(summary(h)) }
        .alert("Your data", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) { Button("OK") {} } message: { Text(message ?? "") }
        .alert("Reset everything?", isPresented: $erases) {
            Button("Erase", role: .destructive) { Task { do { try await store.eraseEverything() } catch { message = error.localizedDescription } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your profile, plan, \(store.state.workouts.count) workouts and settings are erased from this iPhone, including recovery copies. This cannot be undone. Export a backup first if you want to keep them.") }
    }
    private func read(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size < 60_000_000 else { throw BackupError(message: "This file is too large to be a BARBELL backup.") }
        let data = try Data(contentsOf: url)
        let first = data.first { !$0.isASCIISpace }
        if first == UInt8(ascii: "{") || first == UInt8(ascii: "[") { backup = try Backup.read(data) }
        else {
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { throw BackupError(message: "This file is not text BARBELL can read.") }
            history = try CSVImport.read(text, unit: store.state.unit)
        }
    }
    private func summary(_ h: ImportedHistory) -> String {
        if h.workouts.isEmpty { return "\(h.bodyweight.count) weigh-ins, \(h.from ?? "") to \(h.to ?? "")." }
        return ["\(h.workouts.count) workouts with \(h.sets) sets" + (h.source.map { " from \($0)" } ?? "") + ", \(h.from ?? "") to \(h.to ?? "").",
                h.customEx.isEmpty ? nil : "\(h.customEx.count) exercises are not in the library and are added as your own.", h.converted ? "Weights are converted to \(store.state.unit)." : nil,
                h.skipped > 0 ? "\(h.skipped) rows could not be read." : nil, "Days you already logged are left as they are."].compactMap { $0 }.joined(separator: " ")
    }
    private func add(_ h: ImportedHistory) {
        var result = (added: 0, skipped: 0)
        store.update { result = $0.merge(h) }
        message = "\(result.added) added." + (result.skipped > 0 ? " \(result.skipped) were already here." : "")
    }
}
private extension UInt8 { var isASCIISpace: Bool { self == 32 || (9...13).contains(self) || self == 0xEF || self == 0xBB || self == 0xBF } }

extension AppStore {
    func setting<T>(_ key: WritableKeyPath<AppState, T>) -> Binding<T> { Binding { self.state[keyPath: key] } set: { v in self.update { $0[keyPath: key] = v } } }
}

/// What the person can train with. It filters the library and the swap suggestions.
struct EquipmentView: View {
    @Environment(AppStore.self) private var store
    @State private var naming: EquipmentProfile?
    @State private var name = ""
    var body: some View {
        let s = store.state
        List {
            Section { Toggle("Only show exercises I can do", isOn: store.setting(\.equipFilterOn)).disabled(s.equipProfiles.isEmpty) } footer: { Text("Applies to the library, swaps and the coach.") }.listRowBackground(Palette.surface)
            Section("Places") {
                ForEach(s.equipProfiles) { p in
                    NavigationLink { EquipmentEditor(id: p.id) } label: { HStack { VStack(alignment: .leading, spacing: 0) { Text(p.name).style(.headline); Text("\(p.equipment.count) kinds of equipment").style(.callout, Palette.muted) }; Spacer(); if p.id == s.activeEquipId { Image(systemName: "checkmark").foregroundStyle(Palette.yellow).accessibilityLabel("In use") } } }
                        .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { store.update { s in s.equipProfiles.removeAll { $0.id == p.id }; if s.activeEquipId == p.id { s.activeEquipId = s.equipProfiles.first?.id; if s.equipProfiles.isEmpty { s.equipFilterOn = false } } } } }
                        .swipeActions(edge: .leading) { Button("Use", systemImage: "checkmark") { store.update { $0.activeEquipId = p.id } }.tint(Palette.yellowDeep) }
                }
                Button("Add a place") { store.update { s in let p = EquipmentProfile(name: "New place", equipment: ["body weight"]); s.equipProfiles.append(p); if s.activeEquipId == nil { s.activeEquipId = p.id } } }
            }
            .listRowBackground(Palette.surface)
        }
        .scrollContentBackground(.hidden).page().navigationTitle("Equipment").navigationBarTitleDisplayMode(.inline)
    }
}
private struct EquipmentEditor: View {
    @Environment(AppStore.self) private var store
    let id: String
    var body: some View {
        if let i = store.state.equipProfiles.firstIndex(where: { $0.id == id }) {
            let p = store.state.equipProfiles[i]
            List {
                Section { TextField("Name", text: Binding { p.name } set: { v in store.update { $0.equipProfiles[i].name = String(v.prefix(40)) } }); if store.state.activeEquipId != id { Button("Use this place") { store.update { $0.activeEquipId = id } } } }.listRowBackground(Palette.surface)
                Section { ForEach(ExerciseLibrary.equipment, id: \.self) { e in Toggle(Format.title(e), isOn: Binding { p.equipment.contains(e) } set: { on in store.update { s in s.equipProfiles[i].equipment.removeAll { $0 == e }; if on { s.equipProfiles[i].equipment.append(e) } } }) } }.listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden).page().navigationTitle(p.name).navigationBarTitleDisplayMode(.inline)
        }
    }
}
