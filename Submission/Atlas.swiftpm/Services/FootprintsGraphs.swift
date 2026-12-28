import SwiftUI

// What the graphs on the Footprints cards show, worked out apart from how they are drawn.

/// Distance in one year, or in one month when a single year is chosen.
struct DistanceBar: Identifiable, Equatable {
    let id: Int
    let label: String
    let km: Double
}

extension FootprintsStats {
    /// Up to the last six years with nothing left out in between, or the twelve months of `year`.
    var distanceBars: [DistanceBar] {
        var km: [Int: Double] = [:]
        for j in journeys { km[year == nil ? j.departureDay.year : j.departureDay.month, default: 0] += j.effectiveDistanceKm ?? 0 }
        if year != nil {
            let letters = Calendar.current.veryShortStandaloneMonthSymbols
            return (1...12).map { DistanceBar(id: $0, label: letters[$0 - 1], km: km[$0] ?? 0) }
        }
        guard let first = km.keys.min(), let last = km.keys.max() else { return [] }
        return (max(first, last - 5)...last).map { DistanceBar(id: $0, label: String($0), km: km[$0] ?? 0) }
    }

    var timesAroundEarth: Double { totalDistanceKm / 40_075 }

    /// "93 hours", or "Over 7 hours" when some journeys, such as drives, have no times saved.
    var timeOnTheWay: String? {
        guard timeInTransit > 0 else { return nil }
        let hours = Int(timeInTransit / 3600), time = hours > 0 ? Format.count(hours, "hour") : Format.duration(timeInTransit)
        return (journeys.contains { $0.duration == nil } ? "Over \(time)" : time) + " on the way"
    }

    var stayedPlaces: [StayPlace] { stayGroups.flatMap(\.places) }
}

/// The lit windows of the hotel on the Stays card: one for each night, colored by hotel group.
struct HotelWindows: Equatable {
    static let most = 48

    /// The group behind each lit window, in the order of the groups.
    let lit: [String]
    /// More than one only when there are too many nights to draw.
    let nightsPerWindow: Int
    let columns: Int

    var rows: Int { max(1, (lit.count + columns - 1) / columns) }

    init(groups: [StayGroup]) {
        let nights = groups.reduce(0) { $0 + $1.nights }
        let per = max(1, Int((Double(nights) / Double(Self.most)).rounded(.up)))
        // A group with any night keeps at least one window.
        lit = groups.flatMap { group in
            Array(repeating: group.name, count: group.nights == 0 ? 0 : max(1, Int((Double(group.nights) / Double(per)).rounded())))
        }
        nightsPerWindow = per
        columns = lit.count <= 20 ? 5 : lit.count <= 36 ? 6 : 8
    }
}

/// How many plates to stack for a number of meals, so the tallest stack still fits.
enum PlateStack {
    static let tallest = 7

    static func plates(for count: Int, most: Int) -> Int {
        guard count > 0 else { return 0 }
        return most <= tallest ? count : max(1, Int((Double(count * tallest) / Double(most)).rounded()))
    }
}

/// A country's outline without its faraway territories, so that France isn't a speck beside French Guiana.
enum CountryOutline {
    private static var cache: [String: Path] = [:]

    /// In the map's projected coordinates; nil when the map has no shape for the country.
    static func path(for code: String) -> Path? {
        if let path = cache[code] { return path }
        var rings: [(path: Path, bounds: CGRect)] = []
        for country in WorldAtlas.shared.shapes(for: code) {
            var ring = Path()
            country.highDetail.forEach { element in
                if case .move = element, !ring.isEmpty {
                    rings.append((ring, ring.boundingRect))
                    ring = Path()
                }
                switch element {
                case .move(let p): ring.move(to: p)
                case .line(let p): ring.addLine(to: p)
                case .closeSubpath: ring.closeSubpath()
                default: break
                }
            }
            if !ring.isEmpty { rings.append((ring, ring.boundingRect)) }
        }
        guard let main = rings.max(by: { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }) else { return nil }
        // Islands join when they are close to what is already there, so whole archipelagos stay together.
        let reach = max(main.bounds.width, main.bounds.height) * 0.12
        var result = Path(), area = main.bounds, rest = rings, grew = true
        while grew {
            grew = false
            rest.removeAll { ring in
                guard gap(area, ring.bounds) <= reach else { return false }
                result.addPath(ring.path)
                area = area.union(ring.bounds)
                grew = true
                return true
            }
        }
        cache[code] = result
        return result
    }

    private static func gap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        hypot(max(0, max(a.minX - b.maxX, b.minX - a.maxX)), max(0, max(a.minY - b.maxY, b.minY - a.maxY)))
    }
}
