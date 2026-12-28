import Foundation
import SwiftData
import Testing
@testable import Atlas

@MainActor
@Suite("Footprints statistics")
struct FootprintsTests {
    let today = Fixture.day("2027-12-01")

    @Test func emptyDataGivesZeroes() {
        let stats = FootprintsCalculator.compute(trips: [], today: today)
        #expect(stats.countryCount == 0)
        #expect(stats.journeyCount == 0)
        #expect(stats.diningCount == 0)
        #expect(stats.totalDistanceKm == 0)
    }

    @Test func restaurantVisitsCountVisitsAndUniqueRestaurantsSeparately() throws {
        let context = ModelContext(try Fixture.container())
        let t1 = Fixture.trip("One", "2027-03-01", "2027-03-05", in: context)
        let t2 = Fixture.trip("Two", "2027-09-01", "2027-09-05", in: context)
        let sushi = Fixture.place("Sushi Dai", kind: .restaurant, city: "Tokyo", cc: "JP", tz: "Asia/Tokyo", cuisine: "Sushi", in: context)
        let ramen = Fixture.place("Ramen", kind: .restaurant, city: "Tokyo", cc: "JP", tz: "Asia/Tokyo", cuisine: "Ramen", in: context)
        let osaka = Fixture.place("Okonomiyaki", kind: .restaurant, city: "Osaka", cc: "JP", tz: "Asia/Tokyo", cuisine: "Okonomiyaki", in: context)
        func dine(_ trip: Trip, _ p: Place, _ day: String, _ status: VisitStatus, rating: Int? = nil) {
            let d = DiningVisit(place: p, day: Fixture.day(day), status: status)
            d.rating = rating
            context.insert(d); d.trip = trip
        }
        dine(t1, sushi, "2027-03-02", .visited, rating: 5)
        dine(t2, sushi, "2027-09-02", .visited, rating: 4)       // same restaurant, second visit
        dine(t1, ramen, "2027-03-03", .visited)
        dine(t2, osaka, "2027-09-03", .planned)                  // planned: never counts
        dine(t2, ramen, "2027-09-04", .skipped)                  // skipped: never counts

        let stats = FootprintsCalculator.compute(trips: [t1, t2], today: today)
        #expect(stats.diningCount == 3)
        #expect(stats.uniqueRestaurants == 2)
        #expect(stats.diningCities == 1)
        #expect(stats.diningCountries == 1)
        #expect(stats.favoriteRestaurants.map(\.title) == ["Sushi Dai"])
        #expect(stats.cuisines.first?.title == "Sushi")
        #expect(stats.cuisines.first?.count == 2)
    }

    @Test func onlyCompletedJourneysCount() throws {
        let context = ModelContext(try Fixture.container())
        let trip = Fixture.trip("T", "2027-05-01", "2027-05-10", in: context)
        let a = Fixture.place("A", kind: .station, city: "Paris", cc: "FR", tz: "Europe/Paris", lat: 48.88, lon: 2.35, in: context)
        let b = Fixture.place("B", kind: .station, city: "London", cc: "GB", tz: "Europe/London", lat: 51.53, lon: -0.12, in: context)
        Fixture.journey(trip, .train, from: a, to: b, depart: ("2027-05-01", 9, 0), arrive: ("2027-05-01", 10, 30), status: .completed, in: context)
        Fixture.journey(trip, .train, from: b, to: a, depart: ("2027-05-05", 9, 0), arrive: ("2027-05-05", 12, 30), status: .booked, in: context)
        Fixture.journey(trip, .train, from: b, to: a, depart: ("2027-05-06", 9, 0), arrive: ("2027-05-06", 12, 30), status: .cancelled, in: context)
        let stats = FootprintsCalculator.compute(trips: [trip], today: today)
        #expect(stats.journeyCount == 1)
        #expect(stats.journeysByMode[.train] == 1)
        #expect(stats.timeInTransit == 2.5 * 3600)
        #expect(stats.totalDistanceKm > 300 && stats.totalDistanceKm < 400)
    }

    @Test func connectionsAreNotVisitsAndReturnHomeIsIgnored() throws {
        let context = ModelContext(try Fixture.container())
        let trip = Fixture.trip("Greece", "2027-06-01", "2027-06-10", in: context)
        let iah = Fixture.place("IAH", kind: .airport, city: "Houston", cc: "US", tz: "America/Chicago", code: "IAH", in: context)
        let fra = Fixture.place("FRA", kind: .airport, city: "Frankfurt", cc: "DE", tz: "Europe/Berlin", code: "FRA", in: context)
        let ath = Fixture.place("ATH", kind: .airport, city: "Athens", cc: "GR", tz: "Europe/Athens", code: "ATH", in: context)
        let hotel = Fixture.place("Hotel", kind: .accommodation, city: "Athens", cc: "GR", tz: "Europe/Athens", in: context)
        Fixture.journey(trip, .flight, from: iah, to: fra, depart: ("2027-06-01", 16, 0), arrive: ("2027-06-02", 8, 30), in: context)
        Fixture.journey(trip, .flight, from: fra, to: ath, depart: ("2027-06-02", 10, 15), arrive: ("2027-06-02", 14, 0), in: context)
        Fixture.journey(trip, .flight, from: ath, to: iah, depart: ("2027-06-10", 11, 0), arrive: ("2027-06-10", 19, 0), in: context)
        let stay = Stay(place: hotel, category: .hotel, checkIn: Fixture.day("2027-06-02"), checkOut: Fixture.day("2027-06-10"))
        stay.bookingStatus = .completed
        context.insert(stay); stay.trip = trip

        let stats = FootprintsCalculator.compute(trips: [trip], today: today)
        #expect(stats.visitedCountryCodes == ["GR"], "Frankfurt is a connection and Houston is home")
        #expect(stats.cities.map(\.title) == ["Athens"])
        #expect(stats.transitStops.map(\.title) == ["Frankfurt"])
        #expect(stats.journeyCount == 3)
        #expect(stats.topAirports.first { $0.title == "ATH" }?.count == 2)
        #expect(stats.stayCount == 1)
        #expect(stats.totalNights == 8)
    }

    @Test func distanceIsShownByYearOrByMonth() throws {
        let context = ModelContext(try Fixture.container())
        let a = Fixture.place("A", kind: .airport, city: "A", cc: "US", tz: "UTC", lat: 20, lon: 5, in: context)
        let b = Fixture.place("B", kind: .airport, city: "B", cc: "US", tz: "UTC", lat: 20, lon: 15, in: context)
        var trips: [Trip] = []
        for (day, year) in [("2019-05-01", "2019"), ("2024-03-02", "2024"), ("2024-03-09", "2024"), ("2027-05-01", "2027")] {
            let trip = Fixture.trip(year, day, day, in: context)
            Fixture.journey(trip, .flight, from: a, to: b, depart: (day, 9, 0), arrive: (day, 11, 0), in: context).aircraft = "Boeing 787-9"
            trips.append(trip)
        }
        let all = FootprintsCalculator.compute(trips: trips, today: today)
        #expect(all.distanceBars.map(\.label) == ["2022", "2023", "2024", "2025", "2026", "2027"], "The last six years, with the empty ones")
        #expect(all.distanceBars.map { $0.km > 0 } == [false, false, true, false, false, true])
        #expect(all.timeOnTheWay == "8 hours on the way")
        trips[0].journeys[0].arrivalTime = nil
        #expect(FootprintsCalculator.compute(trips: trips, today: today).timeOnTheWay == "Over 6 hours on the way")
        #expect(all.topAircraft.map(\.count) == [4])
        #expect(all.journeys.map(\.departureDayKey) == ["2027-05-01", "2024-03-09", "2024-03-02", "2019-05-01"], "The latest first")

        let year = FootprintsCalculator.compute(trips: trips, year: 2024, today: today)
        #expect(year.distanceBars.count == 12)
        #expect(year.distanceBars.filter { $0.km > 0 }.map(\.id) == [3])
        #expect(abs(year.distanceBars[2].km - year.totalDistanceKm) < 0.01)
        #expect(FootprintsCalculator.compute(trips: [], today: today).distanceBars.isEmpty)
        #expect(Format.distanceNumber(km: 1609.344, locale: Locale(identifier: "en_US")) == "1,000")
        #expect(Format.distanceNumber(km: 1609.344, locale: Locale(identifier: "fr_FR")).filter(\.isNumber) == "1609")
    }

    @Test func everyNightHasAWindowUntilThereAreTooMany() {
        func groups(_ nights: [(String, Int)]) -> [StayGroup] { nights.map { StayGroup(name: $0.0, stays: 1, nights: $0.1) } }
        let few = HotelWindows(groups: groups([("Marriott", 3), ("IHG", 3), ("Airbnb", 1), ("Other", 13)]))
        #expect(few.lit.count == 20 && few.nightsPerWindow == 1 && few.columns == 5 && few.rows == 4)
        #expect(few.lit.filter { $0 == "Other" }.count == 13)
        let many = HotelWindows(groups: groups([("Marriott", 700), ("Airbnb", 2)]))
        #expect(many.nightsPerWindow == 15 && many.lit.count <= HotelWindows.most)
        #expect(many.lit.filter { $0 == "Airbnb" }.count == 1, "Two nights still show")
        #expect(HotelWindows(groups: []).rows == 1)

        #expect(PlateStack.plates(for: 3, most: 3) == 3)
        #expect(PlateStack.plates(for: 40, most: 40) == PlateStack.tallest && PlateStack.plates(for: 1, most: 40) == 1)
        #expect(PlateStack.plates(for: 0, most: 5) == 0)
    }

    @Test func outlinesLeaveOutFarawayTerritories() throws {
        func box(_ code: String) throws -> (west: Double, east: Double, south: Double, north: Double) {
            let rect = try #require(CountryOutline.path(for: code)).boundingRect
            let a = MapProjection.unproject(CGPoint(x: rect.minX, y: rect.maxY)), b = MapProjection.unproject(CGPoint(x: rect.maxX, y: rect.minY))
            return (a.longitude, b.longitude, a.latitude, b.latitude)
        }
        let us = try box("US")
        #expect(us.west > -130 && us.north < 50, "Without Alaska and Hawaii")
        let france = try box("FR")
        #expect(france.west > -6 && france.south > 41 && france.south < 42, "With Corsica, without French Guiana")
        let japan = try box("JP")
        #expect(japan.north > 45 && japan.south < 32, "All four main islands")
        let greece = try box("GR")
        #expect(greece.south < 35.5, "With Crete")
        #expect(CountryOutline.path(for: "XX") == nil)
    }

    @Test func staysAreGroupedByBrand() throws {
        let context = ModelContext(try Fixture.container())
        let trip = Fixture.trip("T", "2027-06-01", "2027-06-20", in: context)
        func stay(_ name: String, _ start: String, _ end: String, brand: String? = nil, category: StayCategory = .hotel, status: BookingStatus = .completed, at existing: Place? = nil) -> Place {
            let place = existing ?? Fixture.place(name, kind: .accommodation, city: "Tokyo", cc: "JP", tz: "Asia/Tokyo", in: context)
            place.brand = brand
            let stay = Stay(place: place, category: category, checkIn: Fixture.day(start), checkOut: Fixture.day(end))
            stay.bookingStatus = status
            context.insert(stay); stay.trip = trip
            return place
        }
        let typed = stay("Hyatt Regency Tokyo", "2027-06-01", "2027-06-03")  // Typed in by hand, so no brand is saved.
        _ = stay("Hyatt Regency Tokyo", "2027-06-10", "2027-06-11", at: typed)
        _ = stay("Loft", "2027-06-13", "2027-06-14", category: .airbnb)
        _ = stay("Hotel Zephyr", "2027-06-03", "2027-06-07")
        _ = stay("Signiel", "2027-06-07", "2027-06-08", brand: "Lotte")
        _ = stay("Hiiragiya", "2027-06-08", "2027-06-10", category: .ryokan)
        _ = stay("Park Hyatt Tokyo", "2027-06-11", "2027-06-12", brand: "Hyatt", status: .booked)
        _ = stay("Conrad", "2027-06-12", "2027-06-13", brand: "Hilton", status: .cancelled)

        let stats = FootprintsCalculator.compute(trips: [trip], today: today)
        #expect(stats.stayGroups.map(\.name) == ["Hyatt", "Airbnb", "Other"], "Other comes last, even with the most stays")
        #expect(stats.stayedPlaces.count == stats.uniqueStays)
        #expect(stats.stayGroups.first?.places.first?.stays.map(\.checkInDayKey) == ["2027-06-10", "2027-06-01"], "The latest stay first")
        #expect(stats.stayGroups.first?.stays == 2 && stats.stayGroups.first?.places.map(\.place.name) == ["Hyatt Regency Tokyo"])
        #expect(stats.stayGroups.last?.places.map(\.place.name) == ["Hiiragiya", "Signiel", "Hotel Zephyr"])
        #expect(stats.stayGroups.map(\.stays).reduce(0, +) == stats.stayCount && stats.stayGroups.map(\.nights).reduce(0, +) == stats.totalNights, "The list adds up to the numbers above it")
        #expect(stats.plannedStays == 1, "Booked counts as planned; cancelled doesn't")
        #expect(FootprintsCalculator.compute(trips: [trip], year: 2026, today: today).plannedStays == 0)
    }

    @Test func aLongLayoverWithAVisitIsAVisit() throws {
        let context = ModelContext(try Fixture.container())
        let trip = Fixture.trip("T", "2027-06-01", "2027-06-10", in: context)
        let iah = Fixture.place("IAH", kind: .airport, city: "Houston", cc: "US", tz: "America/Chicago", in: context)
        let fra = Fixture.place("FRA", kind: .airport, city: "Frankfurt", cc: "DE", tz: "Europe/Berlin", in: context)
        let ath = Fixture.place("ATH", kind: .airport, city: "Athens", cc: "GR", tz: "Europe/Athens", in: context)
        let museum = Fixture.place("Städel", kind: .attraction, city: "Frankfurt", cc: "DE", tz: "Europe/Berlin", in: context)
        Fixture.journey(trip, .flight, from: iah, to: fra, depart: ("2027-06-01", 16, 0), arrive: ("2027-06-02", 8, 30), in: context)
        Fixture.journey(trip, .flight, from: fra, to: ath, depart: ("2027-06-02", 20, 0), arrive: ("2027-06-02", 23, 30), in: context)
        let v = Visit(place: museum, day: Fixture.day("2027-06-02"), status: .visited)
        context.insert(v); v.trip = trip
        let stats = FootprintsCalculator.compute(trips: [trip], today: today)
        #expect(stats.visitedCountryCodes.contains("DE"))
        #expect(stats.transitStops.isEmpty)
    }

    @Test func placesAreDeduplicatedAndNotDoubleCountedAcrossCategories() throws {
        let context = ModelContext(try Fixture.container())
        let t1 = Fixture.trip("A", "2026-04-01", "2026-04-03", in: context)
        let t2 = Fixture.trip("B", "2027-04-01", "2027-04-03", in: context)
        let tower = Fixture.place("Eiffel Tower", kind: .attraction, city: "Paris", cc: "FR", tz: "Europe/Paris", in: context)
        for t in [t1, t2] {
            let v = Visit(place: tower, day: t.startDay, status: .visited)
            context.insert(v); v.trip = t
        }
        let all = FootprintsCalculator.compute(trips: [t1, t2], today: today)
        #expect(all.visitCount == 2)
        #expect(all.uniquePlaces == 1)
        #expect(all.cityCount == 1)
        #expect(all.countryCount == 1)
        #expect(all.availableYears == [2027, 2026])

        let only2026 = FootprintsCalculator.compute(trips: [t1, t2], year: 2026, today: today)
        #expect(only2026.visitCount == 1)
        #expect(only2026.completedTrips.map(\.name) == ["A"])
    }

    @Test func friendTripsRespectSharingPermissions() throws {
        let context = ModelContext(try Fixture.container())
        let friend = FriendProfile(name: "F", handle: "@f", homeCity: "X", colorIndex: 0)
        context.insert(friend)
        let trip = Fixture.trip("Theirs", "2027-04-01", "2027-04-03", in: context)
        trip.owner = friend
        var permissions = SharingPermissions.all
        permissions.dining = false
        trip.sharedPermissions = permissions
        let r = Fixture.place("R", kind: .restaurant, city: "Lisbon", cc: "PT", tz: "Europe/Lisbon", in: context)
        let d = DiningVisit(place: r, day: trip.startDay, status: .visited); context.insert(d); d.trip = trip
        #expect(FootprintsCalculator.compute(trips: [trip], today: today).diningCount == 0)
    }

    @Test func sampleDataStatisticsAreConsistent() throws {
        let context = ModelContext(try Fixture.container())
        let defaults = UserDefaults(suiteName: "atlas.tests.footprints.\(UUID().uuidString)")!
        SampleDataSeeder.seedIfNeeded(context: context, today: today, defaults: defaults)
        let mine = try context.fetch(FetchDescriptor<Trip>()).filter(\.isMine)
        let stats = FootprintsCalculator.compute(trips: mine, today: today)
        #expect(stats.countryCount >= 4)
        #expect(stats.diningCount >= 2)
        #expect(stats.uniqueRestaurants <= stats.diningCount)
        #expect(stats.uniquePlaces <= stats.visitCount)
        #expect(stats.uniqueStays <= stats.stayCount)
        #expect(stats.journeysByMode.values.reduce(0, +) == stats.journeyCount)
        let byMode = stats.distanceByMode.values.reduce(0, +)
        #expect(abs(byMode - stats.totalDistanceKm) < 0.001)
        #expect(!stats.visitedCountryCodes.contains("US") || mine.contains { $0.name.contains("Pacific") },
                "US counts only because of the road trip, never from returning home")
    }
}
