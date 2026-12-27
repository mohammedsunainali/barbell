import BarbellCore
import SwiftUI

nonisolated struct LibraryFilter: Hashable {
    var bodyPart: String?, equipment: String?, favourites = false, mine = false
    var isActive: Bool { bodyPart != nil || equipment != nil || favourites || mine }
    var summary: String { [favourites ? "Favourites" : nil, mine ? "Your own" : nil, bodyPart.map(Format.title), equipment.map(Format.title)].compactMap { $0 }.joined(separator: " · ") }
}

/// The searchable list used by the library and by every "choose an exercise" screen.
struct ExerciseList<Row: View>: View {
    @Environment(AppStore.self) private var store
    @Binding var query: String
    @Binding var filter: LibraryFilter
    let create: () -> Void
    @ViewBuilder let row: (Exercise) -> Row
    @State private var results: [Exercise]?

    private struct Request: Equatable { let query: String, filter: LibraryFilter, custom: [Exercise], favourites: [String], kit: EquipmentProfile? }

    var body: some View {
        let kit = store.state.activeEquipment
        List {
            if let results, !results.isEmpty {
                Section { ForEach(results) { row($0).listRowBackground(Palette.black).listRowSeparatorTint(Palette.border) } } header: {
                    HStack {
                        Text("\(results.count) exercises").style(.caption, Palette.muted)
                        Spacer()
                        if let kit { Label(kit.name, systemImage: "line.3.horizontal.decrease").style(.caption, Palette.yellow).lineLimit(1) }
                    }
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).scrollDismissesKeyboard(.immediately).page()
        .overlay {
            if results?.isEmpty == true {
                EmptyMessage(title: "No exercise found", text: "Try another word, clear the filters, or add your own.", symbol: "magnifyingglass") {
                    if filter.isActive { Button("Clear filters") { filter = LibraryFilter() }.buttonStyle(.secondaryCompact) }
                    Button("Add your own exercise", action: create).buttonStyle(.primaryCompact)
                }
            }
        }
        .task(id: Request(query: query, filter: filter, custom: store.state.customEx, favourites: store.state.favEx, kit: kit)) {
            let lib = store.library, state = store.state, q = query, f = filter
            let found = await Task.detached(priority: .userInitiated) { () -> [Exercise] in
                let fav = Set(state.favEx)
                return lib.search(q).filter { e in
                    (f.bodyPart == nil || e.bp == f.bodyPart) && (f.equipment == nil || e.eq == f.equipment) && (!f.favourites || fav.contains(e.id)) && (!f.mine || e.isCustom) && state.available(e)
                }
            }.value
            if !Task.isCancelled { results = found }
        }
    }
}

struct FilterMenu: View {
    @Binding var filter: LibraryFilter
    var body: some View {
        Menu {
            Toggle("Favourites", systemImage: "star", isOn: $filter.favourites)
            Toggle("Your own", systemImage: "person", isOn: $filter.mine)
            Picker("Body part", systemImage: "figure.arms.open", selection: $filter.bodyPart) {
                Text("Any").tag(String?.none)
                ForEach(ExerciseLibrary.bodyParts, id: \.self) { Text(Format.title($0)).tag(String?.some($0)) }
            }
            .pickerStyle(.menu)
            Picker("Equipment", systemImage: "dumbbell", selection: $filter.equipment) {
                Text("Any").tag(String?.none)
                ForEach(ExerciseLibrary.equipment, id: \.self) { Text(Format.title($0)).tag(String?.some($0)) }
            }
            .pickerStyle(.menu)
            if filter.isActive { Button("Clear filters", systemImage: "xmark", role: .destructive) { filter = LibraryFilter() } }
        } label: {
            Label("Filter", systemImage: filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityValue(filter.summary)
    }
}

struct ExerciseRow: View {
    let exercise: Exercise, figure: String
    var isFavourite = false, note: String?
    var body: some View {
        HStack(spacing: Space.m) {
            ExerciseThumb(exercise: exercise, figure: figure)
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name).style(.headline).lineLimit(2)
                Text(note ?? [exercise.primaryMuscles.first?.name ?? Format.title(exercise.bp), Format.title(exercise.eq)].filter { !$0.isEmpty }.joined(separator: " · ")).style(.callout, Palette.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            if isFavourite { Image(systemName: "star.fill").font(.caption).foregroundStyle(Palette.yellow).accessibilityLabel("Favourite") }
        }
        .padding(.vertical, Space.xs).contentShape(.rect)
    }
}

/// Choosing an exercise, for a workout, a routine or a preference.
struct ExercisePicker: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    /// Shown first when swapping: the same muscles, so most people never have to search.
    var similarTo: String?
    var excluding: Set<String> = []
    let onPick: (String) -> Void
    @State private var query = ""
    @State private var filter = LibraryFilter()
    @State private var isCreating = false
    @State private var showsAll = false
    @State private var suggestions: [Exercise] = []

    var body: some View {
        NavigationStack {
            Group {
                if query.isEmpty, !filter.isActive, !showsAll, !suggestions.isEmpty {
                    List {
                        Section { ForEach(suggestions) { e in pickRow(e) } } header: { Text(similarTo == nil ? "Recent" : "Similar exercises").style(.caption, Palette.muted).textCase(nil) }
                            .listRowBackground(Palette.black).listRowSeparatorTint(Palette.border)
                        Button("Show all exercises") { showsAll = true }.style(.headline, Palette.yellow).listRowBackground(Palette.black).frame(minHeight: 44)
                    }
                    .listStyle(.plain).scrollContentBackground(.hidden).page()
                } else { ExerciseList(query: $query, filter: $filter, create: { isCreating = true }) { pickRow($0) } }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, muscle or equipment").autocorrectionDisabled()
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { FilterMenu(filter: $filter) }
            }
            .sheet(isPresented: $isCreating) { CustomExerciseEditor(name: query) { pick($0) } }
            .task { suggestions = suggested() }
        }
        .presentationDragIndicator(.visible)
    }
    private func pickRow(_ e: Exercise) -> some View {
        Button { pick(e.id) } label: { ExerciseRow(exercise: e, figure: store.state.body, isFavourite: store.state.favEx.contains(e.id)) }
            .buttonStyle(.plain).disabled(excluding.contains(e.id)).opacity(excluding.contains(e.id) ? 0.4 : 1).accessibilityIdentifier("pick-\(e.id)")
    }
    private func pick(_ id: String) { onPick(id); dismiss() }
    private func suggested() -> [Exercise] {
        if let similarTo { return store.library.similar(to: similarTo, in: store.state).filter { !excluding.contains($0.id) } }
        var seen = Set<String>(), out: [Exercise] = []
        for w in store.state.workouts.reversed().prefix(12) { for e in w.entries where seen.insert(e.exercise).inserted { if let x = store.library[e.exercise] { out.append(x) } } }
        return Array(out.prefix(12))
    }
}
