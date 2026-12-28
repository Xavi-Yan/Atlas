import Foundation

/// One thing the traveler can do with an item, in Atlas or in another app.
struct ItemAction: Identifiable, Equatable {
    enum Kind: String { case document, checkIn, manage, directions, info, status, staffCard, ride, call, website }

    enum Target: Equatable {
        case page(TravelService.Page)
        case directions(String)
        case search(String)
        case call(number: String, url: URL)
        case staffCard
        case document(WalletDocument)
    }

    let kind: Kind
    /// On the main button.
    let title: String
    /// On a small button.
    let shortTitle: String
    let symbol: String
    let target: Target
    /// The company or place it leads to.
    var name = ""
    /// Copied first, so it can be pasted in the other app.
    var copies: Copy?
    var id: Kind { kind }

    struct Copy: Equatable {
        let what: String
        let text: String
    }
}

/// The action that fits the item right now, and the others in order of use.
struct ItemActions: Equatable {
    var main: ItemAction?
    var others: [ItemAction] = []

    var isEmpty: Bool { main == nil && others.isEmpty }

    init() {}

    /// The first of `preferred` that exists becomes the main action.
    private init(_ actions: [ItemAction?], preferred: [ItemAction.Kind]) {
        let actions = actions.compactMap { $0 }
        main = preferred.lazy.compactMap { kind in actions.first { $0.kind == kind } }.first
        others = actions.filter { $0 != main }
    }

    // MARK: Journeys

    /// Airlines open check-in about a day ahead, and a few hours before departure getting to the
    /// airport matters more.
    static func make(for journey: Journey, now: Date = .now) -> ItemActions {
        guard journey.status == .planned || journey.status == .booked else { return ItemActions() }
        let zone = journey.departureTimeZone
        let departure = journey.actualDeparture ?? journey.departureTime
        // Without a time, the whole day counts.
        let leaves = departure ?? journey.departureDay.adding(days: 1).date(hour: 0, minute: 0, in: zone)
        let ends = journey.currentArrival ?? leaves.addingTimeInterval(journey.mode == .flight ? 18 * 3600 : 6 * 3600)
        guard now < ends else { return ItemActions() }
        let hasLeft = now >= leaves
        let hoursLeft = leaves.timeIntervalSince(now) / 3600
        let staff = journey.canShowToStaff(today: DayKey(now, timeZone: zone)) ? staffCard : nil

        switch journey.mode {
        case .flight:
            let airline = TravelService.airline(operatorName: journey.operatorName, serviceNumber: journey.serviceNumber)
            let copy = code(journey.bookingReference, "Booking reference")
            let status = flightStatus(journey)
            let pass = document(in: journey.documents)
            if hasLeft { return ItemActions([status, staff, pass], preferred: [.status]) }
            return ItemActions([
                pass,
                hoursLeft <= 24 ? airline.flatMap { checkIn($0, journey, copy) } : nil,
                directions(to: journey.origin), status, staff,
                airline.map { manage($0, title: "Manage Booking", copy) }, ride(to: journey.origin),
                // At the airport by now, where the pass is what everyone asks for.
            ], preferred: hoursLeft <= 1.5 ? [.document, .directions] : hoursLeft <= 4 ? [.directions] : [.checkIn, .manage, .directions])
        case .drive:
            return ItemActions([directions(to: journey.destination), info(journey.destination)], preferred: [.directions])
        case .train, .bus, .ferry:
            let company = TravelService.rail(operatorName: journey.operatorName)
            let ticket = document(in: journey.documents)
            if hasLeft { return ItemActions([ticket, staff], preferred: [.document]) }
            return ItemActions([directions(to: journey.origin), ticket, staff,
                                company.map { manage($0, title: "Open \($0.name)", code(journey.bookingReference, "Booking reference")) },
                                ride(to: journey.origin)], preferred: [.directions])
        }
    }

    // MARK: Stays

    static func make(for stay: Stay, now: Date = .now) -> ItemActions {
        guard let place = stay.place, stay.bookingStatus != .cancelled else { return ItemActions() }
        let today = DayKey(now, timeZone: stay.timeZone)
        let contact = [call(place), website(place)]
        // Something may have been left in the room, so the hotel can still be called afterwards.
        guard stay.bookingStatus != .completed, today <= stay.checkOutDay else { return ItemActions(contact, preferred: []) }
        let company = TravelService.hotel(name: place.name, brand: place.brand, category: stay.category)
        return ItemActions([
            directions(to: place),
            company.map { manage($0, title: "Open \($0.name)", code(stay.confirmationCode, "Confirmation number")) },
            document(in: stay.documents),
            stay.canShowToStaff(today: today) ? staffCard : nil,
        ] + contact + [ride(to: place), info(place)],
        preferred: today < stay.checkInDay ? [.manage, .directions] : [.directions])
    }

    // MARK: Places and restaurants

    static func make(for visit: Visit, now: Date = .now) -> ItemActions {
        make(for: visit.place, documents: visit.documents, status: visit.status, day: visit.day, now: now)
    }

    static func make(for dining: DiningVisit, now: Date = .now) -> ItemActions {
        make(for: dining.place, documents: dining.documents, status: dining.status, day: dining.day, now: now)
    }

    private static func make(for place: Place?, documents: [WalletDocument], status: VisitStatus, day: DayKey, now: Date) -> ItemActions {
        guard let place else { return ItemActions() }
        let contact = [call(place), website(place)]
        // Dinner can end after midnight, so yesterday's plans still count until they're marked.
        guard status == .planned, day.adding(days: 1) >= DayKey(now, timeZone: place.timeZone) else { return ItemActions(contact, preferred: []) }
        return ItemActions([directions(to: place), document(in: documents), info(place)] + contact + [ride(to: place)], preferred: [.directions])
    }

    // MARK: The actions

    static let staffCard = ItemAction(kind: .staffCard, title: "Show This to Staff", shortTitle: "Staff Card", symbol: "person.text.rectangle", target: .staffCard)

    /// The boarding pass or ticket if there is one, else the newest document.
    private static func document(in documents: [WalletDocument]) -> ItemAction? {
        func rank(_ d: WalletDocument) -> Int { d.kind == .boardingPass ? 0 : d.kind == .ticket ? 1 : 2 }
        guard let best = documents.min(by: { (rank($0), $1.createdAt) < (rank($1), $0.createdAt) }) else { return nil }
        return ItemAction(kind: .document, title: "Show \(best.kind.title)", shortTitle: best.kind == .boardingPass ? "Pass" : best.kind.title,
                          symbol: best.kind.symbol, target: .document(best), name: best.title)
    }

    private static func checkIn(_ service: TravelService, _ journey: Journey, _ copy: ItemAction.Copy?) -> ItemAction? {
        guard var page = service.checkIn else { return nil }
        let isDomestic = journey.origin?.countryCode == "JP" && journey.destination?.countryCode == "JP"
        if isDomestic {
            // JAL's online check-in is for international flights, and ANA has a page for each.
            if service.code == "JL" { return nil }
            if service.code == "NH" { page.app = URL(string: "https://www.ana.co.jp/anaapp/domestic/online-check-in") }
        }
        return ItemAction(kind: .checkIn, title: "Check In with \(service.name)", shortTitle: "Check In", symbol: "checkmark.seal",
                          target: .page(page), name: service.name, copies: copy)
    }

    private static func manage(_ service: TravelService, title: String, _ copy: ItemAction.Copy?) -> ItemAction {
        ItemAction(kind: .manage, title: title, shortTitle: service.name, symbol: "ticket", target: .page(service.manage), name: service.name, copies: copy)
    }

    private static func directions(to place: Place?) -> ItemAction? {
        guard let place, !place.searchText.isEmpty else { return nil }
        return ItemAction(kind: .directions, title: "Directions", shortTitle: "Directions", symbol: "arrow.triangle.turn.up.right.diamond",
                          target: .directions(place.searchText), name: place.name)
    }

    private static func info(_ place: Place?) -> ItemAction? {
        guard let place, !place.searchText.isEmpty else { return nil }
        return ItemAction(kind: .info, title: "Hours and Info", shortTitle: "Hours", symbol: "clock", target: .search(place.searchText), name: place.name)
    }

    /// Uber needs an exact point to fill in a destination, and Atlas's are approximate, so the name
    /// is copied for the traveler to paste and confirm.
    private static func ride(to place: Place?) -> ItemAction? {
        guard let place, !place.searchText.isEmpty else { return nil }
        return ItemAction(kind: .ride, title: "Get a Ride", shortTitle: "Uber", symbol: "car",
                          target: .page(.init(app: "https://m.uber.com/ul/?action=setPickup&pickup=my_location", web: "https://www.uber.com/")),
                          name: "Uber", copies: .init(what: "Destination", text: place.searchText))
    }

    private static func flightStatus(_ journey: Journey) -> ItemAction? {
        let number = journey.serviceNumber.trimmingCharacters(in: .whitespaces)
        guard !number.isEmpty else { return nil }
        // The day matters: the same number flies every day.
        let day = journey.departureDay.mediumText
        let url = MapsApp.url("https://www.google.com/search", ["q": "\(number) flight status \(day)"])
        return ItemAction(kind: .status, title: "Flight Status", shortTitle: "Status", symbol: "dot.radiowaves.left.and.right",
                          target: .page(.init(web: url.absoluteString)), name: "Google")
    }

    private static func call(_ place: Place) -> ItemAction? {
        guard let phone = place.phone, let url = Contact.callURL(phone) else { return nil }
        return ItemAction(kind: .call, title: "Call", shortTitle: "Call", symbol: "phone", target: .call(number: phone, url: url), name: place.name)
    }

    private static func website(_ place: Place) -> ItemAction? {
        guard let url = place.website.flatMap(Contact.websiteURL) else { return nil }
        return ItemAction(kind: .website, title: "Website", shortTitle: "Website", symbol: "safari",
                          target: .page(.init(app: url.absoluteString, web: url.absoluteString)), name: place.name)
    }

    private static func code(_ text: String, _ what: String) -> ItemAction.Copy? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : .init(what: what, text: text)
    }
}

/// Reads phone numbers and web addresses the way people type them.
nonisolated enum Contact {
    static func callURL(_ text: String) -> URL? {
        let isInternational = text.trimmingCharacters(in: .whitespaces).hasPrefix("+")
        // In "+81 (0)75" the zero is only dialed inside the country.
        let digits = (isInternational ? text.replacing("(0)", with: "") : text).filter { $0.isASCII && $0.isNumber }
        guard (3...15).contains(digits.count), !text.contains(where: \.isLetter) else { return nil }
        return URL(string: "tel:" + (isInternational ? "+" : "") + digits)
    }

    /// "example.com" → https://example.com. Only web addresses: nothing that could start something else.
    static func websiteURL(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        let full = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".") else { return nil }
        return url
    }
}

extension Place {
    /// What to type into a maps app to find it.
    var searchText: String {
        let area = address.flatMap { $0.isEmpty ? nil : $0 } ?? locality
        return [name, area].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
