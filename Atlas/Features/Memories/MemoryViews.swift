import SwiftUI
import SwiftData
import PhotosUI

/// Compact memory card used in strips.
struct MemoryCard: View {
    let memory: Memory
    var showsPhotos = true

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if showsPhotos, let first = memory.sortedMedia.first {
                    MediaImageView(asset: first)
                } else {
                    Palette.forest
                        .overlay(alignment: .topLeading) {
                            Image(systemName: "quote.opening").font(.title).foregroundStyle(.white.opacity(0.5)).padding(12)
                        }
                }
            }
            .frame(width: 150, height: 190)
            .clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                if memory.isFavorite {
                    Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.white)
                }
                Text(memory.title)
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(memory.isUndated ? "No date" : memory.day.shortText)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(10)
        }
        .frame(width: 150, height: 190)
        .clipShape(.rect(cornerRadius: Metrics.photoCorner, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memory: \(memory.title), \(memory.day.longText)")
        .accessibilityAddTraits(.isButton)
    }
}

/// A friend's memory: their words only.
struct SharedMemoryView: View {
    let memory: Memory
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        AtlasNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(memory.day.fullText)
                            .font(.atlas(.subheadline, .regular).italic()).foregroundStyle(Palette.textSecondary)
                        Text(memory.title)
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                        if let context = memory.contextTitle ?? memory.locationName {
                            Label(context, systemImage: "mappin.and.ellipse")
                                .font(.subheadline).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    if !memory.text.isEmpty {
                        Text(memory.text)
                            .font(.system(.title3, design: .serif))
                            .lineSpacing(5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .atlasPage()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

/// Create or edit a memory and attach photos with PhotosPicker.
struct MemoryEditorView: View {
    let trip: Trip
    let attachment: MemoryAttachment
    let existing: Memory?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var title = ""
    @State private var text = ""
    @State private var day = DayKey.today()
    @State private var isFavorite = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var newPhotos: [PhotoProcessing.Result] = []
    @State private var loaded = false
    @State private var isLoadingPhotos = false

    var body: some View {
        AtlasForm {
            if let attachedTo = attachedTitle {
                Section { Label(attachedTo, systemImage: "link").foregroundStyle(Palette.textSecondary) }
            }
            Section {
                TextField("Title", text: $title).font(.system(.title3, design: .serif))
                TextField("What do you want to remember?", text: $text, axis: .vertical).lineLimit(4...12)
            }
            Section {
                DayKeyPicker(title: "Date", day: $day)
                Toggle("Favorite", isOn: $isFavorite)
            }
            Section {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                    Label("Add Photos", systemImage: "photo.on.rectangle.angled")
                }
                if isLoadingPhotos { ProgressView() }
                if !newPhotos.isEmpty || !(existing?.media.isEmpty ?? true) {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(existing?.sortedMedia ?? []) { asset in
                                MediaImageView(asset: asset).frame(width: 70, height: 70).clipShape(.rect(cornerRadius: Metrics.tileCorner, style: .continuous))
                            }
                            ForEach(Array(newPhotos.enumerated()), id: \.offset) { _, photo in
                                if let image = UIImage(data: photo.jpeg) {
                                    Image(uiImage: image).resizable().scaledToFill().frame(width: 70, height: 70).clipShape(.rect(cornerRadius: Metrics.tileCorner, style: .continuous))
                                }
                            }
                        }
                    }
                }
            } footer: {
                Text(existing == nil ? "Photos stay on this device and are never shared with friends."
                     : "To delete a photo, open it and use the ••• menu. Photos stay on this device and are never shared with friends.")
            }
        }
        .navigationTitle(existing == nil ? "New Memory" : "Edit Memory")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty && text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear(perform: load)
        .onChange(of: pickerItems) { _, items in
            Task { await loadPhotos(items) }
        }
    }

    private var attachedTitle: String? {
        switch attachment {
        case .trip: nil
        case .journey(let id): trip.journeys.first { $0.id == id }.map { "Attached to \($0.title)" }
        case .stay(let id): trip.stays.first { $0.id == id }.map { "Attached to \($0.name)" }
        case .visit(let id): trip.visits.first { $0.id == id }.map { "Attached to \($0.name)" }
        case .dining(let id): trip.diningVisits.first { $0.id == id }.map { "Attached to \($0.name)" }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let existing {
            title = existing.title; text = existing.text; day = existing.isUndated ? trip.startDay : existing.day; isFavorite = existing.isFavorite
        } else {
            day = defaultDay
        }
    }

    private var defaultDay: DayKey {
        switch attachment {
        case .trip: trip.lifecycle(today: .today()) == .active ? .today() : trip.startDay
        case .journey(let id): trip.journeys.first { $0.id == id }?.departureDay ?? trip.startDay
        case .stay(let id): trip.stays.first { $0.id == id }?.checkInDay ?? trip.startDay
        case .visit(let id): trip.visits.first { $0.id == id }?.day ?? trip.startDay
        case .dining(let id): trip.diningVisits.first { $0.id == id }?.day ?? trip.startDay
        }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        isLoadingPhotos = true
        defer { isLoadingPhotos = false }
        var result: [PhotoProcessing.Result] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let photo = await PhotoProcessing.process(data) { result.append(photo) }
        }
        newPhotos = result
    }

    private func save() {
        let memory: Memory
        if let existing {
            memory = existing
        } else {
            memory = Memory(title: title, text: text, day: day)
            context.insert(memory)
            memory.trip = trip
            memory.attach(to: attachment.record, in: trip)
        }
        memory.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : title
        memory.text = text
        // Photos without a date stay unsorted until a day is chosen for them.
        if !memory.isUndated || day != trip.startDay { memory.day = day }
        memory.isFavorite = isFavorite
        for photo in newPhotos {
            let asset = MediaAsset(kind: .photo, imageData: photo.jpeg)
            asset.takenLocal = photo.stamp.takenLocal
            context.insert(asset)
            asset.memory = memory
        }
        trip.touch()
        try? context.save()
        dismiss()
    }
}
