import SwiftUI
import SwiftData

nonisolated enum FootprintsRoute: Hashable {
    case topic(FootprintsTopic)
    case trip(UUID, item: ItineraryRef? = nil)
}

/// Lifetime travel history and statistics, on the same map-and-panel layout as the Trip page.
struct FootprintsView: View {
    @Environment(AppState.self) private var app
    @Query(sort: \Trip.startDayKey) private var allTrips: [Trip]
    /// Shared by the front page and the pages behind its cards.
    @State private var year: Int?

    var body: some View {
        @Bindable var app = app
        PanelStack(path: $app.footprintsPath) {
            FootprintsHomeView(trips: allTrips.filter(\.isMine), year: $year)
                .tint(Palette.footprints)
        } page: { route in
            switch route {
            case .topic(let topic):
                FootprintsTopicPage(topic: topic, trips: allTrips.filter(\.isMine), year: $year)
                    .tint(Palette.footprints)
            case .trip(let id, let item):
                if let trip = allTrips.first(where: { $0.id == id }) {
                    TripOverviewScreen(trip: trip, mode: .pushed, initialItem: item) { app.footprintsPath.goBack() }
                }
            }
        }
        // Close pages whose trip was deleted (for example by Reset Sample Data).
        .onChange(of: allTrips.map(\.id)) { _, ids in
            let existing = Set(ids)
            app.footprintsPath.removeAll {
                switch $0 {
                case .topic: false
                case .trip(let id, _): !existing.contains(id)
                }
            }
        }
    }
}

/// Everything here is computed from persisted records.
private struct FootprintsHomeView: View {
    let trips: [Trip]
    @Binding var year: Int?

    @Environment(AppState.self) private var app
    @State private var map = MapController()
    @State private var selection: MapTarget?
    @State private var showingAbout = false

    private var stats: FootprintsStats { FootprintsCalculator.compute(trips: trips, year: year, today: app.today) }

    var body: some View {
        let stats = stats
        let years = year == nil ? stats.availableYears : FootprintsCalculator.compute(trips: trips, today: app.today).availableYears
        MapPanelScreen(map: map, onReady: { fit(animated: false) }) {
            AtlasMapView(controller: map, content: stats.mapContent, selection: selection,
                         highlightedCountries: stats.visitedCountryCodes) { target in
                withAnimation(.snappy) { selection = target }
            }
        } controls: {
            MapControlButton(symbol: "arrow.up.left.and.down.right.magnifyingglass", label: stats.isEmpty ? "Reset map" : "Show everywhere I've been") {
                selection = nil
                fit(animated: true)
            }
        } callout: {
            if case .item(.journey(let id)) = selection, let journey = stats.journeys.first(where: { $0.id == id }) {
                MapCallout(symbol: journey.mode.symbol, color: journey.mode.color, title: journey.title,
                           subtitle: "\(journey.departureDay.mediumText) · \(journey.routeText)",
                           onOpen: { if let trip = journey.trip { app.footprintsPath.open(.trip(trip.id, item: .journey(id))) } },
                           onClose: { withAnimation(.snappy) { selection = nil } })
            }
        } panel: { bottomInset in
            header(stats: stats)
            if stats.isEmpty {
                EmptyPage(tab: .footprints, bottomInset: bottomInset) {
                    if trips.isEmpty {
                        AddTripHint(text: "Get off the couch")
                    } else {
                        Button { app.selectedTab = .trip } label: {
                            Label("Go to My Trips", systemImage: "airplane.departure").font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.atlas)
                    }
                }
            } else {
                PanelScroll(bottomInset: bottomInset) {
                    FootprintsCards(stats: stats) { app.footprintsPath.open(.topic($0)) }
                    TripsByYearSection(trips: stats.completedTrips) { app.footprintsPath.open(.trip($0.id)) }
                }
            }
        }
        .onChange(of: year) { _, _ in
            selection = nil
            fit(animated: true)
        }
        .onChange(of: years) { _, years in
            // The last trip of the selected year was deleted or reopened.
            if let year, !years.contains(year) { self.year = nil }
        }
        .onChange(of: stats.journeyCount) { _, _ in fit(animated: true) }
        .onChange(of: stats.isEmpty) { _, _ in fit(animated: true) }
        .sheet(isPresented: $showingAbout) { AboutView() }
    }

    private func header(stats: FootprintsStats) -> some View {
        PanelHeader(eyebrow: year.map { "In \(String($0))" } ?? "All time", eyebrowColor: Palette.footprints, title: "Footprints",
                    subtitle: "Only travel you've marked done") {
            Button { showingAbout = true } label: { PanelIcon(symbol: "info") }
                .buttonStyle(.plain)
                .accessibilityLabel("About Atlas")
        } chips: {
            FootprintsYears(year: $year, trips: trips)
        }
    }

    private func fit(animated: Bool) {
        let points = stats.mapPoints
        if points.isEmpty { map.showWorld(animated: animated) }
        else { map.fit(points, maxZoom: 4, animated: animated) }
    }
}

extension FootprintsStats {
    /// Routes travelled, for the map behind the panel.
    var mapContent: MapContent { MapContent(routes: MapContentBuilder.routes(for: journeys), markers: []) }

    /// Points the camera should include: every route and every visited country.
    var mapPoints: [CGPoint] {
        mapContent.allPoints + visitedCountryCodes.flatMap { WorldAtlas.shared.shapes(for: $0).map(\.labelPoint) }
    }
}

// MARK: - Building blocks

struct HeadlineGrid: View {
    let items: [(String, String, String)]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(items, id: \.0) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: item.2).font(.footnote.weight(.semibold)).foregroundStyle(Palette.footprints)
                        .frame(height: 18)
                    Text(item.1)
                        .font(.atlas(.largeTitle, .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(item.0).font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14)
                .cardBackground()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct BarRow: View {
    let title: String
    var symbol: String? = nil
    let value: Double
    let maxValue: Double
    let valueText: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                if let symbol { Image(systemName: symbol).foregroundStyle(color).frame(width: 20) }
                Text(title).font(.atlas(.subheadline))
                Spacer()
                Text(valueText).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.textSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.14))
                    Capsule().fill(color).frame(width: max(6, geo.size.width * (maxValue > 0 ? value / maxValue : 0)))
                }
            }
            .frame(height: 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(valueText)")
    }
}

struct RankedList: View {
    let items: [RankedItem]
    var limit = 5
    var unit: (Int) -> String = { "\($0)" }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.prefix(limit).enumerated()), id: \.element.id) { index, item in
                HStack(spacing: 10) {
                    Text("\(index + 1)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Palette.textTertiary).frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title).font(.atlas(.subheadline))
                        if let subtitle = item.subtitle, !subtitle.isEmpty, !subtitle.contains(".") {
                            Text(subtitle).font(.caption).foregroundStyle(Palette.textSecondary)
                        }
                    }
                    Spacer()
                    Text(unit(item.count)).font(.subheadline.monospacedDigit()).foregroundStyle(Palette.textSecondary)
                }
                .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 9)
                .accessibilityElement(children: .combine)
                if index < min(limit, items.count) - 1 { RuleLine().padding(.leading, 46) }
            }
        }
        .cardBackground()
    }
}

struct EmptyStatNote: View {
    let text: String
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14).cardBackground()
    }
}

// MARK: - Sections

struct TripsByYearSection: View {
    let trips: [Trip]
    let onSelect: (Trip) -> Void

    var body: some View {
        DetailSection(title: "Past Trips") {
            if trips.isEmpty {
                EmptyStatNote(text: "Completed trips will be collected here.")
            } else {
                let byYear = Dictionary(grouping: trips, by: { $0.startDay.year })
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(byYear.keys.sorted(by: >), id: \.self) { year in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(String(year)).font(.atlas(.headline)).padding(.horizontal, Metrics.cardPadding)
                            PanelRows(items: byYear[year]!.sorted { $0.startDay > $1.startDay }, onSelect: onSelect) { TripListRow(trip: $0) }
                        }
                    }
                }
            }
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirmReset = false
    @AppStorage(MapsApp.key) private var mapsApp: MapsApp?

    var body: some View {
        AtlasNavigationStack {
            AtlasList {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Atlas").font(.atlas(.largeTitle, .bold))
                        Text("Your World, Your Story.").font(.system(.title3, design: .serif)).foregroundStyle(Palette.textSecondary)
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    Picker("Open Directions In", selection: $mapsApp) {
                        Text("Ask Me").tag(MapsApp?.none)
                        ForEach(MapsApp.allCases) { Text($0.title).tag(MapsApp?.some($0)) }
                    }
                } footer: {
                    Text("Buttons that open another app or website need that app or the internet. Atlas sends nothing itself; it opens a link with the name of the place or flight, and copies your code for you to paste.")
                }
                Section("Works Offline") {
                    Label("Maps are drawn on this device from data inside the app. Nothing is downloaded.", systemImage: "map")
                    Label("Search uses a bundled sample catalog of cities, airports, stations, hotels, places and restaurants.", systemImage: "magnifyingglass")
                }
                Section {
                    Link(destination: URL(string: "https://www.openstreetmap.org/copyright")!) {
                        Label("Streets: © OpenStreetMap contributors, available under the Open Database License", systemImage: "road.lanes")
                    }
                    Label("World map: made with Natural Earth", systemImage: "globe")
                } header: {
                    Text("Map Data")
                } footer: {
                    Text("Street data was prepared with the Protomaps basemap.")
                }
                Section("Sample Data") {
                    Label("Trips, friends, flight numbers and schedules included with Atlas are illustrative sample data, not live or verified travel information.", systemImage: "info.circle")
                    Button("Reset Sample Data", role: .destructive) { confirmReset = true }
                }
                Section("Privacy") {
                    Label("Everything stays on this device. Nothing is shared unless you choose to share a trip.", systemImage: "lock")
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Reset sample data?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Remove and Restore Samples", role: .destructive) {
                    SampleDataSeeder.removeSampleData(context: context)
                    SampleDataSeeder.seedIfNeeded(context: context)
                    dismiss()
                }
            } message: {
                Text("Sample trips and friends are recreated as new. Trips you created yourself are kept.")
            }
        }
    }
}
