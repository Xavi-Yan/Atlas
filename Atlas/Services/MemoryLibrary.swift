import Foundation

/// One thing to look at: a photo, or a memory that is only words.
struct MemoryItem: Identifiable {
    let memory: Memory
    let asset: MediaAsset?

    var id: UUID { asset?.id ?? memory.id }
}

/// One day of a trip's album. `day` is nil for photos that have no date.
struct AlbumDay: Identifiable {
    let day: DayKey?
    /// Where the day was spent, as in the itinerary.
    let place: String?
    /// Which day of the trip it was; nil outside the trip's dates.
    let number: Int?
    let memories: [Memory]

    var id: String { day?.string ?? "undated" }
}

struct PhotoMonth: Identifiable {
    let id: String
    let title: String
    let items: [MemoryItem]
}

/// Puts memories in order. Nothing here is stored: albums always follow the trips.
enum MemoryLibrary {
    /// By day, then by time of day, with undated ones last.
    static func ordered(_ memories: [Memory]) -> [Memory] {
        memories.map { (memory: $0, key: ($0.isUndated ? "9" : $0.dayKey, $0.minuteOfDay ?? 24 * 60, $0.createdAt)) }
            .sorted { $0.key < $1.key }
            .map(\.memory)
    }

    /// Everything to swipe through, in order.
    static func items(_ memories: [Memory]) -> [MemoryItem] {
        ordered(memories).flatMap { memory in
            let media = memory.sortedMedia
            return media.isEmpty ? [MemoryItem(memory: memory, asset: nil)] : media.map { MemoryItem(memory: memory, asset: $0) }
        }
    }

    static func albumDays(for trip: Trip) -> [AlbumDay] {
        let places = Dictionary(ItineraryBuilder.build(trip: trip, today: trip.startDay).map { ($0.day.string, $0.title) }, uniquingKeysWith: { a, _ in a })
        return Dictionary(grouping: ordered(trip.memories), by: \.dayKey)
            .map { key, memories in
                let day = DayKey(key)
                let isInside = day.map { $0 >= trip.startDay && $0 <= trip.endDay } ?? false
                return AlbumDay(day: day, place: places[key], number: isInside ? day.map { trip.startDay.days(to: $0) + 1 } : nil, memories: memories)
            }
            .sorted { ($0.day?.string ?? "9") < ($1.day?.string ?? "9") }
    }

    /// Photos only, the latest month first.
    static func months(_ memories: [Memory]) -> [PhotoMonth] {
        let photos = items(memories).filter { $0.asset != nil }
        return Dictionary(grouping: photos) { String($0.memory.dayKey.prefix(7)) }
            .map { key, items in
                PhotoMonth(id: key, title: DayKey(key + "-01")?.monthText ?? "Unsorted", items: items.reversed())
            }
            .sorted { $0.id > $1.id }
    }

    /// The latest favorite if there is one, otherwise the first photo.
    static func cover(of trip: Trip) -> MediaAsset? {
        let ordered = ordered(trip.memories)
        return ordered.last { $0.isFavorite && !$0.media.isEmpty }?.sortedMedia.first ?? ordered.first { !$0.media.isEmpty }?.sortedMedia.first
    }

    /// "12 photos · 2 notes"
    static func countText(_ memories: [Memory]) -> String {
        let photos = memories.reduce(0) { $0 + $1.media.count }, notes = memories.count { $0.media.isEmpty }
        let parts = [photos > 0 ? Format.count(photos, "photo") : nil, notes > 0 ? Format.count(notes, "note") : nil].compactMap { $0 }
        return parts.isEmpty ? "Nothing yet" : parts.joined(separator: " · ")
    }
}
