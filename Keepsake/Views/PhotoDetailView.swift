import SwiftUI
import MapKit

struct PhotoDetailView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @State private var image: UIImage?
    @State private var newLabel = ""

    var body: some View {
        List {
            Section {
                ZStack {
                    if let image { Image(uiImage: image).resizable().scaledToFit() } else { ProgressView() }
                }
                .frame(maxWidth: .infinity, minHeight: 240)
                .listRowInsets(EdgeInsets())
            }
            if let record = model.records[id] {
                if let coordinate = record.coordinate {
                    Section("Location") {
                        let region = MapCameraPosition.region(
                            MKCoordinateRegion(
                                center: coordinate.clCoordinate,
                                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
                            )
                        )
                        Map(initialPosition: region) {
                            Marker("Photo location", coordinate: coordinate.clCoordinate)
                        }
                        .frame(height: 200)
                        .clipShape(.rect(cornerRadius: 12))
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .allowsHitTesting(false)
                    }
                }
                Section("Your labels") {
                    ForEach(record.personalLabels, id: \.self) { Text($0) }
                        .onDelete { offsets in
                            var labels = record.personalLabels
                            labels.remove(atOffsets: offsets)
                            model.setPersonalLabels(labels, for: id)
                        }
                    TextField("Add a name or place, like Sam", text: $newLabel)
                        .submitLabel(.done)
                        .onSubmit { add(to: record) }
                }
                Section {
                    ForEach(record.labels.prefix(8), id: \.name) { label in
                        LabeledContent(label.name.capitalized, value: label.confidence, format: .percent.precision(.fractionLength(0)))
                    }
                    if !record.text.isEmpty { LabeledContent("Text", value: record.text) }
                } header: {
                    Text("What this phone sees")
                }
            }
        }
        .navigationTitle(model.records[id]?.date?.formatted(date: .abbreviated, time: .omitted) ?? "Photo")
        .navigationBarTitleDisplayMode(.inline)
        .task { image = await PhotoLibrary.image(for: id, side: 1400) }
    }

    private func add(to record: PhotoRecord) {
        let label = newLabel.trimmingCharacters(in: .whitespaces)
        newLabel = ""
        guard !label.isEmpty, !record.personalLabels.contains(label) else { return }
        model.setPersonalLabels(record.personalLabels + [label], for: id)
    }
}
