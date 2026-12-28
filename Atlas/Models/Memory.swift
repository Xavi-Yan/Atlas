import Foundation
import SwiftData

/// A travel memory attached to a trip and optionally to one of its records.
@Model
final class Memory {
    @Attribute(.unique) var id: UUID = UUID()
    var title: String = ""
    var text: String = ""
    var dayKey: String = ""
    var isFavorite: Bool = false
    var locationName: String?
    var latitude: Double?
    var longitude: Double?
    var createdAt: Date = Date()

    var trip: Trip?
    var journey: Journey?
    var stay: Stay?
    var visit: Visit?
    var diningVisit: DiningVisit?

    @Relationship(deleteRule: .cascade, inverse: \MediaAsset.memory) var media: [MediaAsset] = []

    init(title: String, text: String, day: DayKey) {
        self.id = UUID()
        self.title = title
        self.text = text
        self.dayKey = day.string
        self.createdAt = .now
    }
}

extension Memory {
    var day: DayKey {
        get { DayKey(dayKey) ?? DayKey.today() }
        set { dayKey = newValue.string }
    }

    /// Photos without a date wait under "Unsorted" until they are given a day.
    var isUndated: Bool { dayKey.isEmpty }

    /// In the order they were taken, as far as that is known.
    var sortedMedia: [MediaAsset] { media.sorted { ($0.takenLocal ?? "9", $0.createdAt) < ($1.takenLocal ?? "9", $1.createdAt) } }

    /// The flight, stay, place or meal this memory belongs to.
    var record: ItineraryRef? {
        journey.map { .journey($0.id) } ?? stay.map { .stay($0.id) } ?? visit.map { .visit($0.id) } ?? diningVisit.map { .dining($0.id) }
    }

    /// Name of the record this memory is attached to.
    var contextTitle: String? {
        journey?.title ?? stay?.name ?? visit?.name ?? diningVisit?.name
    }

    var contextSymbol: String {
        journey?.mode.symbol ?? stay?.category.symbol ?? visit?.place?.attractionCategory.symbol ?? diningVisit?.place?.diningCategory.symbol ?? "calendar"
    }

    var coordinate: GeoCoordinate? {
        guard let latitude, let longitude else { return nil }
        let c = GeoCoordinate(latitude, longitude)
        return c.isValid ? c : nil
    }

    /// Minutes after midnight, where the memory happened: when its record starts, or when its first photo was taken.
    var minuteOfDay: Int? {
        func minutes(_ date: Date?, _ zone: TimeZone) -> Int? {
            guard let date else { return nil }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let c = calendar.dateComponents([.hour, .minute], from: date)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
        return minutes(visit?.time, visit?.timeZone ?? .current) ?? minutes(diningVisit?.time, diningVisit?.timeZone ?? .current)
            ?? (journey?.departureDay == day ? minutes(journey?.departureTime, journey?.departureTimeZone ?? .current) : nil)
            ?? (journey?.arrivalDay == day ? minutes(journey?.arrivalTime, journey?.arrivalTimeZone ?? .current) : nil)
            ?? sortedMedia.first?.takenLocal.flatMap { PhotoStamp(takenLocal: $0).minute }
    }
}

nonisolated enum MediaKind: String, Codable, Sendable {
    /// Procedurally drawn sample artwork shipped with the app (no image files needed).
    case artwork
    /// A photo the user imported with PhotosPicker, stored as JPEG data.
    case photo
}

@Model
final class MediaAsset {
    @Attribute(.unique) var id: UUID = UUID()
    var kindRaw: String = MediaKind.photo.rawValue
    var artworkKey: String?
    @Attribute(.externalStorage) var imageData: Data?
    var caption: String = ""
    var createdAt: Date = Date()
    /// When a photo was taken, as the clock read there: "2025-10-27 18:04:10". Optional, so memories
    /// saved by earlier versions still open.
    var takenLocal: String?
    var memory: Memory?

    init(kind: MediaKind, artworkKey: String? = nil, imageData: Data? = nil, caption: String = "") {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.artworkKey = artworkKey
        self.imageData = imageData
        self.caption = caption
        self.createdAt = .now
    }

    var kind: MediaKind { MediaKind(rawValue: kindRaw) ?? .photo }
}
