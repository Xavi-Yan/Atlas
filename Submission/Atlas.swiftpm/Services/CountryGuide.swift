import Foundation

/// Facts a traveler needs in a country, bundled with the app. Every one names the page it came from
/// and the day it was checked; a country without checked facts has no guide.
nonisolated struct CountryGuide: Decodable, Identifiable, Sendable {
    struct Source: Decodable, Hashable, Sendable {
        let title: String
        let url: URL
    }

    struct Number: Decodable, Hashable, Sendable {
        let service: String
        let number: String
    }

    struct Fact: Decodable, Sendable {
        let short: String
        let text: String
        let sources: [Source]
    }

    let code: String
    let name: String
    let emergency: [Number]
    let emergencySources: [Source]
    let plugs: [String]
    let voltage: Int
    let plugSources: [Source]
    let tipping: Fact
    let tapWater: Fact
    /// Key into the phrasebook; nil where English is the local language.
    let language: String?

    var id: String { code }

    /// Whether plugs from home fit, when Atlas knows the home country.
    enum PlugFit: Equatable { case fits, some([String]), needsAdapter }

    func fit(from home: CountryGuide) -> PlugFit {
        let missing = home.plugs.filter { !plugs.contains($0) }
        if missing.isEmpty { return .fits }
        return missing.count == home.plugs.count ? .needsAdapter : .some(missing)
    }
}

nonisolated struct GuideBook: Decodable, Sendable {
    struct Phrase: Decodable, Identifiable, Sendable {
        let english: String
        let local: String
        let say: String
        var id: String { english }
    }

    struct Phrasebook: Decodable, Sendable {
        let name: String
        /// For the voice that reads it aloud.
        let voice: String
        let phrases: [Phrase]
        let sources: [CountryGuide.Source]
        /// The fluent speaker who approved the wording; empty until someone has.
        let checkedBy: String
    }

    let checkedOn: String
    let countries: [CountryGuide]
    let phrasebooks: [String: Phrasebook]

    @MainActor static let shared = load()

    @MainActor static func load(from bundle: Bundle = ResourceBundle.current) -> GuideBook {
        guard let url = bundle.url(forResource: "country_guide", withExtension: "json"), let data = try? Data(contentsOf: url),
              let book = try? JSONDecoder().decode(GuideBook.self, from: data) else {
            assertionFailure("country_guide.json is missing or damaged")
            return GuideBook(checkedOn: "", countries: [], phrasebooks: [:])
        }
        return book
    }

    func country(_ code: String?) -> CountryGuide? {
        guard let code else { return nil }
        return countries.first { $0.code == code.uppercased() }
    }

    /// The device's region: where its owner most likely bought their chargers.
    var home: CountryGuide? { country(Locale.current.region?.identifier) }
}
