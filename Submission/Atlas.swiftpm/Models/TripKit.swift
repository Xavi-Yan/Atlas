import Foundation
import SwiftData

// What a traveler carries besides the plan: documents and lists.

nonisolated enum DocumentKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case boardingPass, ticket, booking, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .boardingPass: "Boarding Pass"
        case .ticket: "Ticket"
        case .booking: "Booking"
        case .other: "Document"
        }
    }

    var symbol: String {
        switch self {
        case .boardingPass: "airplane.circle"
        case .ticket: "ticket"
        case .booking: "doc.text"
        case .other: "doc"
        }
    }
}

/// A document in the travel wallet. The file itself is kept by `WalletStore`, encrypted by iOS and
/// outside the database, so this record never holds what the document says.
@Model
final class WalletDocument {
    @Attribute(.unique) var id: UUID = UUID()
    var title: String = ""
    var kindRaw: String = DocumentKind.other.rawValue
    var isImage: Bool = false
    /// Set for the drawn examples in the sample trip, which have no file.
    var sampleKey: String?
    var createdAt: Date = Date()

    var trip: Trip?
    var journey: Journey?
    var stay: Stay?
    var visit: Visit?
    var diningVisit: DiningVisit?

    init(title: String, kind: DocumentKind, isImage: Bool, sampleKey: String? = nil) {
        self.id = UUID()
        self.title = title
        self.kindRaw = kind.rawValue
        self.isImage = isImage
        self.sampleKey = sampleKey
        self.createdAt = .now
    }

    var kind: DocumentKind {
        get { DocumentKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    /// The item it belongs to, or nil for the whole trip.
    var itemTitle: String? { journey?.title ?? stay?.name ?? visit?.name ?? diningVisit?.name }
}

nonisolated enum TripList: String, CaseIterable, Codable, Identifiable, Sendable {
    case before, pack
    var id: String { rawValue }
    var title: String { self == .before ? "Before You Go" : "Pack" }
}

/// One line of a trip's lists.
@Model
final class ListItem {
    @Attribute(.unique) var id: UUID = UUID()
    var title: String = ""
    var listRaw: String = TripList.pack.rawValue
    var isDone: Bool = false
    var order: Int = 0
    var trip: Trip?

    init(title: String, list: TripList, order: Int) {
        self.id = UUID()
        self.title = title
        self.listRaw = list.rawValue
        self.order = order
    }

    var list: TripList { TripList(rawValue: listRaw) ?? .pack }
}

extension Trip {
    func items(in list: TripList) -> [ListItem] {
        listItems.filter { $0.list == list }.sorted { $0.order < $1.order }
    }

    var reminders: ReminderSettings {
        get { JSONCoding.decode(ReminderSettings.self, from: remindersData) ?? ReminderSettings() }
        set { remindersData = JSONCoding.encode(newValue) }
    }

    /// Countries the traveler spends time in, in order. Airports on the way don't count.
    var visitedCountryCodes: [String] {
        let places = stays.filter { $0.bookingStatus != .cancelled }.sorted { $0.checkInDay < $1.checkInDay }.compactMap(\.place)
            + visits.sorted { $0.day < $1.day }.compactMap(\.place) + diningVisits.sorted { $0.day < $1.day }.compactMap(\.place)
        var seen = Set<String>()
        return (destinations.map(\.countryCode) + places.map(\.countryCode)).map { $0.uppercased() }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
