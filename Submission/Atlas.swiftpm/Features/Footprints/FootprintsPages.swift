import SwiftUI

/// The page behind a card, and everything that makes it look the way it was left. It outlives the
/// sheet, which closes while one of its items is open on the panel.
@Observable
final class FootprintsPage: Identifiable {
    let topic: FootprintsTopic
    let map = MapController()
    var selection: MapTarget?
    /// The kind of journey shown on Journeys.
    var mode: TravelMode?
    /// The lists that show all of their items.
    var expanded: Set<String> = []
    @ObservationIgnored var scrollOffset: CGFloat = 0
    @ObservationIgnored var mapIsPlaced = false

    init(_ topic: FootprintsTopic) { self.topic = topic }

    func toggle(_ list: String) { expanded.formSymmetricDifference([list]) }
}

/// A sheet with one part of the travel history. Its small map shows only what the page is about.
struct FootprintsSheet: View {
    let page: FootprintsPage
    let trips: [Trip]
    @Binding var year: Int?

    @Environment(AppState.self) private var app
    @Environment(SheetState.self) private var panel
    @Environment(\.dismiss) private var dismiss
    @State private var position: ScrollPosition
    @State private var titleIsHidden = false

    init(page: FootprintsPage, trips: [Trip], year: Binding<Int?>) {
        self.page = page
        self.trips = trips
        _year = year
        _position = State(initialValue: ScrollPosition(y: page.scrollOffset))
    }

    private var stats: FootprintsStats { FootprintsCalculator.compute(trips: trips, year: year, today: app.today) }

    var body: some View {
        let stats = stats
        let topic = page.topic
        AtlasNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(stats)
                    VStack(alignment: .leading, spacing: 24) {
                        if showsMap(stats) { map(stats) }
                        content(stats)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Metrics.hPadding)
                }
                .tint(Palette.footprints)
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
                page.scrollOffset = offset
                titleIsHidden = offset > 60
            }
            .atlasPage()
            .navigationTitle(topic.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(titleIsHidden ? nil : .dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                // The header has its own large title; this one takes over once that has scrolled away.
                ToolbarItem(placement: .principal) {
                    Text(topic.title).font(.atlas(.headline)).opacity(titleIsHidden ? 1 : 0).accessibilityHidden(!titleIsHidden)
                }
            }
        }
        .environment(page)
        .onChange(of: year) { _, _ in
            page.selection = nil
            page.expanded = []
            fit(animated: true)
        }
    }

    /// The card's color, with the title and the years.
    private func header(_ stats: FootprintsStats) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(page.topic.title).font(.atlas(.largeTitle, .bold)).foregroundStyle(Palette.onNight).accessibilityAddTraits(.isHeader)
            Text(subtitle(stats)).font(.subheadline).foregroundStyle(Palette.onNight.opacity(0.86))
            FootprintsYears(year: $year, trips: trips, ink: Palette.onNight)
        }
        .padding(.horizontal, Metrics.hPadding)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Reaches up behind the Done button, and stays there when the page is pulled down.
        .background(alignment: .bottom) { page.topic.color.frame(height: 1200) }
    }

    // MARK: Map

    /// Journeys has its globe, and every route is on the front page.
    private func showsMap(_ stats: FootprintsStats) -> Bool {
        page.topic == .countries ? stats.countryCount > 0 : page.topic != .journeys && !stats.mapContent(for: page.topic).markers.isEmpty
    }

    @ViewBuilder
    private func map(_ stats: FootprintsStats) -> some View {
        VStack(spacing: 10) {
            AtlasMapView(controller: page.map, content: stats.mapContent(for: page.topic), selection: page.selection,
                         highlightedCountries: stats.visitedCountryCodes, interactive: false, showsCountryLabels: false) { target in
                withAnimation(.snappy) { page.selection = target }
            }
            .frame(height: 220)
            .clipShape(.rect(cornerRadius: Metrics.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous).strokeBorder(Palette.rule, lineWidth: 0.75))
            .overlay(alignment: .bottomLeading) { StreetMapCredit(map: page.map).padding(12) }
            .overlay(alignment: .topTrailing) {
                MapControlButton(symbol: "arrow.up.left.and.down.right.magnifyingglass", label: "Show all") {
                    page.selection = nil
                    fit(animated: true)
                }
                .padding(8)
            }
            .onAppear {
                page.map.insets = EdgeInsets(top: 24, leading: 48, bottom: 24, trailing: 48)
                guard !page.mapIsPlaced else { return }
                page.mapIsPlaced = true
                DispatchQueue.main.async { fit(animated: false) }
            }
            if page.topic == .stays, let stay = stats.chosenStay(page.selection) {
                FootprintsItemCard(title: stay.place.name, subtitle: facts(stay), color: StayGroupInk.color(stay.group)) { open(stay.stays[0].trip, .stay(stay.stays[0].id)) }
                    .accessibilityHint("Opens the latest stay here")
            } else if let item = stats.item(for: page.selection) {
                FootprintsItemCard(title: item.title, subtitle: item.subtitle, color: item.color) { open(item.trip, item.ref) }
                    .transition(.opacity)
            }
        }
    }

    private func facts(_ p: StayPlace) -> String {
        [p.group == StayGroup.other ? p.stays[0].category.title : p.group, p.place.city, Format.count(p.nights, "night"),
         p.stays.count > 1 ? Format.count(p.stays.count, "stay") : p.stays[0].checkInDay.mediumText].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func focus(_ place: Place) {
        guard place.hasValidCoordinate else { return }
        showMap()
        page.map.fit([MapProjection.project(place.coordinate)], maxZoom: 11)
    }

    private func focusCountry(_ code: String) {
        guard let box = CountryOutline.path(for: code)?.boundingRect else { return }
        showMap()
        page.map.fit([box.origin, CGPoint(x: box.maxX, y: box.maxY)], maxZoom: 7)
    }

    /// Something further down moved the map, so it has to be in view.
    private func showMap() {
        if page.scrollOffset > 120 { withAnimation(.smooth) { position.scrollTo(edge: .top) } }
    }

    private func fit(animated: Bool) {
        let stats = stats
        let markers = stats.mapContent(for: page.topic).allPoints
        let points = page.topic == .countries ? stats.mapPoints : markers
        if points.isEmpty { page.map.showWorld(animated: animated) } else { page.map.fit(points, maxZoom: 5, animated: animated) }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ stats: FootprintsStats) -> some View {
        switch page.topic {
        case .journeys:
            if stats.journeyCount == 0 { nothing("journeys") } else { JourneysPage(stats: stats) { open($0.trip, .journey($0.id)) } }
        case .stays:
            StaysPage(stats: stats, onChoose: focus)
        case .food:
            if stats.diningCount == 0 { nothing("meals") } else { FoodPage(stats: stats) { open($0.trip, .dining($0.id)) } }
        case .places:
            if stats.visitCount == 0 { nothing("places") } else { PlacesPage(stats: stats) { open($0.trip, .visit($0.id)) } }
        case .countries:
            if stats.countryCount == 0 { nothing("countries") } else { CountriesPage(stats: stats, onChoose: focusCountry) }
        }
    }

    private func nothing(_ what: String) -> some View {
        EmptyStatNote(text: year.map { "No \(what) in \(String($0))." } ?? "No \(what) yet.")
    }

    private func subtitle(_ stats: FootprintsStats) -> String {
        switch page.topic {
        case .journeys: "\(Format.count(stats.journeyCount, "journey")) · \(Format.distance(km: stats.totalDistanceKm))"
        case .stays: "\(Format.count(stats.stayCount, "stay")) · \(Format.count(stats.totalNights, "night"))"
        case .food: "\(Format.count(stats.diningCount, "meal")) · \(Format.count(stats.diningCities, "city", "cities"))"
        case .places: "\(Format.count(stats.uniquePlaces, "place")) · \(Format.count(stats.placeCities, "city", "cities"))"
        case .countries: "\(Format.count(stats.countryCount, "country", "countries")) · \(Format.count(stats.cityCount, "city", "cities"))"
        }
    }

    private func open(_ trip: Trip?, _ ref: ItineraryRef) {
        guard let trip else { return }
        // Leave room for the big map, which is why the item opens there. It is lowered first and
        // without animation, out of sight behind the sheet, so the item's page starts at that height.
        panel.detent = .medium
        app.openFromFootprintsPage(.trip(trip.id, item: ref))
    }
}

/// The item chosen on a page. Tapping it opens the item.
private struct FootprintsItemCard: View {
    let title: String
    let subtitle: String
    let color: Color
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Capsule().fill(color).frame(width: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.atlas(.body)).foregroundStyle(Palette.text)
                    Text(subtitle).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.textTertiary)
            }
            .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 11)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .cardBackground()
    }
}

/// All Time and every year with something in it. The choice is shared by Footprints and its sheets.
struct FootprintsYears: View {
    @Binding var year: Int?
    let trips: [Trip]
    /// Text color on a colored background.
    var ink: Color?
    @Environment(AppState.self) private var app

    var body: some View {
        let years = FootprintsCalculator.compute(trips: trips, today: app.today).availableYears
        if !years.isEmpty {
            PanelChipRow(spacing: 20) {
                PanelChip(title: "All Time", isSelected: year == nil, ink: ink) { select(nil) }
                ForEach(years, id: \.self) { y in
                    PanelChip(title: String(y), isSelected: year == y, ink: ink) { select(y) }
                }
            }
            .sensoryFeedback(.selection, trigger: year)
        }
    }

    private func select(_ newYear: Int?) {
        withAnimation(.snappy) { year = newYear }
    }
}

// MARK: - Map

extension FootprintsStats {
    /// One marker for each place, standing for the latest time there.
    func mapContent(for topic: FootprintsTopic) -> MapContent {
        var seen = Set<UUID>()
        func marker(_ place: Place?, _ ref: ItineraryRef, _ symbol: String, _ color: Color) -> MapMarker? {
            guard let place, place.hasValidCoordinate, seen.insert(place.id).inserted else { return nil }
            return MapMarker(id: "f-\(place.id)", target: .item(ref), kind: .poi, point: MapProjection.project(place.coordinate), coordinate: place.coordinate,
                             symbol: symbol, color: color, title: place.name, subtitle: place.locality, cityKey: place.cityKey, cityName: place.city)
        }
        switch topic {
        case .journeys: return mapContent
        case .countries: return MapContent()
        case .stays: return MapContent(markers: stayedPlaces.compactMap { marker($0.place, .stay($0.stays[0].id), $0.stays[0].category.symbol, Palette.stay) })
        case .food: return MapContent(markers: meals.compactMap { marker($0.place, .dining($0.id), $0.place?.diningCategory.symbol ?? "fork.knife", Palette.dining) })
        case .places: return MapContent(markers: visits.compactMap { marker($0.place, .visit($0.id), $0.place?.attractionCategory.symbol ?? "mappin", Palette.place) })
        }
    }

    /// The place whose key was tapped, on the rack or on the map; at first, the latest stay.
    func chosenStay(_ selection: MapTarget?) -> StayPlace? {
        let places = stayedPlaces
        if case .item(.stay(let id)) = selection, let match = places.first(where: { $0.stays[0].id == id }) { return match }
        return places.max { $0.stays[0].checkInDayKey < $1.stays[0].checkInDayKey }
    }

    struct MapItem {
        let ref: ItineraryRef
        let trip: Trip?
        let symbol: String, title: String, subtitle: String
        let color: Color
    }

    func item(for target: MapTarget?) -> MapItem? {
        guard case .item(let ref) = target else { return nil }
        switch ref {
        case .journey(let id):
            return journeys.first { $0.id == id }.map {
                MapItem(ref: ref, trip: $0.trip, symbol: $0.mode.symbol, title: $0.title, subtitle: "\($0.departureDay.mediumText) · \($0.routeText)", color: $0.mode.color)
            }
        case .visit(let id):
            return visits.first { $0.id == id }.map {
                MapItem(ref: ref, trip: $0.trip, symbol: $0.place?.attractionCategory.symbol ?? "mappin", title: $0.name,
                        subtitle: "\($0.day.mediumText) · \($0.place?.city ?? "")", color: Palette.place)
            }
        case .dining(let id):
            return meals.first { $0.id == id }.map {
                MapItem(ref: ref, trip: $0.trip, symbol: $0.place?.diningCategory.symbol ?? "fork.knife", title: $0.name,
                        subtitle: "\($0.day.mediumText) · \($0.place?.city ?? "")", color: Palette.dining)
            }
        case .stay: return nil
        }
    }
}

// MARK: - Journeys

private struct JourneysPage: View {
    let stats: FootprintsStats
    let onOpen: (Journey) -> Void
    @Environment(FootprintsPage.self) private var page

    var body: some View {
        let laps = stats.timesAroundEarth.formatted(.number.precision(.fractionLength(1)))
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { globe; words(laps).fixedSize() }
            VStack(alignment: .leading, spacing: 8) { globe; words(laps) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(laps) times around the Earth" + (stats.timeOnTheWay.map { ", " + $0 } ?? ""))

        let modes = TravelMode.allCases.filter { (stats.journeysByMode[$0] ?? 0) > 0 }
        let mode = page.mode
        let shown = mode.map { m in stats.journeys.filter { $0.mode == m } } ?? stats.journeys
        DetailSection(title: "Past Journeys") {
            VStack(alignment: .leading, spacing: 10) {
                if modes.count > 1 {
                    PanelChipRow(spacing: 20) {
                        PanelChip(title: "All", isSelected: mode == nil) { page.mode = nil }
                        ForEach(modes) { m in
                            PanelChip(title: "\(m.pluralTitle) \(stats.journeysByMode[m] ?? 0)", isSelected: mode == m) { page.mode = m }
                        }
                    }
                    .padding(.horizontal, Metrics.cardPadding)
                    .sensoryFeedback(.selection, trigger: mode)
                }
                ShortList(name: "journeys \(mode?.rawValue ?? "")", items: shown) { items in
                    PanelRows(items: items, dividerInset: 62, onSelect: onOpen) { PastJourneyRow(journey: $0) }
                }
            }
        }
        .onChange(of: modes) { _, modes in
            if let mode, !modes.contains(mode) { page.mode = nil }
        }

        if modes.count > 1 {
            let most = modes.map { stats.distanceByMode[$0] ?? 0 }.max() ?? 0
            DetailSection(title: "How Far") {
                VStack(spacing: 14) {
                    ForEach(modes) { m in
                        BarRow(title: m.pluralTitle, symbol: m.symbol, value: stats.distanceByMode[m] ?? 0, maxValue: most,
                               valueText: Format.distance(km: stats.distanceByMode[m] ?? 0), color: m.color)
                    }
                }
                .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14).cardBackground()
            }
        }
        ranking("Airlines and Operators", stats.topOperators, "journey")
        ranking("Planes", stats.topAircraft, "flight")
        ranking("Airports", stats.topAirports, "flight")
        ranking("Stations", stats.topStations, "train")
    }

    private var globe: some View { GlobeOrbit(laps: stats.timesAroundEarth).frame(width: 150, height: 118) }

    private func words(_ laps: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(laps)×").font(.atlas(.largeTitle, .bold).monospacedDigit())
            Text("around the Earth").font(.subheadline)
            if let time = stats.timeOnTheWay {
                Text(time).font(.footnote).foregroundStyle(Palette.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func ranking(_ title: String, _ items: [RankedItem], _ unit: String) -> some View {
        if !items.isEmpty {
            DetailSection(title: title) {
                ShortList(name: title, items: items) { RankedList(items: $0, limit: .max, unit: { Format.count($0, unit) }) }
            }
        }
    }
}

private struct PastJourneyRow: View {
    let journey: Journey

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(symbol: journey.mode.symbol, color: journey.mode.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(route).font(.atlas(.subheadline)).foregroundStyle(Palette.text).multilineTextAlignment(.leading)
                Text(service).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(1)
                Text(facts).font(.caption.monospacedDigit()).foregroundStyle(Palette.textSecondary).multilineTextAlignment(.leading)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var route: String {
        let from = journey.origin?.city ?? "", to = journey.destination?.city ?? ""
        return from.isEmpty || to.isEmpty || from == to ? journey.routeText : "\(from) to \(to)"
    }

    private var service: String {
        [journey.title, journey.origin?.code != nil && journey.destination?.code != nil ? journey.codeRouteText : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private var facts: String {
        [journey.departureDay.mediumText, journey.duration.map(Format.duration), journey.aircraft.isEmpty ? nil : journey.aircraft]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// A plane flying the distance of every journey around a small globe.
struct GlobeOrbit: View {
    let laps: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flown: Double = 0

    var body: some View {
        OrbitDrawing(laps: flown)
            .onAppear { fly() }
            .onChange(of: laps) { _, _ in fly() }
            .accessibilityHidden(true)
    }

    private func fly() {
        // A great distance would only be a blur, so the plane keeps the last lap and a bit.
        let end = laps > 2 ? 1 + laps.truncatingRemainder(dividingBy: 1) : laps
        guard !reduceMotion else { return flown = end }
        withAnimation(.easeInOut(duration: 1.8)) { flown = end }
    }
}

private struct OrbitDrawing: View, Animatable {
    var laps: Double
    var animatableData: Double {
        get { laps }
        set { laps = newValue }
    }

    var body: some View {
        let symbol = Text(Image(systemName: "airplane")).font(.system(size: 21)).foregroundStyle(Palette.accent)
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2), r = size.height * 0.40
            let tilt = -0.32, a = r * 1.62, b = r * 0.42
            // Starts on the left and passes in front of the globe first.
            func point(_ lap: Double) -> CGPoint {
                let angle = .pi - lap * 2 * .pi, x = cos(angle) * a, y = sin(angle) * b
                return CGPoint(x: center.x + x * cos(tilt) - y * sin(tilt), y: center.y + x * sin(tilt) + y * cos(tilt))
            }
            func arc(_ from: Double, _ to: Double) -> Path {
                var path = Path()
                guard to > from else { return path }
                let steps = max(2, Int((to - from) * 90))
                for i in 0...steps {
                    let p = point(from + (to - from) * Double(i) / Double(steps))
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                return path
            }
            let line = StrokeStyle(lineWidth: 2.5, lineCap: .round), planned = StrokeStyle(lineWidth: 1, dash: [2, 4])
            let covered = min(laps, 1), at = laps.truncatingRemainder(dividingBy: 1)
            func plane() {
                let p = point(at), q = point(at + 0.004)
                context.drawLayer { layer in
                    layer.translateBy(x: p.x, y: p.y)
                    layer.rotate(by: .radians(atan2(q.y - p.y, q.x - p.x)))
                    layer.draw(symbol, at: .zero)
                }
            }
            context.stroke(arc(0.5, 1), with: .color(Palette.textTertiary), style: planned)
            context.stroke(arc(0.5, covered), with: .color(Palette.accent), style: line)
            if at > 0.5 { plane() }

            let globe = CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
            context.fill(Path(ellipseIn: globe), with: .color(Palette.mapOcean))
            context.fill(GlobeLand.path.applying(CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: r, y: r)), with: .color(Palette.footprints.opacity(0.75)))
            context.stroke(Path(ellipseIn: globe), with: .color(Palette.textSecondary), lineWidth: 1)

            context.stroke(arc(0, 0.5), with: .color(Palette.textTertiary), style: planned)
            context.stroke(arc(0, min(covered, 0.5)), with: .color(Palette.accent), style: line)
            if at <= 0.5 { plane() }
        }
    }
}

/// The land on one side of the globe, in a circle of radius 1, drawn from the bundled world map.
private enum GlobeLand {
    static let path: Path = {
        let lat0 = 30.0 * .pi / 180, lon0 = -50.0 * .pi / 180
        var result = Path()
        for country in WorldAtlas.shared.countries {
            var ring: [CGPoint] = [], isVisible = false
            func close() {
                if isVisible, ring.count > 2 { result.addLines(ring); result.closeSubpath() }
                ring = []; isVisible = false
            }
            country.lowDetail.forEach { element in
                let p: CGPoint
                switch element {
                case .move(let to): close(); p = to
                case .line(let to): p = to
                default: return
                }
                let c = MapProjection.unproject(p), lat = c.latitude * .pi / 180, lon = c.longitude * .pi / 180 - lon0
                var x = cos(lat) * sin(lon), y = cos(lat0) * sin(lat) - sin(lat0) * cos(lat) * cos(lon)
                if sin(lat0) * sin(lat) + cos(lat0) * cos(lat) * cos(lon) >= 0 {
                    isVisible = true
                } else {
                    // Behind the globe: held at its edge, so a coastline that turns the corner still closes.
                    let length = max(hypot(x, y), 1e-6)
                    x /= length; y /= length
                }
                ring.append(CGPoint(x: x, y: -y))
            }
            close()
        }
        return result
    }()
}

// MARK: - Stays

private struct StaysPage: View {
    let stats: FootprintsStats
    let onChoose: (Place) -> Void
    @Environment(FootprintsPage.self) private var page

    var body: some View {
        if stats.stayCount > 0 {
            KeyRack(places: stats.stayedPlaces, chosen: stats.chosenStay(page.selection)) { place in
                withAnimation(.snappy) { page.selection = .item(.stay(place.stays[0].id)) }
                onChoose(place.place)
            }
            DetailSection(title: "By Brand") { StayGroupList(groups: stats.stayGroups) }
        }
        if stats.plannedStays > 0 {
            Text(stats.plannedStays == 1 ? "1 planned stay will appear here once you mark it Stayed."
                 : "\(stats.plannedStays) planned stays will appear here once you mark them Stayed.")
                .font(.footnote).foregroundStyle(Palette.textSecondary)
        } else if stats.stayCount == 0 {
            EmptyStatNote(text: "No stays here yet.")
        }
    }
}

/// The board behind a hotel's front desk, with a key for each place. The tag shows the nights.
private struct KeyRack: View {
    let places: [StayPlace]
    let chosen: StayPlace?
    let onChoose: (StayPlace) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(FootprintsPage.self) private var page
    private let limit = 15

    var body: some View {
        let showsAll = page.expanded.contains("keys")
        VStack(spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 96 : 58), spacing: 4, alignment: .top)], spacing: 14) {
                ForEach(showsAll ? places : Array(places.prefix(limit))) { place in
                    RoomKey(place: place, isChosen: place.id == chosen?.id) { onChoose(place) }
                }
            }
            if places.count > limit {
                Button(showsAll ? "Show Fewer" : "Show All \(places.count) Keys") { withAnimation(.snappy) { page.toggle("keys") } }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.onNight)
                    .buttonStyle(.plain).padding(.vertical, 6)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 14)
        .background(Palette.wood, in: .rect(cornerRadius: Metrics.corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner - 4, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1).padding(4))
    }
}

private struct RoomKey: View {
    let place: StayPlace
    let isChosen: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swings = 0

    var body: some View {
        Button {
            swings += 1
            onTap()
        } label: {
            VStack(spacing: 3) {
                VStack(spacing: -3) {
                    Circle().strokeBorder(Color(red: 0.87, green: 0.72, blue: 0.40), lineWidth: 2.5).frame(width: 15, height: 15)
                    Rectangle().fill(Color(red: 0.87, green: 0.72, blue: 0.40)).frame(width: 2.5, height: 9)
                    Text("\(place.nights)")
                        .font(.system(size: 15, weight: .bold, design: .serif).monospacedDigit())
                        .foregroundStyle(Color(red: 0.15, green: 0.19, blue: 0.17))
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .frame(width: 28, height: 36)
                        .background(StayGroupInk.color(place.group), in: .rect(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white, lineWidth: isChosen ? 2.5 : 0))
                }
                .phaseAnimator(reduceMotion ? [0.0] : [0, 16, -12, 7, -3, 0], trigger: swings) { key, angle in
                    key.rotationEffect(.degrees(angle), anchor: .top)
                        .overlay(alignment: .top) { Circle().fill(Color(red: 0.93, green: 0.88, blue: 0.80)).frame(width: 5, height: 5).offset(y: 1) }
                } animation: { _ in .easeInOut(duration: 0.13) }
                Text(place.place.city).font(.caption2).foregroundStyle(Palette.onNight).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: swings)
        .accessibilityLabel("\(place.place.name), \(place.group == StayGroup.other ? "" : place.group + ", ")\(Format.count(place.nights, "night"))")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// One row for each hotel group, naming the places behind it.
struct StayGroupList: View {
    let groups: [StayGroup]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(groups) { group in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(StayGroupInk.color(group.name)).strokeBorder(Palette.textTertiary, lineWidth: 0.5)
                        .frame(width: 14, height: 18).frame(width: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(group.name).font(.atlas(.subheadline))
                        Text(group.places.map(\.place.name).joined(separator: ", ")).font(.caption).foregroundStyle(Palette.textSecondary).lineLimit(2)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Format.count(group.stays, "stay")).font(.subheadline.monospacedDigit())
                        Text(Format.count(group.nights, "night")).font(.caption.monospacedDigit())
                    }
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize()
                }
                .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 9)
                .accessibilityElement(children: .combine)
                if group.id != groups.last?.id { RuleLine().padding(.leading, 50) }
            }
        }
        .cardBackground()
    }
}

// MARK: - Food

private struct FoodPage: View {
    let stats: FootprintsStats
    let onOpen: (DiningVisit) -> Void

    var body: some View {
        FoodReceipt(stats: stats).frame(maxWidth: .infinity)
        if !stats.favoriteRestaurants.isEmpty {
            DetailSection(title: "Favorite Restaurants") {
                ShortList(name: "favorites", items: stats.favoriteRestaurants) { FavoriteRows(items: $0) }
            }
        }
        DetailSection(title: "Every Meal") {
            ShortList(name: "meals", items: stats.meals) { meals in
                PanelRows(items: meals, dividerInset: 62, onSelect: onOpen) { meal in
                    HStack(spacing: 12) {
                        CategoryIcon(symbol: meal.place?.diningCategory.symbol ?? "fork.knife", color: Palette.dining)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meal.name).font(.atlas(.subheadline)).foregroundStyle(Palette.text).multilineTextAlignment(.leading)
                            Text([meal.place?.cuisine, meal.place?.city, meal.day.mediumText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(Palette.textSecondary).multilineTextAlignment(.leading)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Every meal so far on one bill, which adds up kinds of food instead of prices.
private struct FoodReceipt: View {
    let stats: FootprintsStats
    private let limit = 8

    var body: some View {
        let shown = stats.cuisines.prefix(limit), rest = stats.cuisines.dropFirst(limit)
        VStack(spacing: 7) {
            Text("The Bill").font(.atlas(.title3, .bold))
            if let first = stats.meals.last?.day, let last = stats.meals.first?.day {
                Text(first == last ? first.mediumText : "\(first.mediumText) – \(last.mediumText)").font(.caption.monospaced()).foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
            }
            dashes
            ForEach(shown) { line($0.title, $0.count) }
            if !rest.isEmpty { line("\(rest.count) more", rest.reduce(0) { $0 + $1.count }) }
            dashes
            line("Total", stats.diningCount).fontWeight(.bold)
            Text("Please come again").font(.atlas(.footnote, .medium).italic()).foregroundStyle(Palette.textSecondary).padding(.top, 8)
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 26)
        .frame(maxWidth: 300)
        .background {
            TornPaper().fill(Palette.card).stroke(Palette.rule, lineWidth: 0.75)
                .shadow(color: .black.opacity(0.10), radius: 5, y: 2)
        }
    }

    private var dashes: some View {
        Line().stroke(Palette.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 3])).frame(height: 1).padding(.vertical, 4).accessibilityHidden(true)
    }

    private func line(_ title: String, _ count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).multilineTextAlignment(.leading)
            Spacer(minLength: 12)
            Text("\(count)")
        }
        .font(.subheadline.monospaced())
        .accessibilityElement(children: .combine)
    }

    private nonisolated struct Line: Shape {
        func path(in rect: CGRect) -> Path { Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) } }
    }

    /// Straight sides and a bottom edge torn off the roll.
    private nonisolated struct TornPaper: Shape {
        func path(in rect: CGRect) -> Path {
            let teeth = max(6, Int(rect.width / 14)), step = rect.width / CGFloat(teeth)
            return Path { p in
                p.move(to: rect.origin)
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                for i in 0..<teeth {
                    let right = rect.maxX - CGFloat(i) * step
                    p.addLine(to: CGPoint(x: right - step / 2, y: rect.maxY - 7))
                    p.addLine(to: CGPoint(x: right - step, y: rect.maxY))
                }
                p.closeSubpath()
            }
        }
    }
}

private struct FavoriteRows: View {
    let items: [RankedItem]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                HStack {
                    Image(systemName: "heart.fill").foregroundStyle(Palette.dining).font(.caption)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title).font(.atlas(.subheadline))
                        Text(item.subtitle ?? "").font(.caption).foregroundStyle(Palette.textSecondary)
                    }
                    Spacer()
                    if item.value > 0 { RatingView(rating: Int(item.value)) }
                }
                .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 9)
                .accessibilityElement(children: .combine)
                if item.id != items.last?.id { RuleLine().padding(.leading, 40) }
            }
        }
        .cardBackground()
    }
}

// MARK: - Places

private struct PlacesPage: View {
    let stats: FootprintsStats
    let onOpen: (Visit) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ShortList(name: "stamps", items: stamps, limit: 12, unit: "Stamps") { stamps in
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 150 : 100), spacing: 10)], spacing: 10) {
                ForEach(stamps) { stamp in
                    Button { onOpen(stamp.latest) } label: { StampView(stamp: stamp) }
                        .buttonStyle(.plain)
                }
            }
        }
        if !stats.placeCategories.isEmpty {
            let most = Double(stats.placeCategories.map(\.count).max() ?? 1)
            DetailSection(title: "By Kind") {
                VStack(spacing: 12) {
                    ForEach(stats.placeCategories) { item in
                        BarRow(title: item.title, symbol: item.subtitle, value: Double(item.count), maxValue: most, valueText: "\(item.count)",
                               color: (AttractionCategory(rawValue: item.id) ?? .other).stampColor)
                    }
                }
                .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14).cardBackground()
            }
        }
    }

    /// One stamp for each place, the latest first.
    private var stamps: [Stamp] {
        var order: [UUID] = [], byPlace: [UUID: Stamp] = [:]
        for visit in stats.visits {
            guard let place = visit.place else { continue }
            if byPlace[place.id] == nil {
                order.append(place.id)
                byPlace[place.id] = Stamp(id: place.id, latest: visit, category: place.attractionCategory)
            } else {
                byPlace[place.id]?.count += 1
            }
        }
        return order.compactMap { byPlace[$0] }
    }

    struct Stamp: Identifiable {
        let id: UUID
        let latest: Visit
        let category: AttractionCategory
        var count = 1
    }

    private struct StampView: View {
        let stamp: Stamp

        var body: some View {
            VStack(spacing: 6) {
                Image(systemName: stamp.category.symbol).font(.system(size: 30)).frame(height: 40)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Text(stamp.latest.name).font(.atlas(.caption)).lineLimit(3).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                Text(stamp.latest.place?.city ?? "").font(.caption2).lineLimit(1).minimumScaleFactor(0.7).opacity(0.9)
            }
            .foregroundStyle(Palette.onColor)
            .padding(.horizontal, 6).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 124, maxHeight: .infinity)
            .background(stamp.category.stampColor, in: .rect(cornerRadius: 6))
            .overlay(alignment: .topTrailing) {
                if stamp.count > 1 { Text("×\(stamp.count)").font(.caption2.weight(.bold)).foregroundStyle(Palette.onColor).padding(5) }
            }
            .padding(6)
            .background { StampEdge(tooth: 5).fill(Palette.stampPaper).shadow(color: .black.opacity(0.22), radius: 1.5, y: 1) }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Countries

private struct CountriesPage: View {
    let stats: FootprintsStats
    let onChoose: (String) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ForEach(stats.countries) { country in
                let cities = stats.citiesByCountry[country.id] ?? []
                Button { onChoose(country.id) } label: {
                    HStack(spacing: 16) {
                        CountryShape(code: country.id).fill(Palette.footprints)
                            .frame(width: 84, height: 76)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(country.title).font(.atlas(.headline)).foregroundStyle(Palette.text)
                            Text(Format.count(cities.count, "city", "cities")).font(.subheadline).foregroundStyle(Palette.footprints)
                            Text(cities.joined(separator: " · ")).font(.caption).foregroundStyle(Palette.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .cardBackground()
                .accessibilityElement(children: .combine)
                .accessibilityHint("Shows it on the map")
            }
        }
        if !stats.transitStops.isEmpty {
            Label("Only changed planes or trains: \(stats.transitStops.map(\.title).joined(separator: ", "))", systemImage: "arrow.triangle.swap")
                .font(.footnote).foregroundStyle(Palette.textSecondary)
        }
    }
}

// MARK: - Shared

/// The first few items, with a button that shows the rest.
private struct ShortList<Item: Identifiable, Content: View>: View {
    /// Remembers, by this name, whether everything is shown.
    let name: String
    let items: [Item]
    var limit = 5
    var unit = ""
    @ViewBuilder let content: ([Item]) -> Content
    @Environment(FootprintsPage.self) private var page

    var body: some View {
        let showsAll = page.expanded.contains(name)
        VStack(spacing: 8) {
            content(showsAll ? items : Array(items.prefix(limit)))
            if items.count > limit {
                Button { withAnimation(.snappy) { page.toggle(name) } } label: {
                    Text(showsAll ? "Show Fewer" : "Show All \(items.count)\(unit.isEmpty ? "" : " " + unit)")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.footprints)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
