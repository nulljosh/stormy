import SwiftUI

struct Sidebar: View {
    @Environment(Store.self) private var store
    @Binding var column: NavigationSplitViewColumn
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var searching = false
    @State private var comparing = false
    @ObservedObject private var pro = ProStore.shared

    var body: some View {
        List(selection: pick) {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Section {
                    Button { Task { await store.useHere(); column = .detail } } label: {
                        Label("Use My Location", systemImage: "location.fill")
                    }
                }
                Section("Cities") {
                    ForEach(store.places) { p in
                        PlaceRow(place: p).tag(p.id)
                            .contextMenu { Button("Remove", role: .destructive) { store.remove(p) } }
                    }
                    .onDelete { i in i.map { store.places[$0] }.forEach(store.remove) }
                    if store.places.count > 1 {
                        Button { Task { if await pro.allows() { comparing = true } } } label: {
                            Label("Compare cities", systemImage: pro.isPro ? "rectangle.split.3x1" : "lock")
                        }
                    }
                }
                if ProStore.canSell {
                    Section { ProRow() } header: { Text("Stormy Pro") } footer: { ProFooter() }
                }
            } else if query.trimmingCharacters(in: .whitespaces).count < 2 {
                Text("Type at least two letters.").foregroundStyle(.secondary)
            } else if results.isEmpty {
                if searching { ProgressView() } else { ContentUnavailableView.search(text: query) }
            } else {
                ForEach(results) { r in
                    Button { store.add(r); query = ""; column = .detail } label: {
                        VStack(alignment: .leading) {
                            Text(r.name).foregroundStyle(.primary)
                            Text(r.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .onChange(of: store.selectedID) { _, id in if id != nil { column = .detail } }
        .navigationTitle("Stormy")
        .sheet(isPresented: $comparing) { CompareCities() }
        .searchable(text: $query, prompt: "Search for a city")
        .task(id: query) {
            let q = query.trimmingCharacters(in: .whitespaces)
            guard q.count >= 2 else { results = []; searching = false; return }
            searching = true
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let found = (try? await API.search(q)) ?? []
            guard !Task.isCancelled else { return }   // more was typed: the newer search owns the list
            results = found; searching = false
        }
    }
}

extension Sidebar {
    /// The list may pick a city but never clear one: closing the search results sent nil and lost the city just added.
    private var pick: Binding<String?> {
        Binding { store.selectedID } set: { if let id = $0 { store.selectedID = id } }
    }
}

struct PlaceRow: View {
    @Environment(Store.self) private var store
    let place: Place
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(place.name)
                if !place.detail.isEmpty { Text(place.detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if let f = store.forecasts[place.id] {
                Image(systemName: Sky.symbol(f.current.weather_code, day: f.isDay)).symbolRenderingMode(.multicolor)
                Text(store.temp(f.current.temperature_2m)).monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
