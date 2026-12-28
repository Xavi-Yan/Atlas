import Foundation
import SwiftData
import UserNotifications

/// What a trip reminds about. Off until the traveler turns it on.
nonisolated struct ReminderSettings: Codable, Equatable, Sendable {
    var isOn = false
    var checkIn = true
    var leave = true
    var plans = true
    var lists = true
    /// Minutes before departure to leave. Atlas can't see traffic, so the traveler decides.
    var flightLead = 240
    var otherLead = 60
    var planLead = 45

    /// "Leave in 20 minutes" comes this long before it's time to go.
    static let notice = 20
}

nonisolated struct Reminder: Identifiable, Equatable, Sendable {
    let id: String
    let date: Date
    let timeZoneID: String
    let title: String
    let body: String
    let tripID: UUID
}

/// Works out a trip's reminders from its plan. Codes, seats and addresses are left out, because a
/// reminder shows on the lock screen.
enum ReminderPlanner {
    static func reminders(for trip: Trip, now: Date = .now, home: TimeZone = .current) -> [Reminder] {
        let settings = trip.reminders
        guard settings.isOn, trip.isMine else { return [] }
        var result: [Reminder] = []
        func add(_ id: String, _ date: Date, _ zone: TimeZone, _ title: String, _ body: String) {
            guard date > now else { return }
            result.append(Reminder(id: "\(trip.id)-\(id)", date: date, timeZoneID: zone.identifier, title: title, body: body, tripID: trip.id))
        }

        for j in trip.journeys where j.status == .planned || j.status == .booked {
            guard let departure = j.departureTime else { continue }
            let zone = j.departureTimeZone, time = Format.time(departure, in: zone)
            if settings.checkIn && j.mode == .flight {
                add("in-\(j.id)", departure.addingTimeInterval(-24 * 3600), zone, "Check in for \(j.title)",
                    "Most airlines open check-in about a day ahead. Yours departs tomorrow at \(time).")
            }
            if settings.leave {
                let lead = j.mode == .flight ? settings.flightLead : settings.otherLead
                let to = j.mode == .drive ? j.destination?.name : j.origin?.name
                add("go-\(j.id)", departure.addingTimeInterval(-Double(lead + ReminderSettings.notice) * 60), zone,
                    "Leave in \(ReminderSettings.notice) minutes", "\(to.map { "For \($0). " } ?? "")\(j.title) departs at \(time).")
            }
        }
        if settings.plans {
            for v in trip.visits where v.status == .planned {
                if let time = v.time { add("v-\(v.id)", time.addingTimeInterval(-Double(settings.planLead) * 60), v.timeZone, v.name, "At \(Format.time(time, in: v.timeZone)).") }
            }
            for d in trip.diningVisits where d.status == .planned {
                if let time = d.time { add("d-\(d.id)", time.addingTimeInterval(-Double(settings.planLead) * 60), d.timeZone, d.name, "At \(Format.time(time, in: d.timeZone)).") }
            }
        }
        let open = trip.listItems.filter { !$0.isDone }.count
        if settings.lists && open > 0 {
            add("list", trip.startDay.adding(days: -1).date(hour: 18, minute: 0, in: home), home, "\(trip.name) starts tomorrow",
                "\(Format.count(open, "thing")) left on your lists.")
        }
        return result.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }

    /// iOS keeps at most 64 waiting notifications for an app, so the soonest go first.
    static func next(for trips: [Trip], now: Date = .now, home: TimeZone = .current, limit: Int = 60) -> [Reminder] {
        Array(trips.flatMap { reminders(for: $0, now: now, home: home) }.sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(limit))
    }
}

/// Hands reminders to iOS, which shows them even when Atlas is closed or offline.
@MainActor
final class ReminderCenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderCenter()
    private static let prefix = "trip."
    /// Shows the trip a tapped reminder belongs to.
    var onOpen: ((UUID) -> Void)?
    private var running: Task<Void, Never>?

    /// Asks once; after that iOS answers for the traveler.
    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func isAllowed() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    /// Replaces everything Atlas scheduled before, so changed and deleted plans never leave a stale reminder.
    func sync(_ context: ModelContext) {
        let trips = (try? context.fetch(FetchDescriptor<Trip>())) ?? []
        let reminders = ReminderPlanner.next(for: trips)
        let previous = running
        running = Task {
            await previous?.value
            let center = UNUserNotificationCenter.current()
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard !reminders.isEmpty, await isAllowed() else { return }
            for reminder in reminders { try? await center.add(Self.request(for: reminder)) }
        }
    }

    static func request(for reminder: Reminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.userInfo = ["trip": reminder.tripID.uuidString]
        // A fixed moment, whatever time zone the device is in by then.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        var moment = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: reminder.date)
        moment.timeZone = .gmt
        return UNNotificationRequest(identifier: prefix + reminder.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: moment, repeats: false))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = (response.notification.request.content.userInfo["trip"] as? String).flatMap(UUID.init(uuidString:))
        await MainActor.run { if let id { ReminderCenter.shared.onOpen?(id) } }
    }
}

/// A first list made from the trip itself. Ordinary rules, so it works offline on every device.
enum ListSuggestions {
    static func make(for trip: Trip, book: GuideBook = .shared, home: CountryGuide? = GuideBook.shared.home) -> [(list: TripList, title: String)] {
        let countries = trip.visitedCountryCodes
        let origin = trip.journeys.sorted { $0.departureDay < $1.departureDay }.first?.origin?.countryCode.uppercased() ?? home?.code
        let isAbroad = countries.contains { $0 != origin }
        let flies = trip.journeys.contains { $0.mode == .flight && $0.status != .cancelled }
        let nights = max(1, trip.startDay.days(to: trip.endDay))
        let adapters = Set(countries.compactMap(book.country).filter { guide in home.map { guide.code != $0.code && guide.fit(from: $0) != .fits } ?? false }.flatMap(\.plugs))

        var before = [String](), pack = [String]()
        if isAbroad { before.append("Check passport expiry and entry rules") }
        before.append("Save tickets in the travel wallet")
        if flies { before.append("Check in online") }
        before.append("Tell your bank you're traveling")
        before.append("Download maps for offline use")

        pack.append(isAbroad ? "Passport" : "ID card")
        pack.append("Phone and charger")
        if !adapters.isEmpty { pack.append("Plug adapter (type \(adapters.sorted().joined(separator: " or ")))") }
        pack.append("Wallet and a backup card")
        pack.append("Medicine you take")
        pack.append("Clothes for \(Format.count(min(nights + 1, 8), "day"))")
        pack.append("Toiletries")
        pack.append("Comfortable shoes")
        if flies { pack.append("Headphones") }
        if trip.diningVisits.contains(where: { !$0.reservationReference.isEmpty }) { pack.append("Something nice for dinner") }
        return before.map { (.before, $0) } + pack.map { (.pack, $0) }
    }

    /// Adds only what isn't on the lists yet.
    static func add(to trip: Trip, in context: ModelContext) {
        let have = Set(trip.listItems.map { PlaceCatalog.normalize($0.title) })
        var order = (trip.listItems.map(\.order).max() ?? -1) + 1
        for suggestion in make(for: trip) where !have.contains(PlaceCatalog.normalize(suggestion.title)) {
            let item = ListItem(title: suggestion.title, list: suggestion.list, order: order)
            context.insert(item)
            item.trip = trip
            order += 1
        }
    }
}
