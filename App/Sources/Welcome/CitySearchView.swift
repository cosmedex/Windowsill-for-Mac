import SwiftUI
import WindowsillCore

/// Type a city, pick from Open-Meteo's results. Only the city name typed here is sent.
struct CitySearchView: View {
    let model: AppModel
    var onChoose: ((Place) -> Void)?

    @State private var query = ""
    @State private var results: [Place] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("City", text: $query, prompt: Text("Search for a city"))
                .textFieldStyle(.roundedBorder)
                .onChange(of: query) { _, newValue in scheduleSearch(newValue) }
                .onSubmit { scheduleSearch(query, delay: .zero) }

            if isSearching && results.isEmpty {
                Text("Searching…").font(.callout).foregroundStyle(.secondary)
            } else if !results.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(results) { place in
                        Button {
                            choose(place)
                        } label: {
                            HStack {
                                Text(place.name)
                                if !place.detail.isEmpty {
                                    Text(place.detail).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if query.count >= 2 && !isSearching {
                Text("No matching places").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func scheduleSearch(_ text: String, delay: Duration = .milliseconds(350)) {
        searchTask?.cancel()
        guard text.trimmingCharacters(in: .whitespaces).count >= 2 else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        searchTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let found = await model.searchCities(text)
            guard !Task.isCancelled else { return }
            results = found
            isSearching = false
        }
    }

    private func choose(_ place: Place) {
        model.choose(place: place)
        query = ""
        results = []
        onChoose?(place)
    }
}
