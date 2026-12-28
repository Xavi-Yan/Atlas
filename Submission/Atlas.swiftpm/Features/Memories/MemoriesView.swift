import SwiftData
import SwiftUI

nonisolated enum MemoriesRoute: Hashable {
    case album(UUID)
    case trip(UUID, item: ItineraryRef?)
}

/// Every photo and note from your trips, on the same map-and-panel layout as the other tabs.
struct MemoriesView: View {
    @Environment(AppState.self) private var app
    @Query(sort: \Trip.startDayKey, order: .reverse) private var allTrips: [Trip]

    var body: some View {
        @Bindable var app = app
        let trips = allTrips.filter(\.isMine)
        PanelStack(path: $app.memoriesPath) {
            MemoriesHomeView(trips: trips)
        } page: { route in
            switch route {
            case .album(let id):
                if let trip = trips.first(where: { $0.id == id }) { AlbumView(trip: trip) }
            case .trip(let id, let item):
                if let trip = trips.first(where: { $0.id == id }) {
                    TripOverviewScreen(trip: trip, mode: .pushed, initialItem: item) { app.memoriesPath.goBack() }
                }
            }
        }
        // Close pages whose trip was deleted (for example by Reset Sample Data).
        .onChange(of: allTrips.map(\.id)) { _, ids in
            let existing = Set(ids)
            app.memoriesPath.removeAll {
                switch $0 {
                case .album(let id), .trip(let id, _): !existing.contains(id)
                }
            }
        }
    }
}

private struct MemoriesHomeView: View {
    let trips: [Trip]

    private enum Section: String, CaseIterable, Identifiable {
        case albums = "Albums", photos = "All Photos", favorites = "Favorites"
        var id: String { rawValue }
    }

    @Environment(AppState.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var map = MapController()
    @State private var section: Section = .albums
    @State private var viewer: MemoryViewerRequest?
    @State private var importing: Trip?

    private var memories: [Memory] { trips.flatMap(\.memories) }
    private var shown: [Memory] { section == .favorites ? memories.filter(\.isFavorite) : memories }
    /// Trips that have begun; there is nothing to remember about the others yet.
    private var started: [Trip] { trips.filter { $0.startDay <= app.today } }

    var body: some View {
        let shown = shown, all = memories
        MapPanelScreen(map: map, onReady: { fit(animated: false) }) {
            AtlasMapView(controller: map, content: MapContent(markers: MapContentBuilder.photos(shown)), showsCountryLabels: false) { target in
                if case .memory(let id) = target, let memory = shown.first(where: { $0.id == id }) { open(memory) }
            }
        } controls: {
            MapControlButton(symbol: "arrow.up.left.and.down.right.magnifyingglass", label: "Show all memories") { fit(animated: true) }
        } callout: {
            EmptyView()
        } panel: { bottomInset in
            PanelHeader(eyebrow: "From your trips", title: "Memories", subtitle: MemoryLibrary.countText(all)) {
                if !started.isEmpty {
                    Menu {
                        ForEach(started) { trip in Button(trip.name) { importing = trip } }
                    } label: { PanelIcon(symbol: "plus", isProminent: true) }
                        .menuOrder(.fixed)
                        .accessibilityLabel("Add photos to a trip")
                }
            } chips: {
                if !all.isEmpty {
                    PanelChipRow(spacing: 20) {
                        ForEach(Section.allCases) { s in PanelChip(title: s.rawValue, isSelected: section == s) { withAnimation(.snappy) { section = s } } }
                    }
                    .sensoryFeedback(.selection, trigger: section)
                }
            }
            if all.isEmpty && started.isEmpty {
                EmptyPage(tab: .memories, bottomInset: bottomInset) { AddTripHint(text: "Go somewhere first") }
            } else if all.isEmpty {
                EmptyPage(tab: .memories, bottomInset: bottomInset) {
                    Button { importing = started.first } label: { Label("Add Photos to \(started[0].name)", systemImage: "photo.badge.plus").font(.subheadline.weight(.semibold)) }
                        .buttonStyle(.atlas)
                }
            } else {
                PanelScroll(bottomInset: bottomInset) {
                    switch section {
                    case .albums: albums
                    case .photos: photos
                    case .favorites: favorites
                    }
                }
                .id(section)
            }
        }
        .onChange(of: section) { _, _ in fit(animated: true) }
        .onChange(of: all.count) { _, _ in fit(animated: true) }
        .fullScreenCover(item: $viewer) { MemoryViewer(request: $0) }
        .sheet(item: $importing) { PhotoImportView(trip: $0) }
    }

    private var albums: some View {
        LazyVGrid(columns: typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 14) {
            // Trips that have begun are listed even while they are empty, as a place to put photos.
            ForEach(trips.filter { !$0.memories.isEmpty || $0.startDay <= app.today }) { trip in
                Button {
                    if trip.memories.isEmpty { importing = trip } else { app.memoriesPath.open(.album(trip.id)) }
                } label: { AlbumCover(trip: trip) }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var photos: some View {
        let months = MemoryLibrary.months(memories)
        if months.isEmpty { EmptyStatNote(text: "No photos yet, only notes.") }
        ForEach(months) { month in
            DetailSection(title: month.title, isFlush: true) { PhotoGrid(items: month.items) { open($0) } }
        }
    }

    @ViewBuilder
    private var favorites: some View {
        let items = MemoryLibrary.items(shown)
        if items.isEmpty {
            EmptyStatNote(text: "Tap the heart on a photo or note, and it will be kept here.")
        } else {
            PhotoGrid(items: items.reversed()) { open($0) }
        }
    }

    private func open(_ memory: Memory) {
        if let item = MemoryLibrary.items([memory]).first { open(item) }
    }

    /// Swiping goes through what is on screen: the album, all photos, or the favorites.
    private func open(_ item: MemoryItem) {
        let items: [MemoryItem] = switch section {
        case .albums: MemoryLibrary.items(item.memory.trip?.memories ?? [item.memory])
        case .photos: MemoryLibrary.items(memories).filter { $0.asset != nil || $0.id == item.id }
        case .favorites: MemoryLibrary.items(shown)
        }
        viewer = MemoryViewerRequest(items: items, start: item.id) { memory in
            if let trip = memory.trip { app.memoriesPath.open(.trip(trip.id, item: memory.record)) }
        }
    }

    private func fit(animated: Bool) {
        let points = MapContentBuilder.photos(shown).map(\.point)
        if points.isEmpty { map.showWorld(animated: animated) } else { map.fit(points, maxZoom: 5, animated: animated) }
    }
}

/// A trip's cover photo with its name, like the front of an album.
private struct AlbumCover: View {
    let trip: Trip

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Group {
                if let cover = MemoryLibrary.cover(of: trip) {
                    MediaImageView(asset: cover)
                } else if let note = trip.memories.first {
                    MemoryPrint(memory: note, quoteSize: 30)
                } else {
                    RoundedRectangle(cornerRadius: Metrics.photoCorner, style: .continuous).strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
                        .overlay { Label("Add Photos", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent) }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(.rect(cornerRadius: Metrics.photoCorner, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(trip.name).font(.atlas(.subheadline)).foregroundStyle(Palette.text).lineLimit(2)
                Text(trip.startDay.monthText).font(.caption).foregroundStyle(Palette.textSecondary)
                Text(MemoryLibrary.countText(trip.memories)).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(trip.name), \(trip.startDay.monthText), \(MemoryLibrary.countText(trip.memories))")
        .accessibilityAddTraits(.isButton)
    }
}

/// One trip's memories, day by day.
private struct AlbumView: View {
    let trip: Trip

    @Environment(AppState.self) private var app
    @State private var map = MapController()
    @State private var viewer: MemoryViewerRequest?
    @State private var importing = false
    @State private var writing = false

    var body: some View {
        MapPanelScreen(map: map, onReady: { fit(animated: false) }) {
            AtlasMapView(controller: map, content: MapContent(markers: MapContentBuilder.photos(trip.memories)), showsCountryLabels: false) { target in
                if case .memory(let id) = target, let memory = trip.memories.first(where: { $0.id == id }), let item = MemoryLibrary.items([memory]).first { open(item) }
            }
        } controls: {
            MapControlButton(symbol: "arrow.up.left.and.down.right.magnifyingglass", label: "Show all memories") { fit(animated: true) }
        } callout: {
            EmptyView()
        } panel: { bottomInset in
            PanelHeader(eyebrow: "Album", title: trip.name, subtitle: "\(trip.dateRangeText) · \(MemoryLibrary.countText(trip.memories))",
                        onBack: { app.memoriesPath.goBack() }) {
                Menu {
                    Button("Add Photos", systemImage: "photo.badge.plus") { importing = true }
                    Button("Write a Note", systemImage: "square.and.pencil") { writing = true }
                    Divider()
                    Button("Open Trip", systemImage: "suitcase.rolling") { app.memoriesPath.open(.trip(trip.id, item: nil)) }
                } label: { PanelIcon(symbol: "plus", isProminent: true) }
                    .menuOrder(.fixed)
                    .accessibilityLabel("Add to album")
            } chips: {
                EmptyView()
            }
            PanelScroll(bottomInset: bottomInset) {
                if trip.memories.isEmpty {
                    EmptyStatNote(text: "Nothing here anymore. Use + to add photos or write a note.")
                } else {
                    AlbumDays(trip: trip, onOpen: open) { app.memoriesPath.open(.trip(trip.id, item: $0)) }
                }
            }
        }
        .onChange(of: trip.memories.count) { _, _ in fit(animated: true) }
        .fullScreenCover(item: $viewer) { MemoryViewer(request: $0) }
        .sheet(isPresented: $importing) { PhotoImportView(trip: trip) }
        .sheet(isPresented: $writing) { AtlasNavigationStack { MemoryEditorView(trip: trip, attachment: .trip, existing: nil) } }
    }

    private func open(_ item: MemoryItem) {
        viewer = MemoryViewerRequest(items: MemoryLibrary.items(trip.memories), start: item.id) { memory in
            app.memoriesPath.open(.trip(trip.id, item: memory.record))
        }
    }

    private func fit(animated: Bool) {
        let points = MapContentBuilder.photos(trip.memories).map(\.point)
        if !points.isEmpty {
            map.fit(points, maxZoom: 11, animated: animated)
        } else if !trip.destinations.isEmpty {
            map.fit(coordinates: trip.destinations.map(\.coordinate), maxZoom: 5, animated: animated)
        } else {
            map.showWorld(animated: animated)
        }
    }
}

// MARK: - Album contents

/// The days of a trip that have memories. Used by the Memories tab and by the trip's own Memories filter.
struct AlbumDays: View {
    let trip: Trip
    /// Friends see words, never photos.
    var showsPhotos = true
    let onOpen: (MemoryItem) -> Void
    let onOpenRecord: (ItineraryRef) -> Void

    var body: some View {
        ForEach(MemoryLibrary.albumDays(for: trip)) { day in
            VStack(alignment: .leading, spacing: 20) {
                header(day)
                    .padding(.bottom, -6)
                ForEach(day.memories) { memory in
                    MemoryBlock(memory: memory, showsPhotos: showsPhotos, onOpen: onOpen, onOpenRecord: onOpenRecord)
                }
            }
        }
    }

    private func header(_ day: AlbumDay) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(day.day?.longText ?? "Unsorted").font(.atlas(.headline, .bold))
                if let place = day.place {
                    Text("·").foregroundStyle(Palette.textTertiary).accessibilityHidden(true)
                    Text(place).font(.atlas(.subheadline, .regular).italic()).foregroundStyle(Palette.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let number = day.number { Text("Day \(number)").font(.caption.monospacedDigit()).foregroundStyle(Palette.textTertiary) }
            }
            RuleLine()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct MemoryBlock: View {
    let memory: Memory
    let showsPhotos: Bool
    let onOpen: (MemoryItem) -> Void
    let onOpenRecord: (ItineraryRef) -> Void

    var body: some View {
        let items = MemoryLibrary.items([memory])
        VStack(alignment: .leading, spacing: 8) {
            if let record = memory.record, let name = memory.contextTitle {
                Button { onOpenRecord(record) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: memory.contextSymbol).font(.caption).foregroundStyle(record.category.color)
                        Text(name).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.textTertiary)
                    }
                    .contentShape(.rect.inset(by: -6))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens it in the trip")
            }
            if showsPhotos, !memory.media.isEmpty { PhotoGrid(items: items, onOpen: onOpen) }
            if hasWords {
                Button { onOpen(items[0]) } label: { words }.buttonStyle(.plain)
            }
        }
    }

    /// A title that only repeats the place, as on imported photos, adds nothing.
    private var hasWords: Bool { !memory.text.isEmpty || (memory.title != memory.contextTitle && memory.record != nil) || memory.media.isEmpty || !showsPhotos }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(memory.title).font(.atlas(.subheadline)).foregroundStyle(Palette.text)
                if memory.isFavorite { Image(systemName: "heart.fill").font(.caption2).foregroundStyle(Palette.dining).accessibilityLabel("Favorite") }
            }
            if !memory.text.isEmpty {
                Text(memory.text).font(.system(.subheadline, design: .serif)).foregroundStyle(Palette.textSecondary).lineLimit(memory.media.isEmpty ? 6 : 3)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, memory.media.isEmpty || !showsPhotos ? Metrics.cardPadding : 0)
        .padding(.vertical, memory.media.isEmpty || !showsPhotos ? 14 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { if memory.media.isEmpty || !showsPhotos { Color.clear.cardBackground() } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Photos edge to edge: one is wide, two share the width, more make a grid of three.
struct PhotoGrid: View {
    let items: [MemoryItem]
    let onOpen: (MemoryItem) -> Void

    var body: some View {
        let columns = min(items.count, 3)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: max(columns, 1)), spacing: 4) {
            ForEach(items) { item in
                Button { onOpen(item) } label: {
                    Color.clear
                        .aspectRatio(columns == 1 ? 1.6 : 1, contentMode: .fit)
                        .overlay {
                            if let asset = item.asset { MediaImageView(asset: asset) } else { MemoryPrint(memory: item.memory, quoteSize: 16) }
                        }
                        .clipShape(.rect(cornerRadius: 4))
                        .overlay(alignment: .bottomTrailing) {
                            if item.memory.isFavorite {
                                Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 2).padding(6)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.asset == nil ? "Note" : "Photo"): \(item.memory.title)\(item.memory.isUndated ? "" : ", " + item.memory.day.longText)\(item.memory.isFavorite ? ", favorite" : "")")
            }
        }
        .clipShape(.rect(cornerRadius: Metrics.photoCorner, style: .continuous))
    }
}

/// The first photo of a memory, or its opening words when it has none.
struct MemoryPrint: View {
    let memory: Memory?
    var quoteSize: CGFloat = 16

    var body: some View {
        if let asset = memory?.sortedMedia.first {
            MediaImageView(asset: asset)
        } else {
            Palette.forest.overlay {
                Image(systemName: "quote.opening").font(.system(size: quoteSize, weight: .bold)).foregroundStyle(Palette.onNight.opacity(0.9))
            }
        }
    }
}
