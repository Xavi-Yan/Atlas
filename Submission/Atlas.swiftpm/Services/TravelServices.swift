import Foundation

// The companies a trip item can hand over to. `app` addresses come from the link lists the companies
// publish for their own iPhone apps (apple-app-site-association, read 2026-12-27); `web` is the page
// to open when the app isn't installed. Nothing here is contacted by Atlas itself.

nonisolated struct TravelService: Equatable, Sendable {
    struct Page: Equatable, Sendable {
        /// Opens the company's app, if it is installed.
        var app: URL?
        var web: URL

        init(app: String? = nil, web: String) {
            self.app = app.flatMap(URL.init(string:))
            self.web = URL(string: web)!
        }
    }

    enum Kind: Sendable { case airline, rail, hotel }

    let name: String
    let kind: Kind
    /// Two-character airline code, as in "UA 7".
    var code: String? = nil
    /// Other names it goes by: an airline's full name, or the brands of a hotel group.
    var aliases: [String] = []
    /// Brands with everyday names, recognized only at the start of a hotel's name: "W Barcelona".
    var openings: [String] = []
    var checkIn: Page? = nil
    var manage: Page
}

extension TravelService {
    /// By the operator's name first, then by the code in front of the flight number.
    static func airline(operatorName: String, serviceNumber: String) -> TravelService? {
        let name = PlaceCatalog.normalize(operatorName)
        if !name.isEmpty, let match = all.first(where: { $0.kind == .airline && $0.goesBy(name) }) { return match }
        // An operator Atlas doesn't know may still use a partner's flight number, so don't guess.
        guard name.isEmpty, let code = serviceNumber.uppercased().firstMatch(of: /^([A-Z][A-Z0-9]|[0-9][A-Z]) ?\d{1,4}$/) else { return nil }
        return all.first { $0.code == String(code.1) }
    }

    static func rail(operatorName: String) -> TravelService? {
        let name = PlaceCatalog.normalize(operatorName)
        return all.first { $0.kind == .rail && $0.goesBy(name) }
    }

    /// By the brand saved with the hotel, or a brand name inside the hotel's own name.
    static func hotel(name: String, brand: String?, category: StayCategory) -> TravelService? {
        if category == .airbnb { return airbnb }
        let hotels = all.filter { $0.kind == .hotel }
        if let brand = brand.map(PlaceCatalog.normalize), !brand.isEmpty {
            return hotels.first { $0.goesBy(brand) }
        }
        if let match = hotels.first(where: { service in
            ([service.name] + service.aliases).contains { words(name).contains(words($0)) }
        }) { return match }
        // "Thompson Denver" is a Hyatt; "Thompson House Inn" is somebody's inn.
        let small = ["inn", "house", "motel", "lodge", "manor", "guesthouse", "guest", "b", "bed"]
        guard category == .hotel, !small.contains(where: { words(name).contains(words($0)) }) else { return nil }
        return hotels.first { $0.openings.contains { words(name).hasPrefix(words($0)) && words(name) != words($0) } }
    }

    /// " the ritz carlton kyoto ": whole words only, whatever the punctuation.
    private static func words(_ text: String) -> String {
        " " + PlaceCatalog.normalize(text).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " "
    }

    private func goesBy(_ normalized: String) -> Bool {
        ([name] + aliases + openings).contains { PlaceCatalog.normalize($0) == normalized }
    }

    static let airbnb = TravelService(name: "Airbnb", kind: .hotel, manage: Page(app: "https://www.airbnb.com/trips", web: "https://www.airbnb.com/trips"))

    static let all: [TravelService] = [
        // MARK: Airlines
        TravelService(name: "United", kind: .airline, code: "UA", aliases: ["United Airlines"],
                      checkIn: Page(app: "https://www.united.com/en/us/checkin/", web: "https://www.united.com/en/us/checkin"),
                      manage: Page(app: "https://www.united.com/en/us/manageres/mytrips", web: "https://www.united.com/en/us/manageres/mytrips")),
        TravelService(name: "American", kind: .airline, code: "AA", aliases: ["American Airlines"],
                      checkIn: Page(app: "https://www.aa.com/reservation/view/find-your-reservation", web: "https://www.aa.com/reservation/flightCheckInViewReservationsAccess.do"),
                      manage: Page(app: "https://www.aa.com/reservation/view/find-your-reservation", web: "https://www.aa.com/reservation/view/find-your-reservation")),
        TravelService(name: "Delta", kind: .airline, code: "DL", aliases: ["Delta Air Lines"],
                      checkIn: Page(app: "https://www.delta.com/checkin", web: "https://www.delta.com/checkin"),
                      manage: Page(app: "https://www.delta.com/my-trips/search", web: "https://www.delta.com/my-trips/search")),
        TravelService(name: "ANA", kind: .airline, code: "NH", aliases: ["All Nippon Airways"],
                      checkIn: Page(app: "https://www.ana.co.jp/anaapp/international/online-check-in", web: "https://www.ana.co.jp/en/us/"),
                      manage: Page(app: "https://www.ana.co.jp/anaapp/reservation", web: "https://www.ana.co.jp/en/us/")),
        TravelService(name: "JAL", kind: .airline, code: "JL", aliases: ["Japan Airlines"],
                      checkIn: Page(web: "https://www.jal.co.jp/jp/en/inter/boarding/online-checkin/"),
                      manage: Page(web: "https://www.jal.co.jp/jp/en/")),
        TravelService(name: "KLM", kind: .airline, code: "KL", aliases: ["KLM Royal Dutch Airlines"],
                      checkIn: Page(app: "https://www.klm.com/check-in", web: "https://www.klm.com/check-in"),
                      manage: Page(app: "https://www.klm.com/trip", web: "https://www.klm.com/trip")),
        TravelService(name: "Air France", kind: .airline, code: "AF",
                      checkIn: Page(web: "https://wwws.airfrance.us/check-in"),
                      manage: Page(web: "https://wwws.airfrance.us/")),
        TravelService(name: "Lufthansa", kind: .airline, code: "LH",
                      checkIn: Page(app: "https://www.lufthansa.com/deeplink/partner/myflights/cki", web: "https://www.lufthansa.com/us/en/online-check-in"),
                      manage: Page(app: "https://www.lufthansa.com/deeplink/partner/myflights/mmb", web: "https://www.lufthansa.com/us/en/overview-manage")),
        TravelService(name: "British Airways", kind: .airline, code: "BA",
                      checkIn: Page(web: "https://www.britishairways.com/content/information/checking-in-and-boarding/checking-in"),
                      manage: Page(web: "https://www.britishairways.com/travel/apis/public/en_us")),
        TravelService(name: "Iberia", kind: .airline, code: "IB",
                      checkIn: Page(app: "https://www.iberia.com/us/online-checkin/", web: "https://www.iberia.com/us/checkin-information/"),
                      manage: Page(app: "https://www.iberia.com/us/manage-my-booking/", web: "https://www.iberia.com/us/")),
        TravelService(name: "TAP Air Portugal", kind: .airline, code: "TP", aliases: ["TAP"],
                      checkIn: Page(web: "https://www.flytap.com/en-us/check-in"),
                      manage: Page(web: "https://www.flytap.com/en-us/")),
        TravelService(name: "Icelandair", kind: .airline, code: "FI",
                      checkIn: Page(web: "https://www.icelandair.com/support/pre-flight/check-in/"),
                      manage: Page(web: "https://www.icelandair.com/")),
        TravelService(name: "Korean Air", kind: .airline, code: "KE",
                      checkIn: Page(web: "https://www.koreanair.com/contents/plan-your-travel/check-in/self-check-in/online-check-in?hl=en"),
                      manage: Page(web: "https://www.koreanair.com/?hl=en")),
        TravelService(name: "Aeroméxico", kind: .airline, code: "AM",
                      checkIn: Page(app: "https://www.aeromexico.com/en-us/check-in/options", web: "https://www.aeromexico.com/en-us/check-in"),
                      manage: Page(app: "https://www.aeromexico.com/en-us/manage-your-booking/trips", web: "https://www.aeromexico.com/en-us")),

        // MARK: Trains
        TravelService(name: "Eurostar", kind: .rail,
                      manage: Page(app: "https://www.eurostar.com/customer-dashboard/en/booking", web: "https://www.eurostar.com/us-en/travel-info/your-trip/tickets")),

        // MARK: Hotels
        TravelService(name: "IHG", kind: .hotel,
                      aliases: ["InterContinental", "Kimpton", "Holiday Inn", "Crowne Plaza", "Hotel Indigo", "Staybridge Suites", "Candlewood Suites", "Six Senses",
                                "voco", "Vignette Collection", "Atwell Suites", "HUALUXE"],
                      manage: Page(app: "https://www.ihg.com/hotels/us/en/reservation", web: "https://www.ihg.com/")),
        TravelService(name: "Hyatt", kind: .hotel, aliases: ["Andaz", "Alila", "Miraval", "Thompson Hotels"], openings: ["Thompson", "The Standard"],
                      manage: Page(app: "https://www.hyatt.com/mobile", web: "https://www.hyatt.com/")),
        TravelService(name: "Marriott", kind: .hotel,
                      aliases: ["Sheraton", "Westin", "Ritz-Carlton", "St. Regis", "Courtyard by Marriott", "Moxy", "Aloft", "Le Méridien", "Fairfield by Marriott", "Residence Inn",
                                "Autograph Collection", "Tribute Portfolio", "Delta Hotels", "SpringHill Suites", "TownePlace Suites", "AC Hotel", "citizenM"], openings: ["W"],
                      manage: Page(app: "https://www.marriott.com/", web: "https://www.marriott.com/reservation/lookupReservation.mi")),
        TravelService(name: "Hilton", kind: .hotel, aliases: ["Conrad", "Waldorf Astoria", "DoubleTree", "Hampton Inn", "Embassy Suites",
                                                                 "LXR", "Curio Collection", "Tapestry Collection", "Homewood Suites", "Home2 Suites"],
                      manage: Page(web: "https://www.hilton.com/en/")),
        TravelService(name: "Accor", kind: .hotel, aliases: ["Fairmont", "Sofitel", "Novotel", "Mercure", "ibis", "Mövenpick", "Swissôtel",
                                                                "Raffles", "MGallery", "Mama Shelter", "25hours", "The Hoxton"], openings: ["Pullman"],
                      manage: Page(web: "https://all.accor.com/")),
    ]
}

/// The app that shows directions. Asked for once, and changed later in About.
nonisolated enum MapsApp: String, CaseIterable, Identifiable, Sendable {
    case google, apple
    static let key = "atlas.mapsApp"

    var id: String { rawValue }
    var title: String { self == .google ? "Google Maps" : "Apple Maps" }

    /// `place` is a name with its city or address. Bundled coordinates are approximate, and a place
    /// typed in by hand sits in the middle of its city, so they would lead to the wrong door.
    func directions(to place: String) -> URL {
        switch self {
        case .google: Self.url("https://www.google.com/maps/dir/", ["api": "1", "destination": place])
        case .apple: Self.url("https://maps.apple.com/directions", ["destination": place])
        }
    }

    /// Opening hours, phone number and reviews.
    func search(for place: String) -> URL {
        switch self {
        case .google: Self.url("https://www.google.com/maps/search/", ["api": "1", "query": place])
        case .apple: Self.url("https://maps.apple.com/search", ["query": place])
        }
    }

    static func url(_ base: String, _ query: KeyValuePairs<String, String>) -> URL {
        var components = URLComponents(string: base)!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        // A plus sign would be read as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacing("+", with: "%2B")
        return components.url!
    }
}
