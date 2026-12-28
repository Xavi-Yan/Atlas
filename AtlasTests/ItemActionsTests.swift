import Foundation
import SwiftData
import Testing
@testable import Atlas

@MainActor
@Suite("Item actions")
struct ItemActionsTests {
    private let tokyo = Fixture.tz("Asia/Tokyo")

    private func at(_ day: String, _ hour: Int, _ minute: Int = 0, _ zone: String = "Asia/Tokyo") -> Date {
        Fixture.day(day).date(hour: hour, minute: minute, in: Fixture.tz(zone))
    }

    private func flight(_ company: String, _ number: String, to cc: String = "US", in context: ModelContext) -> Journey {
        let a = Fixture.place("Narita International Airport", kind: .airport, city: "Narita", cc: "JP", tz: "Asia/Tokyo", code: "NRT", in: context)
        let b = Fixture.place("Other Airport", kind: .airport, city: "Other", cc: cc, tz: "Asia/Tokyo", in: context)
        let trip = Fixture.trip("T", "2027-06-01", "2027-06-05", in: context)
        let j = Fixture.journey(trip, .flight, from: a, to: b, depart: ("2027-06-02", 18, 0), arrive: ("2027-06-02", 23, 0), status: .booked, in: context)
        j.operatorName = company; j.serviceNumber = number; j.bookingReference = " AB12CD "
        return j
    }

    // MARK: The right action at the right time

    @Test func aFlightsMainActionFollowsTheClock() throws {
        let container = try Fixture.container(), context = container.mainContext
        let j = flight("United", "UA 7", in: context)
        #expect(ItemActions.make(for: j, now: at("2027-05-20", 9)).main?.kind == .manage)
        #expect(!ItemActions.make(for: j, now: at("2027-05-20", 9)).others.contains { $0.kind == .checkIn })
        let dayBefore = ItemActions.make(for: j, now: at("2027-06-01", 19))
        #expect(dayBefore.main?.title == "Check In with United")
        #expect(dayBefore.main?.copies == .init(what: "Booking reference", text: "AB12CD"))
        let soon = ItemActions.make(for: j, now: at("2027-06-02", 15))
        #expect(soon.main?.kind == .directions && soon.main?.name == "Narita International Airport")
        #expect(soon.others.first?.kind == .checkIn, "Still one tap away")
        #expect(ItemActions.make(for: j, now: at("2027-06-02", 20)).main?.kind == .status)
        #expect(ItemActions.make(for: j, now: at("2027-06-03", 8)).isEmpty)
        j.status = .cancelled
        #expect(ItemActions.make(for: j, now: at("2027-06-01", 19)).isEmpty)
    }

    @Test func aHotelsMainActionFollowsTheDay() throws {
        let container = try Fixture.container(), context = container.mainContext
        let place = Fixture.place("Park Hyatt Tokyo", kind: .accommodation, city: "Tokyo", cc: "JP", tz: "Asia/Tokyo", in: context)
        place.phone = "+81 3-0000-0000"
        let stay = Stay(place: place, category: .hotel, checkIn: Fixture.day("2027-06-02"), checkOut: Fixture.day("2027-06-04"))
        stay.confirmationCode = "XYZ9"; context.insert(stay)
        let before = ItemActions.make(for: stay, now: at("2027-06-01", 9))
        #expect(before.main?.title == "Open Hyatt" && before.main?.copies?.text == "XYZ9")
        #expect(ItemActions.make(for: stay, now: at("2027-06-02", 9)).main?.kind == .directions)
        #expect(ItemActions.make(for: stay, now: at("2027-06-04", 9)).main?.kind == .directions)
        let after = ItemActions.make(for: stay, now: at("2027-06-05", 9))
        #expect(after.main == nil && after.others.map(\.kind) == [.call], "Something may have been left behind")
        // No actions repeat, in any state.
        #expect(Set(before.others.map(\.kind)).count == before.others.count && !before.others.contains { $0 == before.main })
    }

    @Test func placesLeadWithDirectionsUntilTheyAreDone() throws {
        let japan = try Japan()
        let day = japan.temple.day.date(hour: 9, minute: 0, in: tokyo)
        let actions = ItemActions.make(for: japan.temple, now: day)
        #expect(actions.main?.target == .directions("Kiyomizu-dera, Kyoto, Japan"))
        #expect(actions.others.map(\.kind) == [.info, .ride])
        japan.temple.status = .visited
        #expect(ItemActions.make(for: japan.temple, now: day).isEmpty)
        #expect(ItemActions.make(for: japan.dinner, now: japan.dinner.day.date(hour: 9, minute: 0, in: tokyo)).main?.kind == .directions)
        #expect(ItemActions.make(for: japan.train, now: japan.train.departureTime!.addingTimeInterval(-3600)).main?.name == "Tokyo Station")
    }

    // MARK: Finding the company

    @Test func companiesAreRecognizedWithoutGuessing() {
        func airline(_ name: String, _ number: String) -> String? { TravelService.airline(operatorName: name, serviceNumber: number)?.name }
        #expect(airline("united airlines", "") == "United")
        #expect(airline("Aeromexico", "") == "Aeroméxico")
        #expect(airline("", "NH 114") == "ANA")
        #expect(airline("", "UA7") == "United")
        #expect(airline("Skyhop", "UA 7") == nil, "A named company wins over the flight number")
        #expect(airline("", "Nozomi 225") == nil)

        func hotel(_ name: String, brand: String? = nil, _ category: StayCategory = .hotel) -> String? {
            TravelService.hotel(name: name, brand: brand, category: category)?.name
        }
        #expect(hotel("Kimpton Fitzroy London") == "IHG")
        #expect(hotel("The Ritz-Carlton, Kyoto") == "Marriott")
        #expect(hotel("Conrad Osaka", brand: "Hilton") == "Hilton")
        #expect(hotel("Hiiragiya Ryokan", .ryokan) == nil)
        #expect(hotel("Hiltonia Guesthouse") == nil, "Whole words only")
        #expect(hotel("Silver Lake Loft", .airbnb) == "Airbnb")
        #expect(hotel("Thompson Denver") == "Hyatt")
        #expect(hotel("The Standard, High Line", brand: "The Standard") == "Hyatt" && hotel("The Standard, London") == "Hyatt")
        #expect(hotel("citizenM Times Square", brand: "citizenM") == "Marriott")
        #expect(hotel("The Hoxton, Shoreditch") == "Accor")
        #expect(hotel("W Barcelona") == "Marriott")
        #expect(hotel("voco Seoul Gangnam") == "IHG")
        #expect(hotel("Pullman Paris Tour Eiffel") == "Accor")
        #expect(hotel("Thompson House Inn") == nil && hotel("Hotel Thompson") == nil && hotel("The W") == nil, "Everyday names only where the chain puts them")
        #expect(hotel("Thompson Cottage", .vacationRental) == nil)
    }

    @Test func everySampleAirlineIsKnown() {
        for name in ["United", "ANA", "JAL", "KLM", "Lufthansa", "British Airways", "Air France", "Iberia", "Icelandair", "Korean Air", "TAP Air Portugal", "Aeroméxico"] {
            #expect(TravelService.airline(operatorName: name, serviceNumber: "")?.checkIn != nil, "\(name)")
        }
    }

    @Test func linksAreSecureWebAddresses() {
        #expect(Set(TravelService.all.map(\.name)).count == TravelService.all.count)
        for service in TravelService.all {
            for page in [service.checkIn, service.manage].compactMap({ $0 }) {
                #expect(page.web.scheme == "https" && page.app.map { $0.scheme == "https" } ?? true, "\(service.name)")
            }
        }
    }

    @Test func japaneseDomesticFlightsUseTheirOwnCheckIn() throws {
        let container = try Fixture.container(), context = container.mainContext
        let now = at("2027-06-01", 19)
        guard case .page(let page) = ItemActions.make(for: flight("ANA", "NH 15", to: "JP", in: context), now: now).main?.target else { Issue.record("No page"); return }
        #expect(page.app?.path() == "/anaapp/domestic/online-check-in")
        #expect(ItemActions.make(for: flight("JAL", "JL 112", to: "JP", in: context), now: now).main?.kind == .manage)
        #expect(ItemActions.make(for: flight("JAL", "JL 6", in: context), now: now).main?.kind == .checkIn)
    }

    // MARK: Links and contact details

    @Test func mapLinksCarryTheNameNotAPoint() {
        let place = "Café & Bar +1, São Paulo"
        #expect(MapsApp.google.directions(to: place).absoluteString
            == "https://www.google.com/maps/dir/?api=1&destination=Caf%C3%A9%20%26%20Bar%20%2B1,%20S%C3%A3o%20Paulo")
        #expect(MapsApp.apple.directions(to: "Kyoto Station").absoluteString == "https://maps.apple.com/directions?destination=Kyoto%20Station")
        #expect(MapsApp.apple.search(for: "A&B").absoluteString == "https://maps.apple.com/search?query=A%26B")
    }

    @Test func codesNeverGoIntoALink() throws {
        let container = try Fixture.container(), context = container.mainContext
        let j = flight("United", "UA 7", in: context)
        j.bookingReference = "SECRETREF"; j.notes = "SECRETNOTE"; j.seat = "SECRETSEAT"
        for hour in [0, 12, 17, 20] {
            let actions = ItemActions.make(for: j, now: at("2027-06-02", hour))
            for action in [actions.main].compactMap({ $0 }) + actions.others { #expect(!"\(action.target)".contains("SECRET")) }
        }
    }

    @Test func contactDetailsAreReadAsPeopleTypeThem() {
        #expect(Contact.callURL("+81 (0)75-221-1136")?.absoluteString == "tel:+81752211136")
        #expect(Contact.callURL("call me") == nil && Contact.callURL("+1555010 inn.example") == nil)
        #expect(Contact.websiteURL("hiiragiya.co.jp/en")?.absoluteString == "https://hiiragiya.co.jp/en")
        for bad in ["", "hotel", "javascript:alert(1)", "tel:123", "file:///etc/hosts", "two words.com"] { #expect(Contact.websiteURL(bad) == nil, "\(bad)") }
    }

    @Test func emptyFieldsDontEraseWhatWasntShown() throws {
        let container = try Fixture.container()
        let place = Fixture.place("Inn", kind: .accommodation, city: "Kyoto", cc: "JP", tz: "Asia/Tokyo", in: container.mainContext)
        place.setContact(phone: " 123456 ", website: "inn.example", wasShown: false)
        place.setContact(phone: "", website: "", wasShown: false)
        #expect(place.phone == "123456" && place.website == "inn.example")
        place.setContact(phone: "", website: "inn.example", wasShown: true)
        #expect(place.phone == nil && place.website == "inn.example")
    }
}
