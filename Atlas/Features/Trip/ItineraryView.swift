import SwiftUI

enum AddKind: String, CaseIterable, Identifiable {
    case flight, train, bus, drive, ferry, stay, place, restaurant
    var id: String { rawValue }

    var title: String {
        switch self {
        case .flight: "Flight"
        case .train: "Train"
        case .bus: "Bus"
        case .drive: "Drive"
        case .ferry: "Ferry"
        case .stay: "Stay"
        case .place: "Place"
        case .restaurant: "Restaurant"
        }
    }

    var symbol: String {
        switch self {
        case .flight, .train, .bus, .drive, .ferry: travelMode!.symbol
        case .stay: "bed.double.fill"
        case .place: "building.columns.fill"
        case .restaurant: "fork.knife"
        }
    }

    var travelMode: TravelMode? { TravelMode(rawValue: rawValue) }
    static let transport: [AddKind] = [.flight, .train, .bus, .drive, .ferry]
}

/// The universal Add menu: Flight, Train, Bus, Drive, Ferry, Stay, Place, Restaurant.
struct AddMenuContent: View {
    let onAdd: (AddKind) -> Void

    var body: some View {
        Section("Transportation") {
            ForEach(AddKind.transport) { kind in
                Button(kind.title, systemImage: kind.symbol) { onAdd(kind) }
            }
        }
        Section {
            Button("Stay", systemImage: AddKind.stay.symbol) { onAdd(.stay) }
            Button("Place", systemImage: AddKind.place.symbol) { onAdd(.place) }
            Button("Restaurant", systemImage: AddKind.restaurant.symbol) { onAdd(.restaurant) }
        }
    }
}

struct TripHeaderInfo {
    var eyebrow: String
    var eyebrowColor: Color
    /// Dates and where: "May 19 – 28 · 4 cities".
    var subtitle: String
}

/// Trip header + filters (draggable) and the chronological itinerary.
struct ItinerarySheetRoot: View {
    let trip: Trip
    let days: [ItineraryDay]
    let header: TripHeaderInfo
    @Binding var filter: MapFilter
    let selection: MapTarget?
    let isReadOnly: Bool
    let permissions: SharingPermissions?
    let bottomInset: CGFloat
    let duePlans: Int
    /// Journeys and hotels whose rows offer "Show This to Staff".
    var staffRefs: Set<ItineraryRef> = []
    var warnings: [PlanWarning] = []
    var onReviewWarnings: () -> Void = {}
    var onOpenKit: (TripKitPage) -> Void = { _ in }
    var showsPicker = false
    var activeTripCount = 0
    let onSelect: (ItineraryRef) -> Void
    var onShowStaff: (ItineraryEntry) -> Void = { _ in }
    let onAdd: (AddKind) -> Void
    let onPicker: () -> Void
    /// The memories of each plan. Rows show the first as a small print.
    var memories: [ItineraryRef: [Memory]] = [:]
    var onOpenItem: (MemoryItem) -> Void = { _ in }
    var onAddPhotos: () -> Void = {}
    let onMarkPastDone: () -> Void
    var onBack: (() -> Void)? = nil
    @ViewBuilder var tripMenu: () -> AnyView

    var body: some View {
        VStack(spacing: 0) {
            headerView
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        if !warnings.isEmpty && filter != .memories {
                            PlanCheckBanner(warnings: warnings, onReview: onReviewWarnings)
                                .padding(.horizontal, Metrics.hPadding).padding(.top, 12)
                        }
                        if duePlans > 0 && !isReadOnly && filter != .memories {
                            reviewBanner.padding(.horizontal, Metrics.hPadding).padding(.top, 12)
                        }
                        if filter == .memories {
                            album
                        } else if !trip.hasItinerary {
                            emptyState
                        } else if days.isEmpty {
                            ContentUnavailableView("Nothing in \(filter.title)", systemImage: filter.symbol,
                                                   description: Text("Try another filter to see the rest of your trip."))
                                .padding(.top, 24)
                        } else {
                            ForEach(days) { day in
                                Section {
                                    if day.entries.isEmpty {
                                        Text("No plans")
                                            .font(.footnote)
                                            .foregroundStyle(Palette.textTertiary)
                                            .padding(.horizontal, Metrics.hPadding)
                                            .padding(.vertical, 10)
                                    }
                                    ForEach(day.entries) { entry in
                                        let offersCard = staffRefs.contains(entry.ref)
                                        // A stay has two rows, but its photos belong to arriving.
                                        let photos = entry.kind == .checkOut ? [] : memories[entry.ref] ?? []
                                        Button { onSelect(entry.ref) } label: {
                                            ItineraryRow(entry: entry, isSelected: selection == .item(entry.ref),
                                                         trailingSpace: (offersCard ? StaffRowButton.width : 0) + (photos.isEmpty ? 0 : PhotoRowButton.width))
                                        }
                                        .buttonStyle(RowButtonStyle())
                                        .accessibilitySortPriority(1)
                                        // Beside the row's own button, not inside it, so each has its own tap and VoiceOver stop.
                                        .overlay(alignment: .trailing) {
                                            HStack(spacing: 0) {
                                                if !photos.isEmpty {
                                                    PhotoRowButton(memories: photos, title: entry.title) {
                                                        if let first = MemoryLibrary.items(photos).first { onOpenItem(first) }
                                                    }
                                                }
                                                if offersCard { StaffRowButton(title: entry.title) { onShowStaff(entry) } }
                                            }
                                        }
                                        .accessibilityElement(children: .contain)
                                        .id(entry.id)
                                    }
                                } header: {
                                    DayHeader(day: day)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 12)
                    .movesPanelWhenScrolled()
                }
                .contentMargins(.bottom, bottomInset, for: .scrollContent)
                .scrollIndicators(.hidden)
                .onChange(of: selection) { _, newValue in
                    guard case .item(let ref) = newValue,
                          let entry = days.flatMap(\.entries).first(where: { $0.ref == ref }) else { return }
                    withAnimation(.smooth) { proxy.scrollTo(entry.id, anchor: .center) }
                }
            }
        }
    }

    // MARK: Header

    private var headerView: some View {
        PanelHeader(eyebrow: header.eyebrow, eyebrowColor: header.eyebrowColor, title: trip.name,
                    subtitle: header.subtitle,
                    onBack: onBack,
                    onTitleTap: showsPicker ? onPicker : nil,
                    titleHint: "Choose another trip") {
            if !isReadOnly && trip.hasItinerary {
                Menu { AddMenuContent(onAdd: onAdd) } label: { PanelIcon(symbol: "plus", isProminent: true) }
                    .accessibilityLabel("Add to trip")
            }
            if !isReadOnly {
                Menu { TripKitMenu(trip: trip, onOpen: onOpenKit) } label: { PanelIcon(symbol: "suitcase") }
                    .menuOrder(.fixed)
                    .accessibilityLabel("Trip kit")
                    .accessibilityHint("Wallet, guide, lists and reminders")
            }
            Menu { tripMenu() } label: { PanelIcon(symbol: "ellipsis") }
                .accessibilityLabel("Trip options")
        } chips: {
            if activeTripCount > 1 {
                Button(action: onPicker) {
                    Label("\(activeTripCount) trips are active now. Switch", systemImage: "rectangle.stack")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                }
                .buttonStyle(.borderless)
            }
            if trip.hasItinerary || !trip.memories.isEmpty {
                FilterChips(selection: $filter, filters: MapFilter.allCases.filter { $0 != .memories || permissions?.memories != false })
            }
        }
    }

    private var reviewBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checklist").foregroundStyle(Palette.success)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Format.count(duePlans, "earlier plan")) not marked done")
                    .font(.subheadline.weight(.semibold))
                Text("Atlas never marks things complete on its own.")
                    .font(.caption).foregroundStyle(Palette.textSecondary)
            }
            Spacer()
            Button("Review", action: onMarkPastDone)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.atlas)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .cardBackground()
    }

    // MARK: Empty trip

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Start building your trip")
                .font(.atlas(.headline))
            Text("Add the ways you'll get around, where you'll sleep, and what you want to see and eat. Everything appears on the map and in one timeline.")
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
            if !isReadOnly {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    Menu { ForEach(AddKind.transport) { k in Button(k.title, systemImage: k.symbol) { onAdd(k) } } } label: {
                        EmptyActionTile(title: "Add Transportation", symbol: "airplane", color: Palette.flight)
                    }
                    Button { onAdd(.stay) } label: { EmptyActionTile(title: "Add Stay", symbol: "bed.double.fill", color: Palette.stay) }
                    Button { onAdd(.place) } label: { EmptyActionTile(title: "Add Place", symbol: "building.columns.fill", color: Palette.place) }
                    Button { onAdd(.restaurant) } label: { EmptyActionTile(title: "Add Restaurant", symbol: "fork.knife", color: Palette.dining) }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Metrics.hPadding)
    }

    // MARK: Memories

    /// The trip's album, instead of its plans.
    private var album: some View {
        VStack(alignment: .leading, spacing: 24) {
            if trip.memories.isEmpty {
                Text(isReadOnly ? "No memories shared yet." : "Photos and notes from this trip will be sorted here by day.")
                    .font(.subheadline).foregroundStyle(Palette.textSecondary)
            } else {
                AlbumDays(trip: trip, showsPhotos: permissions == nil, onOpen: onOpenItem, onOpenRecord: onSelect)
            }
            if !isReadOnly {
                Button(action: onAddPhotos) { Label("Add Photos", systemImage: "photo.badge.plus").font(.subheadline.weight(.semibold)) }
                    .buttonStyle(.atlas)
            }
        }
        .padding(.horizontal, Metrics.hPadding).padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct EmptyActionTile: View {
    let title: String
    let symbol: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CategoryIcon(symbol: symbol, color: color, size: 34)
            Text(title)
                .font(.atlas(.subheadline))
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(Palette.card, in: .rect(cornerRadius: Metrics.corner, style: .continuous))
        .contentShape(.rect)
    }
}

struct DayHeader: View {
    let day: ItineraryDay

    var body: some View {
        HStack(spacing: 6) {
            Text(day.day.longText)
                .font(.atlas(.subheadline, .bold))
            Text("·").font(.caption).foregroundStyle(Palette.textTertiary).accessibilityHidden(true)
            Text(day.title)
                .font(.atlas(.subheadline, .regular).italic())
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
            if day.isToday {
                StatusBadge(text: "Today", color: Palette.accent)
            }
            Spacer()
            if let n = day.dayNumber {
                Text("Day \(n)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Palette.textTertiary)
            }
        }
        .padding(.horizontal, Metrics.hPadding)
        .padding(.top, 14).padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.paper)
        .overlay(alignment: .bottom) { RuleLine().padding(.horizontal, Metrics.hPadding) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct ItineraryRow: View {
    let entry: ItineraryEntry
    let isSelected: Bool
    /// Room kept free for a control placed over the row's trailing edge.
    var trailingSpace: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .trailing, spacing: 1) {
                if let time = entry.timeText {
                    Text(time)
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let zone = entry.zoneText {
                        Text(zone).font(.caption2.weight(.medium)).foregroundStyle(Palette.textTertiary)
                    }
                } else {
                    Text("Anytime").font(.caption2.weight(.medium)).foregroundStyle(Palette.textTertiary)
                }
            }
            .frame(width: 62, alignment: .trailing)

            ZStack(alignment: .bottomTrailing) {
                CategoryIcon(symbol: entry.symbol, color: entry.color, size: 32)
                if entry.isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.onColor, Palette.success)
                        .background(Circle().fill(Palette.paper).padding(-1))
                        .offset(x: 4, y: 4)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.title)
                        .font(.atlas(.subheadline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)  // Keeps a train's or flight's number in view.
                        .strikethrough(entry.isMuted)
                    if entry.arrivalDayOffset != 0 {
                        Text(entry.arrivalDayOffset > 0 ? "+\(entry.arrivalDayOffset)" : "\(entry.arrivalDayOffset)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Palette.warning)
                            .accessibilityLabel(entry.arrivalDayOffset > 0 ? "arrives \(entry.arrivalDayOffset) day later" : "arrives the previous calendar day")
                    }
                }
                let secondLine = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
                secondLine {
                    Text(entry.subtitle)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                    if badgeIsBelow { statusBadge }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !badgeIsBelow { statusBadge }
        }
        .padding(.horizontal, Metrics.hPadding)
        .padding(.trailing, trailingSpace)
        .padding(.vertical, 9)
        .background(isSelected ? entry.color.opacity(0.10) : .clear)
        .overlay(alignment: .leading) {
            if isSelected { Rectangle().fill(entry.color).frame(width: 3) }
        }
        .opacity(entry.isMuted ? 0.55 : 1)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// At the largest text sizes a row that also holds a control has no width left for the badge.
    private var badgeIsBelow: Bool { trailingSpace > 0 && typeSize.isAccessibilitySize }

    @ViewBuilder private var statusBadge: some View {
        if let status = entry.statusText {
            StatusBadge(text: status, color: entry.isDone ? Palette.success : (entry.isMuted ? Palette.textSecondary : entry.color))
                .fixedSize()
        }
    }
}

/// One tap from the itinerary to the card for station or hotel staff.
struct StaffRowButton: View {
    /// How much of the row it takes, beyond the row's normal trailing padding.
    static let width: CGFloat = 40
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "person.text.rectangle")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 48, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 4)
        .accessibilityLabel("Show \(title) to staff")
    }
}

/// The photos taken at a plan, as a small print beside its row.
struct PhotoRowButton: View {
    static let width: CGFloat = 50
    let memories: [Memory]
    let title: String
    let action: () -> Void

    var body: some View {
        let count = memories.reduce(0) { $0 + max($1.media.count, 1) }
        Button(action: action) {
            ZStack {
                if count > 1 { paper.rotationEffect(.degrees(8)) }
                paper.overlay { MemoryPrint(memory: memories.first { !$0.media.isEmpty } ?? memories.first, quoteSize: 13).clipShape(.rect(cornerRadius: 7.5, style: .continuous)).padding(2.5) }
                    .rotationEffect(.degrees(count > 1 ? -3 : 0))
            }
            .frame(width: 50, height: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 11)
        .accessibilityLabel("\(Format.count(count, "memory", "memories")) of \(title)")
    }

    private var paper: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.stampPaper).frame(width: 40, height: 40)
            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
    }
}

struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Palette.fill : .clear)
    }
}
