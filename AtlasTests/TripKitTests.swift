import Foundation
import PDFKit
import SwiftData
import Testing
import UIKit
import UserNotifications
@testable import Atlas

@MainActor
@Suite("Travel wallet")
struct WalletTests {
    private let store = WalletStore(folder: .temporaryDirectory.appending(path: "WalletTests-\(UUID().uuidString)"))

    private func picture() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 40, height: 60)).pngData { $0.cgContext.fill(CGRect(x: 0, y: 0, width: 20, height: 60)) }
    }

    @Test func filesAreSavedEncryptedAndOpenAgain() throws {
        let document = WalletDocument(title: "Pass", kind: .boardingPass, isImage: false)
        let ready = try WalletStore.prepare(SampleTicket.pdf(key: "flight"))
        #expect(!ready.isImage)
        try store.save(ready.data, for: document.id)
        #expect(store.pdf(for: document)?.pageCount == 1)
        #expect(store.pdf(for: document)?.string?.contains("UA 7") == true)
        let photo = WalletDocument(title: "Photo", kind: .ticket, isImage: true)
        let image = try WalletStore.prepare(picture())
        #expect(image.isImage)
        try store.save(image.data, for: photo.id)
        #expect(store.pdf(for: photo)?.pageCount == 1, "A picture opens in the same viewer")
    }

    @Test func unusableFilesAreTurnedAwayWithAReason() {
        #expect(throws: WalletStore.Problem.unreadable) { try WalletStore.prepare(Data("hello".utf8)) }
        #expect(throws: WalletStore.Problem.tooLarge) { try WalletStore.prepare(Data(count: WalletStore.maxBytes + 1)) }
        let locked = PDFDocument(data: SampleTicket.pdf(key: "train"))?.dataRepresentation(options: [PDFDocumentWriteOption.userPasswordOption: "x", PDFDocumentWriteOption.ownerPasswordOption: "x"])
        #expect(throws: WalletStore.Problem.needsPassword) { try WalletStore.prepare(#require(locked)) }
    }

    @Test func theKitMenuSaysWhatTheTripHas() throws {
        let container = try Fixture.container(), context = container.mainContext
        let trip = Fixture.trip("T", "2027-06-01", "2027-06-05", in: context)
        #expect(TripKitPage.wallet.status(for: trip) == "Passes and tickets")
        #expect(TripKitPage.lists.status(for: trip) == "Packing and to-dos")
        #expect(TripKitPage.reminders.status(for: trip) == "Off")
        let document = WalletDocument(title: "Pass", kind: .ticket, isImage: false)
        context.insert(document)
        document.trip = trip
        trip.reminders.isOn = true
        #expect(TripKitPage.wallet.status(for: trip) == "1 item")
        #expect(TripKitPage.reminders.status(for: trip) == "On")
    }

    @Test func theHeaderLeavesTheYearOutOnlyWhileItIsObvious() throws {
        let container = try Fixture.container(), context = container.mainContext
        let japan = Fixture.trip("Japan", "2027-05-19", "2027-05-28", in: context)
        #expect(japan.shortDateRangeText(today: Fixture.day("2026-12-28")) == "May 19 – 28")
        #expect(japan.shortDateRangeText(today: Fixture.day("2027-05-28")) == "May 19 – 28")
        #expect(japan.shortDateRangeText(today: Fixture.day("2027-05-29")) == japan.dateRangeText, "Over")
        #expect(japan.shortDateRangeText(today: Fixture.day("2026-05-20")) == japan.dateRangeText, "A year away")
        let winter = Fixture.trip("Winter", "2026-12-28", "2027-01-04", in: context)
        #expect(winter.shortDateRangeText(today: Fixture.day("2026-12-28")) == "Dec 28 – Jan 4")
    }

    @Test func deletingAnItemOrTripRemovesItsFiles() throws {
        let container = try Fixture.container(), context = container.mainContext
        let trip = Fixture.trip("T", "2027-06-01", "2027-06-05", in: context)
        let a = Fixture.place("A", kind: .station, city: "A", cc: "JP", tz: "Asia/Tokyo", in: context), b = Fixture.place("B", kind: .station, city: "B", cc: "JP", tz: "Asia/Tokyo", in: context)
        let train = Fixture.journey(trip, .train, from: a, to: b, depart: ("2027-06-02", 9, 0), arrive: nil, status: .booked, in: context)
        let ticket = WalletDocument(title: "Ticket", kind: .ticket, isImage: false), insurance = WalletDocument(title: "Insurance", kind: .other, isImage: false)
        for d in [ticket, insurance] { context.insert(d); d.trip = trip; try store.save(Data([1]), for: d.id) }
        ticket.journey = train
        try context.save()
        store.removeOrphans(in: context)
        #expect(store.data(for: ticket.id) != nil && store.data(for: insurance.id) != nil)
        let ticketID = ticket.id, insuranceID = insurance.id
        context.delete(train); try context.save(); store.removeOrphans(in: context)
        #expect(store.data(for: ticketID) == nil && store.data(for: insuranceID) != nil)
        context.delete(trip); try context.save(); store.removeOrphans(in: context)
        #expect(store.data(for: insuranceID) == nil)
    }

    @Test func theLockFollowsTheDevice() async {
        var answer = WalletLock.Outcome.failure
        let lock = WalletLock { answer }
        #expect(await !lock.unlock() && !lock.isUnlocked)
        answer = .success
        #expect(await lock.unlock() && lock.isUnlocked && !lock.hasNoPasscode)
        lock.lock()
        #expect(!lock.isUnlocked)
        answer = .noPasscode
        #expect(await lock.unlock() && lock.hasNoPasscode)
    }

    @Test func examplesSayTheyAreNotReal() throws {
        for key in SampleTicket.texts.keys {
            let text = try #require(PDFDocument(data: SampleTicket.pdf(key: key))?.string)
            #expect(text.contains("SAMPLE") && text.contains("Not valid for travel"), "\(key)")
        }
    }

    @Test func thePassComesUpAtTheAirport() throws {
        let japan = try Japan()
        let flight = try #require(japan.trip.journeys.first { $0.serviceNumber == "UA 7" }), departure = try #require(flight.departureTime)
        #expect(ItemActions.make(for: flight, now: departure.addingTimeInterval(-3 * 3600)).main?.kind == .directions)
        #expect(ItemActions.make(for: flight, now: departure.addingTimeInterval(-3600)).main?.title == "Show Boarding Pass")
        #expect(ItemActions.make(for: japan.train, now: japan.train.departureTime!.addingTimeInterval(600)).main?.title == "Show Ticket")
        flight.documents.forEach { flight.modelContext?.delete($0) }
        try flight.modelContext?.save()
        #expect(ItemActions.make(for: flight, now: departure.addingTimeInterval(-3600)).main?.kind == .directions)
    }
}

@MainActor
@Suite("Country guide")
struct CountryGuideTests {
    private let book = GuideBook.shared

    @Test func everyFactNamesASecureSource() {
        #expect(DayKey(book.checkedOn) != nil && book.countries.count >= 5)
        #expect(Set(book.countries.map(\.code)).count == book.countries.count)
        for c in book.countries {
            for sources in [c.emergencySources, c.plugSources, c.tipping.sources, c.tapWater.sources] {
                #expect(!sources.isEmpty && sources.allSatisfy { $0.url.scheme == "https" && !$0.title.isEmpty }, "\(c.name)")
            }
            #expect(!c.emergency.isEmpty && c.emergency.allSatisfy { (2...3).contains($0.number.count) && $0.number.allSatisfy(\.isNumber) }, "\(c.name)")
            #expect(!c.plugs.isEmpty && (100...240).contains(c.voltage))
            if let language = c.language { #expect(book.phrasebooks[language]?.phrases.count ?? 0 >= 8, "\(c.name)") }
        }
        for phrasebook in book.phrasebooks.values { #expect(!phrasebook.sources.isEmpty) }
    }

    @Test func emergencyNumbersAreRight() {
        func numbers(_ code: String) -> Set<String> { Set(book.country(code)?.emergency.map(\.number) ?? []) }
        #expect(numbers("JP") == ["110", "119"])
        #expect(numbers("us") == ["911"])
        #expect(numbers("GB") == ["999", "112"])
        #expect(numbers("FR") == ["112", "15", "17", "18"])
        #expect(numbers("GR") == ["112", "166"])
    }

    @Test func adaptersDependOnBothCountries() throws {
        let us = try #require(book.country("US")), jp = try #require(book.country("JP")), gb = try #require(book.country("GB"))
        let fr = try #require(book.country("FR")), gr = try #require(book.country("GR"))
        #expect(jp.fit(from: us) == .fits && us.fit(from: jp) == .fits)
        #expect(gb.fit(from: us) == .needsAdapter)
        #expect(gr.fit(from: fr) == .some(["E"]))
    }

    @Test func everySampleTripOfYoursHasItsGuide() throws {
        let container = try Fixture.container()
        SampleDataSeeder.seed(context: container.mainContext, today: .today())
        for trip in try container.mainContext.fetch(FetchDescriptor<Trip>()) where trip.isMine {
            #expect(!trip.visitedCountryCodes.isEmpty)
            for code in trip.visitedCountryCodes { #expect(book.country(code) != nil, "\(trip.name) \(code)") }
            if trip.sampleKey == "japan" { #expect(trip.visitedCountryCodes == ["JP"], "The airport at home isn't visited") }
        }
        #expect(book.country("ZZ") == nil && book.country(nil) == nil)
    }
}

@MainActor
@Suite("Reminders and lists")
struct RemindersTests {
    private func reminders(_ trip: Trip, _ change: (inout ReminderSettings) -> Void = { _ in }, now: Date = Fixture.day("2027-01-01").anchorDate) -> [Reminder] {
        var settings = ReminderSettings()
        settings.isOn = true
        change(&settings)
        trip.reminders = settings
        return ReminderPlanner.reminders(for: trip, now: now, home: Fixture.tz("America/Chicago"))
    }

    @Test func aFlightRemindsAboutCheckInAndLeaving() throws {
        let japan = try Japan()
        #expect(ReminderPlanner.reminders(for: japan.trip).isEmpty, "Off until turned on")
        let flight = try #require(japan.trip.journeys.first { $0.serviceNumber == "UA 7" }), departure = try #require(flight.departureTime)
        let all = reminders(japan.trip)
        let checkIn = try #require(all.first { $0.id.contains("in-\(flight.id)") })
        #expect(checkIn.title == "Check in for United UA 7" && checkIn.date == departure.addingTimeInterval(-24 * 3600))
        let leave = try #require(all.first { $0.id.contains("go-\(flight.id)") })
        #expect(leave.title == "Leave in 20 minutes" && leave.date == departure.addingTimeInterval(-260 * 60))
        #expect(leave.body.contains("George Bush Intercontinental") && leave.body.contains("10:50"))
        let sooner = reminders(japan.trip) { $0.flightLead = 120; $0.checkIn = false }
        #expect(sooner.first { $0.id.contains("go-\(flight.id)") }?.date == departure.addingTimeInterval(-140 * 60))
        #expect(!sooner.contains { $0.id.contains("in-") })
        flight.status = .cancelled
        #expect(!reminders(japan.trip).contains { $0.id.contains("\(flight.id)") })
    }

    @Test func onlyWhatIsAheadInOrderAndWithinTheLimit() throws {
        let japan = try Japan()
        let all = reminders(japan.trip)
        #expect(all == all.sorted { ($0.date, $0.id) < ($1.date, $1.id) } && Set(all.map(\.id)).count == all.count)
        let middle = all[all.count / 2].date
        #expect(reminders(japan.trip, now: middle).allSatisfy { $0.date > middle })
        #expect(ReminderPlanner.next(for: [japan.trip], now: Fixture.day("2027-01-01").anchorDate, home: Fixture.tz("America/Chicago"), limit: 5) == Array(all.prefix(5)))
    }

    @Test func nothingPrivateReachesTheLockScreen() throws {
        let japan = try Japan()
        for j in japan.trip.journeys { j.bookingReference = "SECRETREF"; j.seat = "SECRETSEAT"; j.notes = "SECRETNOTE" }
        for d in japan.trip.diningVisits { d.reservationReference = "SECRETDINNER"; d.place?.address = "SECRETSTREET" }
        for reminder in reminders(japan.trip) {
            let content = ReminderCenter.request(for: reminder).content
            #expect(!"\(content.title) \(content.body) \(content.userInfo)".contains("SECRET"))
        }
    }

    @Test func aReminderFiresAtTheSameMomentAnywhere() throws {
        let japan = try Japan()
        let reminder = try #require(reminders(japan.trip).first { $0.id.contains("go-\(japan.train.id)") })
        let trigger = try #require(ReminderCenter.request(for: reminder).trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.dateComponents.timeZone == .gmt && !trigger.repeats)
        #expect(Calendar(identifier: .gregorian).date(from: trigger.dateComponents) == reminder.date)
    }

    @Test func unfinishedListsRemindTheEveningBefore() throws {
        let japan = try Japan()
        let open = japan.trip.listItems.filter { !$0.isDone }.count
        let list = try #require(reminders(japan.trip).first { $0.id.hasSuffix("list") })
        #expect(list.body == "\(open) things left on your lists.")
        #expect(list.date == japan.trip.startDay.adding(days: -1).date(hour: 18, minute: 0, in: Fixture.tz("America/Chicago")))
        japan.trip.listItems.forEach { $0.isDone = true }
        #expect(!reminders(japan.trip).contains { $0.id.hasSuffix("list") })
    }

    @Test func suggestionsComeFromTheTrip() throws {
        let japan = try Japan(), book = GuideBook.shared
        let fromUK = ListSuggestions.make(for: japan.trip, home: book.country("GB")).map(\.title)
        #expect(fromUK.contains("Passport") && fromUK.contains("Plug adapter (type A or B)") && fromUK.contains("Clothes for 8 days"))
        #expect(!ListSuggestions.make(for: japan.trip, home: book.country("US")).contains { $0.title.contains("adapter") })
        let context = try #require(japan.trip.modelContext)
        let count = japan.trip.listItems.count
        ListSuggestions.add(to: japan.trip, in: context)
        #expect(japan.trip.listItems.count == count, "Nothing is suggested twice")

        let weekend = Fixture.trip("Austin", "2027-06-04", "2027-06-06", in: context)
        weekend.destinations = [TripDestination(name: "Austin", country: "United States", countryCode: "US", latitude: 30, longitude: -97)]
        let short = ListSuggestions.make(for: weekend, home: book.country("US")).map(\.title)
        #expect(short.contains("ID card") && short.contains("Clothes for 3 days") && !short.contains("Check in online"))
    }
}
