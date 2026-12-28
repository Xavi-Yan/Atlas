import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Atlas

/// Keeping memories in order, and putting new photos where they belong.
@MainActor
@Suite("Memories")
struct MemoryTests {
    private let zone = "America/Los_Angeles"

    /// One day in Big Sur: a beach at 16:30, dinner at 19:00, a cabin for the night, and the flight in on the first day.
    private struct Coast {
        let container: ModelContainer
        let trip: Trip
        let flight: Journey, beach: Visit, dinner: DiningVisit, cabin: Stay
        var context: ModelContext { container.mainContext }
    }

    private func coast() throws -> Coast {
        let container = try Fixture.container(), context = container.mainContext
        let trip = Fixture.trip("Coast", "2025-10-24", "2025-10-31", in: context)
        func place(_ name: String, _ kind: PlaceKind, _ lat: Double, _ lon: Double, city: String = "Big Sur", tz: String? = nil) -> Place {
            let p = Fixture.place(name, kind: kind, city: city, cc: "US", tz: tz ?? zone, lat: lat, lon: lon, in: context)
            p.catalogID = name
            return p
        }
        let iah = place("IAH", .airport, 29.98, -95.34, city: "Houston", tz: "America/Chicago"), sfo = place("SFO", .airport, 37.62, -122.38, city: "San Francisco")
        let flight = Fixture.journey(trip, .flight, from: iah, to: sfo, depart: ("2025-10-24", 9, 0), arrive: ("2025-10-24", 11, 5), in: context)
        let day = Fixture.day("2025-10-27"), tz = Fixture.tz(zone)
        let beach = Visit(place: place("Pfeiffer Beach", .attraction, 36.2381, -121.8162), day: day, time: day.date(hour: 16, minute: 30, in: tz), status: .visited)
        let dinner = DiningVisit(place: place("Nepenthe", .restaurant, 36.221, -121.759), day: day, time: day.date(hour: 19, minute: 0, in: tz), status: .visited)
        let cabin = Stay(place: place("Cabins", .accommodation, 36.2683, -121.8075), category: .vacationRental, checkIn: day, checkOut: day.adding(days: 1))
        context.insert(beach); context.insert(dinner); context.insert(cabin)
        beach.trip = trip; dinner.trip = trip; cabin.trip = trip
        return Coast(container: container, trip: trip, flight: flight, beach: beach, dinner: dinner, cabin: cabin)
    }

    private func spot(_ taken: String?, in trip: Trip, at place: (Double, Double)? = nil) -> PhotoSpot {
        PhotoSorter.spot(for: PhotoStamp(takenLocal: taken, coordinate: place.map { GeoCoordinate($0.0, $0.1) }), in: trip)
    }

    @Test func aPhotoGoesWhereItWasTaken() throws {
        let c = try coast(), day = Fixture.day("2025-10-27")
        #expect(spot("2025-10-27 16:50:00", in: c.trip, at: (36.2385, -121.8155)) == PhotoSpot(day: day, record: .visit(c.beach.id)))
        #expect(spot("2025-10-27 16:50:00", in: c.trip, at: (36.2211, -121.7592)).record == .dining(c.dinner.id), "The place counts for more than the time")
        #expect(spot("2025-10-27 23:50:00", in: c.trip, at: (36.2684, -121.8076)).record == .stay(c.cabin.id))
        #expect(spot("2025-10-27 16:50:00", in: c.trip, at: (36.55, -121.92)) == PhotoSpot(day: day), "Taken elsewhere, so not at the beach, whatever the time")
        c.beach.place?.catalogID = nil
        #expect(spot("2025-10-27 13:00:00", in: c.trip, at: (36.2385, -121.8155)).record == nil, "A place typed in by hand has no exact location")
    }

    @Test func withoutALocationTheTimeDecides() throws {
        let c = try coast(), day = Fixture.day("2025-10-27")
        #expect(spot("2025-10-27 17:10:00", in: c.trip).record == .visit(c.beach.id))
        #expect(spot("2025-10-27 18:50:00", in: c.trip).record == .dining(c.dinner.id), "The plan that began last, with a little time to arrive early")
        #expect(spot("2025-10-27 22:30:00", in: c.trip) == PhotoSpot(day: day), "Long after dinner")
        #expect(spot("2025-10-24 09:45:00", in: c.trip).record == .journey(c.flight.id))
        #expect(spot("2025-10-24 12:30:00", in: c.trip).record == .journey(c.flight.id), "The phone may still show the time at home")
        #expect(spot("2025-10-24 15:00:00", in: c.trip).record == nil)
        #expect(spot("2025-12-01 12:00:00", in: c.trip) == PhotoSpot(day: Fixture.day("2025-12-01")), "Outside the trip it keeps its own day")
        #expect(spot(nil, in: c.trip) == .unsorted)
        #expect(spot(nil, in: c.trip, at: (36.2385, -121.8155)) == .unsorted, "A place without a date could be from another visit")
        c.dinner.status = .skipped
        #expect(spot("2025-10-27 19:30:00", in: c.trip).record != .dining(c.dinner.id))
    }

    /// A small JPEG with the date and place a camera would write.
    private func jpeg(taken: String?, _ lat: Double? = nil, _ lon: Double? = nil, side: Int = 60) -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side / 2), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
            .image { UIColor.systemTeal.setFill(); $0.fill(CGRect(x: 0, y: 0, width: side, height: side)) }
        var properties: [CFString: Any] = [:]
        if let taken { properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: taken] }
        if let lat, let lon {
            properties[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: abs(lat), kCGImagePropertyGPSLatitudeRef: lat < 0 ? "S" : "N",
                                                         kCGImagePropertyGPSLongitude: abs(lon), kCGImagePropertyGPSLongitudeRef: lon < 0 ? "W" : "E"]
        }
        let data = NSMutableData(), destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image.cgImage!, properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    @Test func dateAndPlaceAreReadAndThenLeftOut() async throws {
        let read = try #require(await PhotoProcessing.process(jpeg(taken: "2025:10:27 18:04:10", -33.86, 151.21, side: 3000)))
        #expect(read.stamp.takenLocal == "2025-10-27 18:04:10")
        #expect(read.stamp.day == Fixture.day("2025-10-27") && read.stamp.minute == 18 * 60 + 4)
        let c = try #require(read.stamp.coordinate)
        #expect(abs(c.latitude + 33.86) < 0.01 && abs(c.longitude - 151.21) < 0.01, "South and east")

        let saved = try #require(CGImageSourceCreateWithData(read.jpeg as CFData, nil))
        #expect(PhotoProcessing.stamp(saved) == PhotoStamp(), "The saved copy doesn't say where it was taken")
        #expect(await PhotoProcessing.decode(read.jpeg, maxPixel: 5000)?.size.width == 2048)
        #expect(await PhotoProcessing.decode(read.jpeg, maxPixel: 300)?.size.width == 300)
        #expect(await PhotoProcessing.process(jpeg(taken: nil))?.stamp == PhotoStamp())
        #expect(await PhotoProcessing.process(Data("not a photo".utf8)) == nil)
    }

    @Test func importedPhotosJoinTheirMemories() throws {
        let c = try coast(), day = Fixture.day("2025-10-27")
        let written = Memory(title: "Light through the rock", text: "Windy.", day: day)
        c.context.insert(written); written.trip = c.trip; written.visit = c.beach
        func draft(_ taken: String?, _ record: ItineraryRef?, size: Int) -> DraftPhoto {
            let stamp = PhotoStamp(takenLocal: taken)
            return DraftPhoto(jpeg: Data(count: size), stamp: stamp, spot: PhotoSpot(day: stamp.day, record: record))
        }
        let photos = [draft("2025-10-27 17:05:00", .visit(c.beach.id), size: 2), draft("2025-10-27 16:50:00", .visit(c.beach.id), size: 1),
                      draft("2025-10-27 19:30:00", .dining(c.dinner.id), size: 3), draft("2025-10-28 22:30:00", nil, size: 4), draft(nil, nil, size: 5)]
        PhotoImport.save(photos, to: c.trip, dayTitles: ["2025-10-28": "San Luis Obispo"])

        #expect(c.trip.memories.count == 4)
        #expect(written.sortedMedia.map(\.takenLocal) == ["2025-10-27 16:50:00", "2025-10-27 17:05:00"], "Added to the note about the beach, in the order taken")
        #expect(written.title == "Light through the rock" && written.text == "Windy.")
        let dinner = try #require(c.trip.memories.first { $0.diningVisit != nil })
        #expect(dinner.title == "Nepenthe" && dinner.coordinate != nil, "It takes over the restaurant's name and place")
        #expect(Set(c.trip.memories.filter { $0.record == nil }.map(\.title)) == ["San Luis Obispo", "Unsorted"])

        #expect(PhotoImport.isDuplicate(photos[0], in: c.trip) && !PhotoImport.isDuplicate(draft("2025-10-27 17:05:00", nil, size: 9), in: c.trip))
        PhotoImport.save([draft("2025-10-28 23:00:00", nil, size: 6), draft(nil, nil, size: 7)], to: c.trip, dayTitles: [:])
        #expect(c.trip.memories.count == 4, "Later photos join the same day")

        let days = MemoryLibrary.albumDays(for: c.trip)
        #expect(days.map(\.day) == [day, Fixture.day("2025-10-28"), nil], "Undated photos come last")
        #expect(days.map(\.number) == [4, 5, nil])
        #expect(days[0].memories.map(\.title) == ["Light through the rock", "Nepenthe"], "By the time of the plan")
        #expect(MemoryLibrary.items(c.trip.memories).count == 7)
        #expect(MemoryLibrary.months(c.trip.memories).map(\.title) == ["October 2025", "Unsorted"])
        #expect(MemoryLibrary.countText(c.trip.memories) == "7 photos")
        try c.context.save()
    }

    @Test func aNoteIsAlsoSomethingToOpen() throws {
        let c = try coast()
        let note = Memory(title: "Note", text: "Only words", day: Fixture.day("2025-10-26"))
        c.context.insert(note); note.trip = c.trip
        #expect(MemoryLibrary.items([note]).map(\.id) == [note.id])
        let landing = Memory(title: "Landing", text: "", day: Fixture.day("2025-10-27"))
        c.context.insert(landing); landing.trip = c.trip; landing.journey = c.flight
        #expect(landing.minuteOfDay == nil, "Neither day of the flight")
        landing.day = Fixture.day("2025-10-24")
        #expect(landing.minuteOfDay == 9 * 60)
        c.flight.arrivalTime = Fixture.day("2025-10-25").date(hour: 8, minute: 45, in: Fixture.tz(zone))
        landing.day = Fixture.day("2025-10-25")
        #expect(landing.minuteOfDay == 8 * 60 + 45, "After a night on board, by the time of landing")
        c.context.delete(landing)
        #expect(MemoryLibrary.countText([note]) == "1 note")
        #expect(MemoryLibrary.months([note]).isEmpty && MemoryLibrary.cover(of: c.trip) == nil)
        #expect(MapContentBuilder.photos([note]).isEmpty, "Without a place there is nothing to put on the map")
        #expect(MapContentBuilder.content(for: c.trip, filter: .memories, permissions: SharingPermissions(itinerary: true, stays: true, places: true, dining: true, memories: false)).markers.allSatisfy { $0.kind == .endpoint })
    }

    @Test func everySamplePictureCanBeDrawn() throws {
        let container = try Fixture.container()
        SampleDataSeeder.seed(context: container.mainContext, today: Fixture.day("2026-12-28"))
        let keys = Set(try container.mainContext.fetch(FetchDescriptor<MediaAsset>()).compactMap(\.artworkKey))
        #expect(keys.count >= 14)
        for key in keys { #expect(SampleArtwork.image(key)?.size.width == 360, "\(key)") }
        for trip in try container.mainContext.fetch(FetchDescriptor<Trip>()) where trip.isMine && trip.endDay < Fixture.day("2026-12-28") {
            #expect(MemoryLibrary.cover(of: trip) != nil && trip.memories.count >= 3, "\(trip.name) has an album worth opening")
        }
    }
}
