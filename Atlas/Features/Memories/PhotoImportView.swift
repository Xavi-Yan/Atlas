import PhotosUI
import SwiftUI

/// Adds many photos to a trip at once. Atlas suggests where each belongs; nothing is saved until the traveler agrees.
struct PhotoImportView: View {
    let trip: Trip

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var picked: [PhotosPickerItem] = []
    @State private var photos: [DraftPhoto] = []
    @State private var isReading = false
    @State private var progress = 0
    @State private var skipped = 0
    @State private var unreadable = 0

    static let limit = 50

    private struct Group: Identifiable {
        let spot: PhotoSpot
        let photos: [DraftPhoto]
        var id: PhotoSpot { spot }
    }

    private var groups: [Group] {
        Dictionary(grouping: photos, by: \.spot).map { spot, photos in
            Group(spot: spot, photos: photos.sorted { ($0.stamp.takenLocal ?? "9") < ($1.stamp.takenLocal ?? "9") })
        }
        .sorted { a, b in
            func key(_ g: Group) -> (String, String) { (g.spot.day?.string ?? "9", g.photos.first?.stamp.takenLocal ?? "9") }
            return key(a) < key(b)
        }
    }

    private var dayTitles: [String: String] {
        Dictionary(ItineraryBuilder.build(trip: trip, today: trip.startDay).map { ($0.day.string, $0.title) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        AtlasNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if isReading {
                        ProgressView(value: Double(progress), total: Double(max(picked.count, 1))) {
                            Text("Reading dates and places…").font(.atlas(.headline))
                        } currentValueLabel: { Text("\(progress) of \(picked.count)").monospacedDigit() }
                            .tint(Palette.accent)
                            .padding(.top, 40)
                    } else if photos.isEmpty {
                        intro
                    } else {
                        review
                    }
                }
                .padding(Metrics.hPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .atlasPage()
            .navigationTitle("Add Photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if !photos.isEmpty && !isReading {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add \(photos.count)") {
                            PhotoImport.save(photos, to: trip, dayTitles: dayTitles)
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
        .interactiveDismissDisabled(!photos.isEmpty || isReading)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task { await read(items) }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(trip.name).font(.atlas(.title2, .bold))
            Text("Pick up to \(Self.limit) photos. Atlas reads when and where each was taken, and puts it with the right day and place.")
            picker("Choose Photos").buttonStyle(.atlasProminent)
            Label("Photos stay on this device and are never shared with friends.", systemImage: "lock").font(.footnote).foregroundStyle(Palette.textSecondary)
            if unreadable > 0 || skipped > 0 { problems }
        }
        .padding(.top, 12)
    }

    private func picker(_ title: String) -> some View {
        PhotosPicker(selection: $picked, maxSelectionCount: Self.limit, matching: .images) {
            Label(title, systemImage: "photo.on.rectangle.angled").fontWeight(.semibold)
        }
    }

    @ViewBuilder
    private var review: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Does this look right?").font(.atlas(.title3, .bold))
            Text("Use Move to change a group. Hold a photo to move or remove just that one.").font(.subheadline).foregroundStyle(Palette.textSecondary)
            if unreadable > 0 || skipped > 0 { problems }
        }
        let titles = dayTitles
        ForEach(groups) { group in
            VStack(alignment: .leading, spacing: 8) {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                layout {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name(group.spot, titles)).font(.atlas(.subheadline))
                        Text(when(group.spot, titles)).font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    Menu("Move", systemImage: "arrow.right.arrow.left") { destinations(for: group.spot, titles) { move(group.photos.map(\.id), to: $0) } }
                        .font(.footnote.weight(.semibold)).labelStyle(.titleOnly).foregroundStyle(Palette.accent)
                        .accessibilityLabel("Move \(name(group.spot, titles))")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 4)], spacing: 4) {
                    ForEach(group.photos) { photo in
                        DraftThumbnail(photo: photo)
                            .contextMenu {
                                Menu("Move To", systemImage: "arrow.right.arrow.left") { destinations(for: photo.spot, titles) { move([photo.id], to: $0) } }
                                Button("Don't Add This Photo", systemImage: "xmark", role: .destructive) { withAnimation(.snappy) { photos.removeAll { $0.id == photo.id } } }
                            }
                            .accessibilityElement()
                            .accessibilityAddTraits(.isImage)
                            .accessibilityLabel("Photo\(photo.stamp.takenLocal.map { ", taken \($0.prefix(16))" } ?? "")")
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .cardBackground()
        }
    }

    private var problems: some View {
        VStack(alignment: .leading, spacing: 2) {
            if skipped > 0 { Text("\(Format.count(skipped, "photo")) already in this trip, so not added again.") }
            if unreadable > 0 { Text("\(Format.count(unreadable, "photo")) couldn't be read.") }
        }
        .font(.footnote).foregroundStyle(Palette.warning)
    }

    // MARK: Where a photo can go

    private func name(_ spot: PhotoSpot, _ titles: [String: String]) -> String {
        if let entry = entries.first(where: { $0.ref == spot.record }) { return plain(entry) }
        return spot.day.map { titles[$0.string] ?? $0.longText } ?? "Unsorted"
    }

    private func when(_ spot: PhotoSpot, _ titles: [String: String]) -> String {
        guard let day = spot.day else { return "No date in these photos" }
        let isInside = day >= trip.startDay && day <= trip.endDay
        return isInside ? "\(day.weekdayText) · Day \(trip.startDay.days(to: day) + 1)" : "\(day.fullText) · Outside the trip's dates"
    }

    private var entries: [ItineraryEntry] { ItineraryBuilder.entries(for: trip).filter { !$0.isMuted && $0.kind != .checkOut } }

    /// "Park Hyatt Tokyo" rather than "Check in · Park Hyatt Tokyo".
    private func plain(_ entry: ItineraryEntry) -> String {
        if case .stay(let id) = entry.ref { return trip.stays.first { $0.id == id }?.name ?? entry.title }
        return entry.title
    }

    @ViewBuilder
    private func destinations(for spot: PhotoSpot, _ titles: [String: String], choose: @escaping (PhotoSpot) -> Void) -> some View {
        let day = spot.day ?? trip.startDay
        Section(day.longText) {
            ForEach(entries.filter { covers($0, day) }) { entry in
                Button(plain(entry), systemImage: entry.symbol) { choose(PhotoSpot(day: day, record: entry.ref)) }
            }
            Button("Just the Day", systemImage: "calendar") { choose(PhotoSpot(day: day)) }
        }
        Menu("Another Day", systemImage: "calendar.badge.clock") {
            ForEach(DayKey.range(trip.startDay, trip.endDay), id: \.self) { other in
                Button("\(other.longText)\(titles[other.string].map { " · " + $0 } ?? "")") { choose(PhotoSpot(day: other)) }
            }
        }
    }

    private func covers(_ entry: ItineraryEntry, _ day: DayKey) -> Bool {
        if case .stay(let id) = entry.ref, let stay = trip.stays.first(where: { $0.id == id }) { return day >= stay.checkInDay && day <= stay.checkOutDay }
        return entry.day == day
    }

    private func move(_ ids: [UUID], to spot: PhotoSpot) {
        withAnimation(.snappy) {
            for i in photos.indices where ids.contains(photos[i].id) { photos[i].spot = spot }
        }
    }

    // MARK: Reading

    private func read(_ items: [PhotosPickerItem]) async {
        isReading = true
        progress = 0; skipped = 0; unreadable = 0
        var result: [DraftPhoto] = []
        // One after another: fifty full-size photos at once would not fit in memory.
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let read = await PhotoProcessing.process(data) {
                let draft = DraftPhoto(jpeg: read.jpeg, stamp: read.stamp, spot: PhotoSorter.spot(for: read.stamp, in: trip))
                if PhotoImport.isDuplicate(draft, in: trip) { skipped += 1 } else { result.append(draft) }
            } else {
                unreadable += 1
            }
            progress += 1
        }
        photos = result
        isReading = false
        picked = []
    }
}

private struct DraftThumbnail: View {
    let photo: DraftPhoto
    @State private var image: UIImage?

    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { Palette.fill }
            }
            .clipShape(.rect(cornerRadius: Metrics.tileCorner, style: .continuous))
            .contentShape(.rect)
            .contentShape(.contextMenuPreview, .rect(cornerRadius: Metrics.tileCorner, style: .continuous))
            .task { image = await PhotoProcessing.decode(photo.jpeg, maxPixel: 300) }
    }
}
