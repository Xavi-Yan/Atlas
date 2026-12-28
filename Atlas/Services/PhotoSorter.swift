import CoreGraphics
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// What a photo says about itself: when and where it was taken. Read on this device.
nonisolated struct PhotoStamp: Equatable, Sendable {
    /// The clock where the photo was taken, "2025-10-27 18:04:10". Cameras save it without a time zone.
    var takenLocal: String?
    var coordinate: GeoCoordinate?

    var day: DayKey? { takenLocal.flatMap { DayKey(String($0.prefix(10))) } }

    var minute: Int? {
        guard let takenLocal, takenLocal.count >= 16 else { return nil }
        let clock = takenLocal.dropFirst(11).prefix(5).split(separator: ":").compactMap { Int($0) }
        return clock.count == 2 ? clock[0] * 60 + clock[1] : nil
    }
}

nonisolated enum PhotoProcessing {
    struct Result: Sendable {
        let jpeg: Data
        let stamp: PhotoStamp
    }

    /// Reads the date and place, then saves a copy of at most 2048 points without them, so a photo
    /// shared from Atlas later doesn't give away where it was taken.
    @concurrent static func process(_ data: Data) async -> Result? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let jpeg = downscaledJPEG(source) else { return nil }
        return Result(jpeg: jpeg, stamp: stamp(source))
    }

    static func downscaledJPEG(_ data: Data, maxDimension: Int) -> Data? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { downscaledJPEG($0, maxDimension: maxDimension) }
    }

    private static func downscaledJPEG(_ source: CGImageSource, maxDimension: Int = 2048) -> Data? {
        guard let image = image(source, maxPixel: maxDimension) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    @concurrent static func decode(_ data: Data, maxPixel: Int) async -> UIImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { image($0, maxPixel: maxPixel) }.map { UIImage(cgImage: $0) }
    }

    /// Decodes straight to the size needed, so a large photo is never in memory at full size.
    private static func image(_ source: CGImageSource, maxPixel: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary)
    }

    static func stamp(_ source: CGImageSource) -> PhotoStamp {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any], gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        var stamp = PhotoStamp()
        // "2025:10:27 18:04:10"
        if let text = (exif?[kCGImagePropertyExifDateTimeOriginal] ?? exif?[kCGImagePropertyExifDateTimeDigitized]) as? String, text.count >= 19 {
            let taken = text.prefix(10).replacingOccurrences(of: ":", with: "-") + text.dropFirst(10).prefix(9)
            if DayKey(String(taken.prefix(10))) != nil { stamp.takenLocal = taken }
        }
        if let latitude = gps?[kCGImagePropertyGPSLatitude] as? Double, let longitude = gps?[kCGImagePropertyGPSLongitude] as? Double {
            let c = GeoCoordinate((gps?[kCGImagePropertyGPSLatitudeRef] as? String) == "S" ? -latitude : latitude,
                                  (gps?[kCGImagePropertyGPSLongitudeRef] as? String) == "W" ? -longitude : longitude)
            if c.isValid { stamp.coordinate = c }
        }
        return stamp
    }
}

/// Where a photo belongs in a trip.
nonisolated struct PhotoSpot: Hashable, Sendable {
    /// nil when the photo has no date.
    var day: DayKey?
    var record: ItineraryRef?

    static let unsorted = PhotoSpot()
}

/// Matches photos to a trip's plans with plain rules, so the same photo always lands in the same place.
enum PhotoSorter {
    static func spot(for stamp: PhotoStamp, in trip: Trip) -> PhotoSpot {
        guard let day = stamp.day else { return .unsorted }
        return PhotoSpot(day: day, record: near(stamp, day, trip) ?? (stamp.coordinate == nil ? during(stamp, day, trip) : nil) ?? onTheWay(stamp, day, trip))
    }

    /// The closest plan of that day within a kilometre of where the photo was taken.
    private static func near(_ stamp: PhotoStamp, _ day: DayKey, _ trip: Trip) -> ItineraryRef? {
        guard let taken = stamp.coordinate else { return nil }
        var best: (ref: ItineraryRef, km: Double)?
        func consider(_ place: Place?, _ ref: ItineraryRef, isStay: Bool = false) {
            // A place typed in by hand sits in the middle of its city, so its distance says nothing.
            guard let place, place.catalogID != nil, place.hasValidCoordinate else { return }
            // A sight next to the hotel is the likelier subject.
            let km = Geo.distanceKm(taken, place.coordinate) + (isStay ? 0.15 : 0)
            if km <= 1, km < best?.km ?? .infinity { best = (ref, km) }
        }
        for v in trip.visits where v.day == day && v.status != .skipped { consider(v.place, .visit(v.id)) }
        for d in trip.diningVisits where d.day == day && d.status != .skipped { consider(d.place, .dining(d.id)) }
        for s in trip.stays where s.bookingStatus != .cancelled && day >= s.checkInDay && day <= s.checkOutDay { consider(s.place, .stay(s.id), isStay: true) }
        return best?.ref
    }

    /// Without a location: the plan that had started most recently, for as long as such a plan usually lasts.
    private static func during(_ stamp: PhotoStamp, _ day: DayKey, _ trip: Trip) -> ItineraryRef? {
        guard let minute = stamp.minute else { return nil }
        var best: (ref: ItineraryRef, start: Int)?
        func consider(_ time: Date?, _ zone: TimeZone, lasts: Int, _ ref: ItineraryRef) {
            guard let time, let start = clock(time, zone)?.minute, minute >= start - 20, minute <= start + lasts else { return }
            if start > best?.start ?? -1 { best = (ref, start) }
        }
        for v in trip.visits where v.day == day && v.status != .skipped { consider(v.time, v.timeZone, lasts: 150, .visit(v.id)) }
        for d in trip.diningVisits where d.day == day && d.status != .skipped { consider(d.time, d.timeZone, lasts: 120, .dining(d.id)) }
        return best?.ref
    }

    /// Between departure and arrival, by the clock at the start or the end, because a phone may show either.
    private static func onTheWay(_ stamp: PhotoStamp, _ day: DayKey, _ trip: Trip) -> ItineraryRef? {
        guard let minute = stamp.minute else { return nil }
        let taken = day.string + String(format: "%05d", minute)
        for j in trip.journeys where j.status != .cancelled {
            guard let departure = j.departureTime, let arrival = j.arrivalTime, arrival > departure else { continue }
            for zone in [j.departureTimeZone, j.arrivalTimeZone] {
                guard let from = clock(departure, zone), let to = clock(arrival, zone) else { continue }
                let range = from.day.string + String(format: "%05d", from.minute)...to.day.string + String(format: "%05d", to.minute)
                if range.contains(taken) { return .journey(j.id) }
            }
        }
        return nil
    }

    private static func clock(_ date: Date, _ zone: TimeZone) -> (day: DayKey, minute: Int)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.hour, .minute], from: date)
        guard let hour = c.hour, let minute = c.minute else { return nil }
        return (DayKey(date, timeZone: zone), hour * 60 + minute)
    }
}

/// A picked photo waiting to be saved.
struct DraftPhoto: Identifiable {
    let id = UUID()
    let jpeg: Data
    let stamp: PhotoStamp
    var spot: PhotoSpot
}

enum PhotoImport {
    /// Photos already in the trip, recognized by the second they were taken and their size.
    static func isDuplicate(_ photo: DraftPhoto, in trip: Trip) -> Bool {
        guard let taken = photo.stamp.takenLocal else { return false }
        return trip.memories.contains { $0.media.contains { $0.takenLocal == taken && $0.imageData?.count == photo.jpeg.count } }
    }

    /// Adds each photo to the memory of its plan or day, making one where there is none.
    static func save(_ photos: [DraftPhoto], to trip: Trip, dayTitles: [String: String]) {
        guard let context = trip.modelContext else { return }
        for (spot, group) in Dictionary(grouping: photos, by: \.spot) {
            let memory = existing(spot, in: trip) ?? make(spot, in: trip, dayTitles: dayTitles)
            if memory.latitude == nil, let c = group.lazy.compactMap(\.stamp.coordinate).first {
                memory.latitude = c.latitude
                memory.longitude = c.longitude
            }
            for photo in group {
                let asset = MediaAsset(kind: .photo, imageData: photo.jpeg)
                asset.takenLocal = photo.stamp.takenLocal
                context.insert(asset)
                asset.memory = memory
            }
        }
        trip.touch()
        try? context.save()
    }

    private static func existing(_ spot: PhotoSpot, in trip: Trip) -> Memory? {
        trip.memories.first { memory in
            if let record = spot.record { return memory.record == record }
            // A written memory of the day keeps its own photos.
            return memory.record == nil && memory.dayKey == (spot.day?.string ?? "") && memory.text.isEmpty && !memory.media.isEmpty
        }
    }

    private static func make(_ spot: PhotoSpot, in trip: Trip, dayTitles: [String: String]) -> Memory {
        let memory = Memory(title: "", text: "", day: spot.day ?? trip.startDay)
        trip.modelContext?.insert(memory)
        memory.trip = trip
        memory.dayKey = spot.day?.string ?? ""
        memory.attach(to: spot.record, in: trip)
        memory.title = memory.contextTitle ?? spot.day.map { dayTitles[$0.string] ?? $0.longText } ?? "Unsorted"
        return memory
    }
}

extension Memory {
    /// Links the memory to a plan of its trip, and takes over the plan's place on the map.
    func attach(to record: ItineraryRef?, in trip: Trip) {
        switch record {
        case .journey(let id): journey = trip.journeys.first { $0.id == id }
        case .stay(let id): stay = trip.stays.first { $0.id == id }
        case .visit(let id): visit = trip.visits.first { $0.id == id }
        case .dining(let id): diningVisit = trip.diningVisits.first { $0.id == id }
        case nil: break
        }
        guard let place = journey?.destination ?? stay?.place ?? visit?.place ?? diningVisit?.place else { return }
        locationName = place.name
        latitude = place.latitude
        longitude = place.longitude
    }
}
