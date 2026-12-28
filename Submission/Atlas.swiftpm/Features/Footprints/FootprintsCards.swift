import SwiftUI

/// The pages behind the cards on Footprints.
nonisolated enum FootprintsTopic: String, CaseIterable, Hashable {
    case journeys, stays, food, places, countries, trips

    var title: String { rawValue.capitalized }
}

// MARK: - Front page

/// One card for each part of a travel history: a number, a graph and a way in.
struct FootprintsCards: View {
    let stats: FootprintsStats
    let onOpen: (FootprintsTopic) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 12) {
            if stats.journeyCount > 0 { journeys }
            if stats.stayCount > 0 { stays }
            if stats.diningCount > 0 { food }
            if stats.countryCount > 0 { countries }
            let pair = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            pair {
                if stats.visitCount > 0 { places }
                if !stats.completedTrips.isEmpty { trips }
            }
        }
    }

    private var journeys: some View {
        FootprintCard(title: "Journeys", value: Format.distance(km: stats.totalDistanceKm),
                      lines: [Format.count(stats.journeyCount, "journey"), stats.timeOnTheWay],
                      action: "All Journeys", fill: Palette.brick, ink: Palette.onNight,
                      graphText: DistanceBars.spoken(stats.distanceBars), onOpen: { onOpen(.journeys) }) {
            DistanceBars(bars: stats.distanceBars, ink: Palette.onNight)
        }
    }

    private var stays: some View {
        let windows = HotelWindows(groups: stats.stayGroups)
        return FootprintCard(title: "Stays", value: Format.count(stats.totalNights, "night"),
                             lines: [windows.nightsPerWindow > 1 ? "One window for every \(windows.nightsPerWindow)" : "One window for each"],
                             action: "All Stays", fill: Palette.night, ink: Palette.onNight,
                             graphText: stats.stayGroups.map { "\($0.name), \(Format.count($0.nights, "night"))" }.joined(separator: ". "),
                             onOpen: { onOpen(.stays) }) {
            HotelFacade(windows: windows)
        } legend: {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(stats.stayGroups.prefix(6)) { group in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(StayGroupInk.color(group.name)).frame(width: 10, height: 10)
                        Text("\(group.name) \(group.nights)").font(.caption.monospacedDigit())
                    }
                }
            }
        }
    }

    private var food: some View {
        FootprintCard(title: "Food", value: Format.count(stats.diningCount, "meal"),
                      lines: [Format.count(stats.cuisines.count, "kind") + " of food"],
                      action: "All Food", graphText: stats.cuisines.prefix(4).map { "\($0.title), \($0.count)" }.joined(separator: ". "),
                      onOpen: { onOpen(.food) }) {
            PlateStacks(cuisines: Array(stats.cuisines.prefix(typeSize >= .xxLarge ? 3 : 4)))
        }
    }

    private var countries: some View {
        FootprintCard(title: "Countries", value: Format.count(stats.countryCount, "country", "countries"),
                      lines: [Format.count(stats.cityCount, "city", "cities")],
                      action: "All Countries", fill: Palette.forest, ink: Palette.onNight, stacksGraph: true,
                      graphText: stats.countries.prefix(4).map(\.title).joined(separator: ", "), onOpen: { onOpen(.countries) }) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(stats.countries.prefix(4)) { country in
                    VStack(spacing: 6) {
                        CountryShape(code: country.id).fill(Palette.onNight.opacity(0.88)).frame(height: 50)
                        Text("\(CountryShape.shortName(country.id)) \(stats.citiesByCountry[country.id]?.count ?? 0)")
                            .font(.caption).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: stats.countries.count < 4 ? 78 : .infinity)
                }
            }
        }
    }

    private var places: some View {
        FootprintCard(title: "Places", value: "\(stats.uniquePlaces) seen", action: "All Places", stacksGraph: true,
                      graphText: stats.placeCategories.prefix(3).map { "\($0.title), \($0.count)" }.joined(separator: ". "),
                      onOpen: { onOpen(.places) }) {
            HStack(spacing: 6) {
                ForEach(stats.placeCategories.prefix(3)) { item in
                    let category = AttractionCategory(rawValue: item.id) ?? .other
                    Image(systemName: category.symbol).font(.system(size: 13)).foregroundStyle(Palette.onColor)
                        .frame(width: 32, height: 38)
                        .background(category.stampColor)
                        .padding(3)
                        .background { StampEdge(tooth: 3).fill(Palette.stampPaper).shadow(color: .black.opacity(0.22), radius: 1, y: 0.5) }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }

    private var trips: some View {
        FootprintCard(title: "Trips", value: Format.count(stats.completedTrips.count, "trip"), action: "All Trips", stacksGraph: true,
                      graphText: stats.completedTrips.first.map { "Latest, \($0.name)" } ?? "", onOpen: { onOpen(.trips) }) {
            if let latest = stats.completedTrips.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Latest").font(.caption).foregroundStyle(Palette.textSecondary)
                    Text(latest.name).font(.atlas(.footnote)).lineLimit(2).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            }
        }
    }
}

/// The whole card is one button, so there is nothing small to aim at.
struct FootprintCard<Graph: View, Legend: View>: View {
    let title: String
    let value: String
    var lines: [String?] = []
    let action: String
    var fill: Color = Palette.card
    var ink: Color = Palette.text
    /// Puts the graph under the number instead of beside it.
    var stacksGraph = false
    /// What the graph shows, for VoiceOver.
    let graphText: String
    let onOpen: () -> Void
    @ViewBuilder var graph: Graph
    @ViewBuilder var legend: Legend

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let lines = lines.compactMap { $0 }
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                let layout = stacksGraph || typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
                layout {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.footnote.weight(.medium)).foregroundStyle(ink.opacity(0.86))
                        Text(value)
                            .font(.atlas(stacksGraph ? .title2 : .title, .bold).monospacedDigit())
                            .contentTransition(.numericText())
                            .lineLimit(1).minimumScaleFactor(0.6)
                        ForEach(lines, id: \.self) { Text($0).font(.footnote).foregroundStyle(ink.opacity(0.86)) }
                        legend.padding(.top, 6)
                    }
                    .frame(maxWidth: .infinity, maxHeight: stacksGraph || typeSize.isAccessibilitySize ? nil : .infinity, alignment: .topLeading)
                    graph
                }
                Rectangle().fill(ink.opacity(0.22)).frame(height: 0.75)
                HStack {
                    Text(action).font(.atlas(.subheadline)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
            }
            .foregroundStyle(ink)
            .padding(14)
            .background(fill, in: .rect(cornerRadius: Metrics.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous).strokeBorder(Palette.rule.opacity(fill == Palette.card ? 1 : 0), lineWidth: 0.75))
            .contentShape(.rect)
        }
        .buttonStyle(FootprintCardStyle())
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(([title, value] + lines + [graphText]).filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityHint("Opens the details")
    }
}

extension FootprintCard where Legend == EmptyView {
    init(title: String, value: String, lines: [String?] = [], action: String, fill: Color = Palette.card, ink: Color = Palette.text,
         stacksGraph: Bool = false, graphText: String, onOpen: @escaping () -> Void, @ViewBuilder graph: () -> Graph) {
        self.init(title: title, value: value, lines: lines, action: action, fill: fill, ink: ink, stacksGraph: stacksGraph,
                  graphText: graphText, onOpen: onOpen, graph: graph) { EmptyView() }
    }
}

private struct FootprintCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Graphs

struct DistanceBars: View {
    let bars: [DistanceBar]
    let ink: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest sizes the graph has the card's full width, so it grows with the text.
        let scale: CGFloat = typeSize.isAccessibilitySize ? 1.7 : 1
        let most = max(bars.map(\.km).max() ?? 0, 1)
        // Twelve months have no room for a number each.
        let showsNumbers = bars.count <= 4
        HStack(alignment: .bottom, spacing: (showsNumbers ? 10 : 3) * scale) {
            ForEach(bars) { bar in
                VStack(spacing: 3) {
                    if showsNumbers { Text(Format.distanceNumber(km: bar.km)).font(.system(size: 10.5 * scale).monospacedDigit()).fixedSize() }
                    Rectangle().fill(ink.opacity(bar.km > 0 ? 0.85 : 0.35))
                        .frame(height: bar.km > 0 ? max(3, 62 * scale * bar.km / most) : 1)
                    Text(bar.label).font(.system(size: (bars.count > 6 ? 9 : 10.5) * scale).monospacedDigit()).fixedSize()
                }
                .frame(width: (showsNumbers ? 36 : bars.count > 6 ? 10 : 25) * scale)
            }
        }
        .accessibilityHidden(true)
    }

    static func spoken(_ bars: [DistanceBar]) -> String {
        let months = Calendar.current.standaloneMonthSymbols
        return bars.filter { $0.km > 0 }
            .map { "\($0.id <= 12 ? months[$0.id - 1] : $0.label), \(Format.distance(km: $0.km))" }.joined(separator: ". ")
    }
}

/// A fixed color for each hotel group, shared by the windows, the key tags and the list.
enum StayGroupInk {
    static func color(_ group: String) -> Color {
        switch group {
        case "Marriott": Color(red: 0.95, green: 0.64, blue: 0.56)
        case "Hilton": Color(red: 0.58, green: 0.76, blue: 0.93)
        case "Hyatt": Color(red: 0.78, green: 0.70, blue: 0.94)
        case "IHG": Color(red: 0.55, green: 0.80, blue: 0.66)
        case "Accor": Color(red: 0.51, green: 0.82, blue: 0.83)
        case "Airbnb": Color(red: 0.93, green: 0.62, blue: 0.76)
        default: Color(red: 0.97, green: 0.85, blue: 0.56)
        }
    }
}

struct HotelFacade: View {
    let windows: HotelWindows

    private let wall = Color(red: 0.49, green: 0.36, blue: 0.08), trim = Color(red: 0.87, green: 0.72, blue: 0.40), dark = Color(red: 0.23, green: 0.17, blue: 0.05)

    var body: some View {
        let size: CGFloat = windows.columns == 5 ? 14 : windows.columns == 6 ? 12 : 9
        VStack(spacing: 0) {
            Text("Hotel").font(.system(size: 11, weight: .bold, design: .serif)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 2)
                .background(Color(red: 0.65, green: 0.24, blue: 0.17))
            Rectangle().fill(trim).frame(width: 132, height: 6)
            VStack(spacing: size * 0.5) {
                ForEach(0..<windows.rows, id: \.self) { row in
                    HStack(spacing: size * 0.45) {
                        ForEach(0..<windows.columns, id: \.self) { column in
                            let index = row * windows.columns + column
                            Rectangle().fill(index < windows.lit.count ? StayGroupInk.color(windows.lit[index]) : dark)
                                .frame(width: size, height: size * 1.2)
                        }
                    }
                }
                UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9).fill(dark).frame(width: 18, height: 20)
            }
            .padding(.top, 8)
            .frame(width: 122)
            .background(wall)
        }
        .accessibilityHidden(true)
    }
}

/// A stack of plates for each kind of food, one plate for each meal.
struct PlateStacks: View {
    let cuisines: [RankedItem]

    var body: some View {
        let most = cuisines.map(\.count).max() ?? 0
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(cuisines) { cuisine in
                VStack(spacing: 3) {
                    Text("\(cuisine.count)").font(.caption2.weight(.semibold).monospacedDigit())
                    VStack(spacing: -5) {
                        ForEach(0..<PlateStack.plates(for: cuisine.count, most: most), id: \.self) { plate in
                            ZStack {
                                Ellipse().fill(Palette.dining)
                                Ellipse().inset(by: 2.5).stroke(Palette.onColor.opacity(0.55), lineWidth: 1)
                            }
                            .overlay(Ellipse().stroke(Palette.card, lineWidth: 1))
                            .frame(width: 38, height: 13)
                            .zIndex(Double(-plate))
                        }
                    }
                    Text(cuisine.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Palette.textSecondary)
                }
                .frame(width: 46)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

nonisolated struct CountryShape: Shape {
    private let outline: Path?

    @MainActor init(code: String) { outline = CountryOutline.path(for: code) }

    func path(in rect: CGRect) -> Path {
        guard let outline else {
            // Too small for the map: a dot, as an atlas would draw it.
            return Path(ellipseIn: CGRect(x: rect.midX - 5, y: rect.midY - 5, width: 10, height: 10))
        }
        let box = outline.boundingRect
        guard box.width > 0, box.height > 0 else { return Path() }
        let scale = min(rect.width / box.width, rect.height / box.height)
        return outline.applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: scale, y: scale)
            .translatedBy(x: -box.midX, y: -box.midY))
    }

    static func shortName(_ code: String) -> String {
        switch code {
        case "US": "US"
        case "GB": "UK"
        default: Locale.current.localizedString(forRegionCode: code) ?? code
        }
    }
}

extension AttractionCategory {
    var stampColor: Color {
        switch self {
        case .landmark: Palette.place
        case .museum: Palette.stay
        case .park, .nature: Palette.train
        case .historicSite: Palette.dining
        case .shopping: Palette.accent
        case .entertainment: Palette.ferry
        case .other: Palette.road
        }
    }
}

/// The perforated edge of a postage stamp.
nonisolated struct StampEdge: Shape {
    var tooth: CGFloat = 4

    func path(in rect: CGRect) -> Path {
        var holes = Path()
        func punch(_ x: CGFloat, _ y: CGFloat) { holes.addEllipse(in: CGRect(x: x - tooth / 2, y: y - tooth / 2, width: tooth, height: tooth)) }
        let across = max(2, Int(rect.width / (tooth * 1.8))), down = max(2, Int(rect.height / (tooth * 1.8)))
        for i in 0...across {
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(across)
            punch(x, rect.minY); punch(x, rect.maxY)
        }
        for i in 0...down {
            let y = rect.minY + rect.height * CGFloat(i) / CGFloat(down)
            punch(rect.minX, y); punch(rect.maxX, y)
        }
        return Path(rect).subtracting(holes)
    }
}
