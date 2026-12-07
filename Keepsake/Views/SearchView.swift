import SwiftUI

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var voice = VoiceInput()

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Group {
                if model.access == .denied { denied } else { content }
            }
            .navigationTitle("Keepsake")
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "When did I last see a dog?")
            .toolbar {
                Button(voice.isListening ? "Stop listening" : "Search by voice",
                       systemImage: voice.isListening ? "waveform.circle.fill" : "mic") {
                    Task { await voice.toggle { model.query = $0 } }
                }
                .disabled(model.access != .granted)
            }
            .navigationDestination(for: String.self) { PhotoDetailView(id: $0) }
            .alert("Keepsake", isPresented: Binding(
                get: { model.problem != nil || voice.problem != nil },
                set: { if !$0 { model.problem = nil; voice.problem = nil } }
            )) {} message: { Text(model.problem ?? voice.problem ?? "") }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.remaining > 0 {
                    ProgressView().frame(maxWidth: .infinity)
                    Text("Reading \(model.remaining) photos on this phone")
                        .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
                if model.parsed.isEmpty {
                    if model.records.isEmpty && model.remaining == 0 && model.access == .granted {
                        ContentUnavailableView("No photos yet", systemImage: "photo.on.rectangle",
                                               description: Text("Photos you take will show up here."))
                    } else {
                        Label("Your photos are searched on this phone and never uploaded.", systemImage: "lock.fill")
                            .font(.footnote).foregroundStyle(.secondary)
                        grid(model.recent.map { ($0, nil) })
                    }
                } else if model.results.isEmpty {
                    ContentUnavailableView.search(text: model.query)
                } else {
                    answer
                    grid(model.results.map { ($0.record, $0.reasons.first) })
                }
            }
            .padding(.horizontal)
        }
        .refreshable { await model.refresh() }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder private var answer: some View {
        if model.parsed.wantsLatest, let date = model.results.first?.record.date {
            VStack(alignment: .leading, spacing: 2) {
                Text(date, format: .dateTime.weekday(.wide).month(.wide).day().year()).font(.title2.bold())
                Text("The newest photo that matches").font(.subheadline).foregroundStyle(.secondary)
            }
        } else {
            Text("^[\(model.results.count) photo](inflect: true)").font(.headline)
        }
    }

    private func grid(_ items: [(record: PhotoRecord, reason: String?)]) -> some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(items, id: \.record.id) { item in
                NavigationLink(value: item.record.id) {
                    VStack(alignment: .leading, spacing: 4) {
                        Thumbnail(id: item.record.id)
                        if let reason = item.reason {
                            Text(reason).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.reason ?? "Photo, " + item.record.labels.prefix(3).map(\.name).joined(separator: ", "))
            }
        }
    }

    private var denied: some View {
        ContentUnavailableView {
            Label("Keepsake can't see your photos", systemImage: "lock")
        } description: {
            Text("Allow photo access to search them. They stay on this phone.")
        } actions: {
            Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
        }
    }
}

struct Thumbnail: View {
    let id: String
    @State private var image: UIImage?

    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(1, contentMode: .fit)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipShape(.rect(cornerRadius: 14))
            .contentShape(.rect(cornerRadius: 14))
            .task(id: id) { image = await PhotoLibrary.image(for: id, side: 500, fill: true) }
    }
}
