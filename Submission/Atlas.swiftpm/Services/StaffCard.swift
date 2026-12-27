import Foundation

// "Show This to Staff": what a traveler holds up at a station, airport, pier or hotel.
// Every sentence was written in advance (`staff_phrases.json`). Nothing is translated while the
// app runs, because a wrong word here sends someone who can't use stairs the wrong way.

/// Which end of the journey the traveler is asking about. At a hotel, arriving is check-in.
nonisolated enum StaffSide: String, CaseIterable, Identifiable, Codable, Sendable {
    case departing, arriving
    var id: String { rawValue }
    var title: String { self == .departing ? "Departing" : "Arriving" }
}

/// Where a request makes sense.
nonisolated enum StaffSetting: String, Decodable, Sendable { case journey, stay }

/// The bundled sentences, train names and languages.
struct StaffPhrasebook: Decodable {
    struct Language: Decodable {
        let code: String
        let name: String
        let countries: [String]
        /// The fluent speaker who approved the wording; empty until someone has.
        let checkedBy: String
        /// "{name}{number}号" turns "Nozomi 225" into のぞみ225号.
        let numbered: String
        let services: [String: String]

        /// The service as local staff know it, or nil when Atlas has no local name for it.
        func serviceName(_ service: String) -> String? {
            if let exact = services[service] { return exact }
            guard let match = service.wholeMatch(of: /(.+) (\d+)/), let name = services[String(match.1)] else { return nil }
            return numbered.replacing("{name}", with: name).replacing("{number}", with: String(match.2))
        }
    }

    struct Request: Decodable, Identifiable {
        let id: String
        let symbol: String
        /// Set when the question makes sense at only one end of the journey.
        let side: StaffSide?
        /// Where it is offered; only on journeys when missing.
        let settings: [StaffSetting]?
        let text: [String: [String: String]]

        /// `mode` is nil at a hotel.
        func text(in language: String, mode: TravelMode?, side: StaffSide) -> String? {
            phrases(in: language, mode: mode, side: side)?.joined()
        }

        /// The sentence split where a line may break. Japanese has no spaces, so without this large
        /// print breaks in the middle of words.
        func phrases(in language: String, mode: TravelMode?, side: StaffSide) -> [String]? {
            guard let versions = text[language] else { return nil }
            let sentence = (side == .arriving ? versions["arriving"] : nil) ?? mode.flatMap { versions[$0.rawValue] } ?? versions["default"]
            return sentence?.split(separator: "|").map(String.init)
        }
    }

    let languages: [Language]
    let requests: [Request]

    static let shared = StaffPhrasebook.load()

    static func load(from bundle: Bundle = ResourceBundle.current) -> StaffPhrasebook {
        guard let url = bundle.url(forResource: "staff_phrases", withExtension: "json"), let data = try? Data(contentsOf: url),
              let book = try? JSONDecoder().decode(StaffPhrasebook.self, from: data) else {
            assertionFailure("staff_phrases.json is missing or damaged")
            return StaffPhrasebook(languages: [], requests: [])
        }
        return book
    }

    func language(forCountry code: String) -> Language? { languages.first { $0.countries.contains(code.uppercased()) } }

    func requests(for side: StaffSide, in setting: StaffSetting = .journey) -> [Request] {
        requests.filter { ($0.side == nil || $0.side == side) && ($0.settings ?? [.journey]).contains(setting) }
    }

    /// The saved choice if it makes sense here, else the first request.
    func request(id: String, side: StaffSide, in setting: StaffSetting = .journey) -> Request? {
        let available = requests(for: side, in: setting)
        return available.first { $0.id == id } ?? available.first
    }
}

/// Everything on the card. Seat, room, booking reference, price and notes are deliberately left out:
/// a stranger is about to read this.
struct StaffCard: Equatable {
    /// One line of the card: the staff's language first, English under it.
    struct Line: Equatable {
        var english: String
        var local: String?
        /// `local` split where a line may break; empty when it may break anywhere.
        var localPhrases: [String] = []
    }

    /// "ja" when the card has local wording, nil for English only.
    let languageCode: String?
    let place: Line
    /// The train and where it goes, or the dates of a stay.
    let detail: Line?
    let time: Line?
    let request: Line
    /// Tells the traveler why the card is only in English.
    let englishOnlyReason: String?

    static func make(for journey: Journey, side: StaffSide, requestID: String, book: StaffPhrasebook = .shared,
                     catalog: PlaceCatalog = .shared) -> StaffCard? {
        guard let place = side == .departing ? journey.origin : journey.destination,
              let request = book.request(id: requestID, side: side) else { return nil }
        return make(at: place, request: request, mode: journey.mode, side: side, book: book, catalog: catalog) { language, line in
            (journeyLine(journey, language: language, destination: journey.destination.map(line)),
             timeLine(journey, side: side, languageCode: language?.code))
        }
    }

    static func make(for stay: Stay, side: StaffSide, requestID: String, book: StaffPhrasebook = .shared,
                     catalog: PlaceCatalog = .shared) -> StaffCard? {
        guard let place = stay.place, let request = book.request(id: requestID, side: side, in: .stay) else { return nil }
        return make(at: place, request: request, mode: nil, side: side, book: book, catalog: catalog) { language, _ in
            (datesLine(stay, languageCode: language?.code), timeLine(stay, side: side, languageCode: language?.code))
        }
    }

    /// `lines` writes the detail and time once the card's language is known.
    private static func make(at place: Place, request: StaffPhrasebook.Request, mode: TravelMode?, side: StaffSide,
                             book: StaffPhrasebook, catalog: PlaceCatalog,
                             lines: (StaffPhrasebook.Language?, (Place) -> Line) -> (detail: Line?, time: Line?)) -> StaffCard? {
        guard let english = request.text(in: "en", mode: mode, side: side) else { return nil }
        let country = place.countryCode
        let found = book.language(forCountry: country)
        let language = found.flatMap { $0.code == "en" ? nil : $0 }
        let localRequest = language.flatMap { request.phrases(in: $0.code, mode: mode, side: side) }
        // All or nothing: half a card in Japanese would hide that the question itself isn't.
        let local = localRequest == nil ? nil : language

        func line(_ place: Place) -> Line {
            Line(english: place.name, local: local == nil || place.countryCode != country ? nil : localName(of: place, in: catalog))
        }

        let (detail, time) = lines(local, line)
        return StaffCard(
            languageCode: local?.code,
            place: line(place),
            detail: detail,
            time: time,
            request: Line(english: english, local: localRequest?.joined(), localPhrases: localRequest ?? []),
            englishOnlyReason: found == nil || (language != nil && localRequest == nil)
                ? "English only. Atlas doesn't have this in the language spoken in \(place.countryName.isEmpty ? "this country" : place.countryName)." : nil)
    }

    /// The bundled local name, unless the traveler renamed the place.
    private static func localName(of place: Place, in catalog: PlaceCatalog) -> String? {
        guard let id = place.catalogID, let entry = catalog.entry(id: id), entry.name == place.name else { return nil }
        return entry.localName
    }

    /// "Nozomi 225 to Kyoto Station" / "のぞみ225号 → 京都駅"
    private static func journeyLine(_ journey: Journey, language: StaffPhrasebook.Language?, destination: Line?) -> Line? {
        let service = [journey.serviceNumber, journey.operatorName].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        let name = service.isEmpty ? journey.mode.title : service
        guard let destination else { return service.isEmpty ? nil : Line(english: name) }
        var line = Line(english: "\(name) to \(destination.english)")
        if let language {
            let localService = service.isEmpty ? nil : language.serviceName(service)
            // Only when there is something local to show; "JL 112 → 羽田空港" counts.
            if localService != nil || destination.local != nil {
                line.local = [service.isEmpty ? nil : localService ?? service, destination.local ?? destination.english]
                    .compactMap { $0 }.joined(separator: " → ")
            }
        }
        return line
    }

    private static func timeLine(_ journey: Journey, side: StaffSide, languageCode: String?) -> Line? {
        let moment = side == .departing ? journey.departureTime : journey.currentArrival
        let zone = side == .departing ? journey.departureTimeZone : journey.arrivalTimeZone
        guard let moment else {
            guard side == .departing else { return nil }
            // A date without a time: noon only carries the date.
            let noon = journey.departureDay.date(hour: 12, minute: 0, in: zone)
            return Line(english: "Departs \(Format.day(noon, in: zone))", local: languageCode == "ja" ? japanese(noon, in: zone, time: false) + "発" : nil)
        }
        return Line(english: "\(side == .departing ? "Departs" : "Arrives") \(Format.day(moment, in: zone)) at \(Format.time(moment, in: zone))",
                    local: languageCode == "ja" ? japanese(moment, in: zone, time: true) + (side == .departing ? "発" : "着") : nil)
    }

    /// "Thu, May 20 – Sun, May 23 (3 nights)" / "5月20日(木)〜5月23日(日)(3泊)"
    private static func datesLine(_ stay: Stay, languageCode: String?) -> Line {
        let zone = stay.timeZone
        let first = stay.checkInDay.date(hour: 12, minute: 0, in: zone), last = stay.checkOutDay.date(hour: 12, minute: 0, in: zone)
        let nights = stay.nights
        var line = Line(english: "\(Format.day(first, in: zone)) – \(Format.day(last, in: zone))" + (nights > 0 ? " (\(Format.count(nights, "night").replacing(" ", with: "\u{00A0}")))" : ""))
        if languageCode == "ja" {
            line.localPhrases = [japanese(first, in: zone, time: false) + "〜", japanese(last, in: zone, time: false)] + (nights > 0 ? ["(\(nights)泊)"] : [])
            line.local = line.localPhrases.joined()
        }
        return line
    }

    private static func timeLine(_ stay: Stay, side: StaffSide, languageCode: String?) -> Line? {
        guard let moment = side == .arriving ? stay.checkInTime : stay.checkOutTime else { return nil }
        return Line(english: "\(side == .arriving ? "Check-in" : "Check-out") at \(Format.time(moment, in: stay.timeZone))",
                    local: languageCode == "ja" ? (side == .arriving ? "チェックイン " : "チェックアウト ") + japanese(moment, in: stay.timeZone, format: "H:mm") : nil)
    }

    /// "5月23日(日) 11:00": Japanese timetables use the 24-hour clock.
    private static func japanese(_ date: Date, in zone: TimeZone, time: Bool) -> String {
        japanese(date, in: zone, format: time ? "M月d日(E) H:mm" : "M月d日(E)")
    }

    private static func japanese(_ date: Date, in zone: TimeZone, format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

extension Journey {
    /// Journeys with staff to ask, that aren't over: not drives, and not completed or cancelled ones.
    func canShowToStaff(today: DayKey) -> Bool {
        guard mode != .drive, status == .planned || status == .booked, origin != nil || destination != nil else { return false }
        let lastDay = currentArrival.map { DayKey($0, timeZone: arrivalTimeZone) } ?? departureDay
        return max(lastDay, departureDay) >= today
    }

    /// Departing until the departure time, then arriving. Falls back to whichever end is known.
    func staffSide(now: Date = .now) -> StaffSide {
        if origin == nil { return .arriving }
        if destination == nil { return .departing }
        guard let departed = actualDeparture ?? departureTime else {
            return DayKey(now, timeZone: departureTimeZone) > departureDay ? .arriving : .departing
        }
        return now < departed ? .departing : .arriving
    }
}

extension Stay {
    /// Stays with a front desk that aren't over; an apartment has nobody to show a card to.
    func canShowToStaff(today: DayKey) -> Bool {
        guard place != nil, category != .airbnb, category != .vacationRental else { return false }
        return (bookingStatus == .planned || bookingStatus == .booked) && checkOutDay >= today
    }

    /// Check-in through the first night, including an arrival after midnight; check-out after that.
    func staffSide(now: Date = .now) -> StaffSide {
        now < checkInDay.adding(days: 1).date(hour: 6, minute: 0, in: timeZone) ? .arriving : .departing
    }
}

/// What a card is about.
enum StaffSubject: Identifiable {
    case journey(Journey)
    case stay(Stay)

    var id: UUID {
        switch self {
        case .journey(let journey): journey.id
        case .stay(let stay): stay.id
        }
    }

    var setting: StaffSetting {
        switch self {
        case .journey: .journey
        case .stay: .stay
        }
    }

    /// Nil at a hotel, where wording doesn't depend on how the traveler got there.
    var mode: TravelMode? {
        if case .journey(let journey) = self { return journey.mode } else { return nil }
    }

    /// The ends the traveler can switch between.
    var sides: [StaffSide] {
        switch self {
        case .journey(let journey): journey.origin != nil && journey.destination != nil ? [.departing, .arriving] : []
        case .stay: [.arriving, .departing]
        }
    }

    func title(of side: StaffSide) -> String {
        switch self {
        case .journey: side.title
        case .stay: side == .arriving ? "Check-in" : "Check-out"
        }
    }

    func canShow(today: DayKey) -> Bool {
        switch self {
        case .journey(let journey): journey.canShowToStaff(today: today)
        case .stay(let stay): stay.canShowToStaff(today: today)
        }
    }

    func side(now: Date = .now) -> StaffSide {
        switch self {
        case .journey(let journey): journey.staffSide(now: now)
        case .stay(let stay): stay.staffSide(now: now)
        }
    }

    func card(side: StaffSide, requestID: String) -> StaffCard? {
        switch self {
        case .journey(let journey): StaffCard.make(for: journey, side: side, requestID: requestID)
        case .stay(let stay): StaffCard.make(for: stay, side: side, requestID: requestID)
        }
    }
}
