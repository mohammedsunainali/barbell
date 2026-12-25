import BarbellCore
import SwiftUI

struct LibraryView: View {
    @Environment(AppStore.self) private var store
    @State private var query = ""
    @State private var filter = LibraryFilter()
    @State private var isCreating = false
    var body: some View {
        ExerciseList(query: $query, filter: $filter, create: { isCreating = true }) { e in
            NavigationLink(value: Route.exercise(e.id)) { ExerciseRow(exercise: e, figure: store.state.body, isFavourite: store.state.favEx.contains(e.id)) }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, muscle or equipment").autocorrectionDisabled()
        .navigationTitle("Exercises").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { FilterMenu(filter: $filter) }
            ToolbarItem(placement: .primaryAction) { Button("Add your own exercise", systemImage: "plus") { isCreating = true } }
        }
        .sheet(isPresented: $isCreating) { CustomExerciseEditor(name: query) { _ in } }
    }
}

/// Every pushed screen. One list, so each tab can open the same places.
enum Route: Hashable { case exercise(String), library, routine(String), workout(String), history, records, muscles, equipment, bodyWeight, coach, legal(LegalPage) }

struct Routes: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: Route.self) { r in
            switch r {
            case .exercise(let id): ExerciseDetailView(id: id)
            case .library: LibraryView()
            case .routine(let id): RoutineEditor(id: id)
            case .workout(let id): WorkoutDetailView(id: id)
            case .history: HistoryView()
            case .records: RecordsView()
            case .muscles: MusclesView()
            case .equipment: EquipmentView()
            case .bodyWeight: BodyWeightView()
            case .coach: CoachView()
            case .legal(let page): LegalView(page: page)
            }
        }
    }
}

struct CustomExerciseEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var existing: Exercise?
    var name = ""
    let onSave: (String) -> Void
    @State private var draft = Exercise(id: "", n: "", bp: "chest", eq: "barbell")
    @State private var main: Set<Muscle> = []
    @State private var also: Set<Muscle> = []
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section { TextField("Exercise name", text: $draft.n).textInputAutocapitalization(.words) } footer: { if let error { Text(error).foregroundStyle(Palette.error) } }
                Section {
                    Picker("Body part", selection: $draft.bp) { ForEach(ExerciseLibrary.bodyParts, id: \.self) { Text(Format.title($0)).tag($0) } }
                    Picker("Equipment", selection: $draft.eq) { ForEach(ExerciseLibrary.equipment, id: \.self) { Text(Format.title($0)).tag($0) } }
                } footer: { if draft.bp == "cardio" { Text("Cardio is logged as time and speed instead of weight and reps.") } }
                if draft.bp != "cardio" {
                    Section {
                        NavigationLink { MuscleChoice(title: "Main muscles", chosen: $main, taken: []) } label: { LabeledContent("Main muscles", value: main.isEmpty ? "From the body part" : names(main)) }
                        NavigationLink { MuscleChoice(title: "Also working", chosen: $also, taken: main) } label: { LabeledContent("Also working", value: also.isEmpty ? "None" : names(also)) }
                    }
                }
                Section("Notes") { TextField("Setup, cues, anything to remember", text: Binding { draft.desc ?? "" } set: { draft.desc = $0 }, axis: .vertical).lineLimit(3...8) }
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden).page()
            .navigationTitle(existing == nil ? "New exercise" : "Edit exercise").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(draft.n.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .onAppear {
                if let existing { draft = existing; main = Set(existing.primaryMuscles); also = Set(existing.secondaryMuscles) }
                else if draft.n.isEmpty { draft.n = name.trimmingCharacters(in: .whitespaces) }
            }
        }
    }
    private func names(_ m: Set<Muscle>) -> String { Muscle.allCases.filter(m.contains).map(\.name).joined(separator: ", ") }
    private func save() {
        let n = String(draft.n.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(80))
        if let twin = store.library.all.first(where: { $0.id != existing?.id && $0.n.compare(n, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) { error = "\(twin.name) already exists."; return }
        var e = draft
        e.n = n; e.custom = true; e.desc = String((e.desc ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        let first = Muscle.allCases.filter(main.contains).map(\.rawValue), second = Muscle.allCases.filter { also.contains($0) && !main.contains($0) }.map(\.rawValue)
        e.primaries = e.isCardio ? ["cardiovascular system"] : first; e.secondaries = e.isCardio ? [] : second
        e.muscleGroups = (e.primaries ?? []) + (e.secondaries ?? []); e.sm = e.secondaries ?? []
        if e.primaries?.contains(e.tg) != true { e.tg = e.primaries?.first ?? "" }
        if existing == nil { e.id = "c" + newID() }
        store.update { s in if let i = s.customEx.firstIndex(where: { $0.id == e.id }) { s.customEx[i] = e } else { s.customEx.append(e) } }
        store.feedback.play(.commit)
        dismiss(); onSave(e.id)
    }
}
private struct MuscleChoice: View {
    let title: LocalizedStringKey
    @Binding var chosen: Set<Muscle>
    let taken: Set<Muscle>
    var body: some View {
        List(Muscle.allCases.filter { !taken.contains($0) }) { m in
            Button { chosen.formSymmetricDifference([m]) } label: {
                HStack { Text(m.name).foregroundStyle(Palette.text); Spacer(); if chosen.contains(m) { Image(systemName: "checkmark").foregroundStyle(Palette.yellow) } }
            }
            .accessibilityAddTraits(chosen.contains(m) ? .isSelected : []).listRowBackground(Palette.surface)
        }
        .scrollContentBackground(.hidden).page().navigationTitle(title)
    }
}

extension AppStore {
    /// False while the exercise is part of the running workout.
    func deleteCustomExercise(_ id: String) -> Bool {
        guard active?.entries.contains(where: { $0.exercise == id }) != true, let ex = library[id], ex.isCustom else { return false }
        update { $0.removeCustomExercise(ex) }
        return true
    }
}
