import AVFoundation
import SwiftUI

/// Emergency numbers, plugs, tipping, water and phrases for the countries of a trip.
struct CountryGuideView: View {
    let trip: Trip
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String?
    @State private var speaker = AVSpeechSynthesizer()
    @State private var cantCall: String?

    private let book = GuideBook.shared

    var body: some View {
        let codes = trip.visitedCountryCodes
        let code = selected ?? codes.first
        AtlasNavigationStack {
            AtlasList {
                if codes.count > 1 {
                    Picker("Country", selection: Binding(get: { code ?? "" }, set: { selected = $0 })) {
                        ForEach(codes, id: \.self) { Text("\(Format.flag($0)) \(name(of: $0))").tag($0) }
                    }
                }
                if let guide = book.country(code) {
                    emergency(guide)
                    fact("Tap Water", "drop", guide.tapWater)
                    fact("Tipping", "banknote", guide.tipping)
                    plugs(guide)
                    if let language = guide.language, let phrasebook = book.phrasebooks[language] { phrases(phrasebook) }
                } else {
                    ContentUnavailableView(code == nil ? "No Country Yet" : "No Guide for \(name(of: code!)) Yet", systemImage: "book.closed",
                                           description: Text(code == nil ? "Add a destination or a hotel to this trip."
                                               : "Atlas only shows facts checked against official sources, and hasn't checked this country."))
                }
            }
            .navigationTitle(codes.count == 1 ? "\(name(of: codes[0])) Guide" : "Country Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert("This Device Can't Make Calls", isPresented: Binding(get: { cantCall != nil }, set: { if !$0 { cantCall = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text("From a phone, dial \(cantCall ?? "").") }
        }
        .presentationDetents([.large])
    }

    private func name(of code: String) -> String { book.country(code)?.name ?? Locale.current.localizedString(forRegionCode: code) ?? code }

    private func emergency(_ guide: CountryGuide) -> some View {
        Section {
            ForEach(guide.emergency, id: \.self) { entry in
                Button {
                    Task {
                        if let url = URL(string: "tel:\(entry.number)"), await UIApplication.shared.open(url) { return }
                        cantCall = entry.number
                    }
                } label: {
                    HStack {
                        Text(entry.service).foregroundStyle(Palette.text)
                        Spacer()
                        Text(entry.number).font(.atlas(.title2, .bold).monospacedDigit()).foregroundStyle(Palette.danger)
                        Image(systemName: "phone.fill").foregroundStyle(Palette.danger).accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("\(entry.service), call \(entry.number)")
            }
        } header: { Text("Emergency") } footer: { SourceLinks(sources: guide.emergencySources, checkedOn: book.checkedOn) }
    }

    private func fact(_ title: String, _ symbol: String, _ fact: CountryGuide.Fact) -> some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(fact.short).font(.atlas(.headline))
                    Text(fact.text).font(.subheadline)
                }
            } icon: { Image(systemName: symbol).foregroundStyle(Palette.accent) }
            .padding(.vertical, 2)
        } header: { Text(title) } footer: { SourceLinks(sources: fact.sources, checkedOn: book.checkedOn) }
    }

    private func plugs(_ guide: CountryGuide) -> some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Type \(guide.plugs.formatted(.list(type: .or))), \(guide.voltage) V").font(.atlas(.headline))
                    if let home = book.home, home.code != guide.code { Text(advice(guide, home)).font(.subheadline) }
                }
            } icon: { Image(systemName: "powerplug").foregroundStyle(Palette.accent) }
            .padding(.vertical, 2)
        } header: { Text("Plugs") } footer: { SourceLinks(sources: guide.plugSources, checkedOn: book.checkedOn) }
    }

    private func advice(_ guide: CountryGuide, _ home: CountryGuide) -> String {
        let fit = switch guide.fit(from: home) {
        case .fits: "Your plugs from home (\(home.name)) fit."
        case .some(let missing): "Type \(missing.formatted(.list(type: .or))) plugs from home (\(home.name)) need an adapter; the others fit."
        case .needsAdapter: "Your plugs from home (\(home.name)) need an adapter."
        }
        guard guide.voltage != home.voltage else { return fit }
        return fit + " The voltage is different (\(home.voltage) V at home), so check that your charger's label covers \(guide.voltage) V."
    }

    private func phrases(_ book: GuideBook.Phrasebook) -> some View {
        Section {
            ForEach(book.phrases) { phrase in
                Button {
                    speaker.stopSpeaking(at: .immediate)
                    let words = AVSpeechUtterance(string: phrase.local)
                    words.voice = AVSpeechSynthesisVoice(language: book.voice)
                    words.rate = AVSpeechUtteranceDefaultSpeechRate * 0.85
                    speaker.speak(words)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(phrase.english).font(.caption).foregroundStyle(Palette.textSecondary)
                            Text(phrase.local).font(.title3.weight(.semibold)).foregroundStyle(Palette.text)
                                .environment(\.locale, Locale(identifier: book.voice))
                            Text(phrase.say).font(.subheadline.italic()).foregroundStyle(Palette.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "speaker.wave.2").foregroundStyle(Palette.accent).accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("\(phrase.english), \(phrase.say)")
                .accessibilityHint("Says it in \(book.name)")
            }
        } header: { Text("\(book.name) Phrases") } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Tap a phrase to hear it.")
                SourceLinks(sources: book.sources, checkedOn: self.book.checkedOn)
            }
        }
    }
}

private struct SourceLinks: View {
    let sources: [CountryGuide.Source]
    let checkedOn: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(sources, id: \.self) { Link($0.title, destination: $0.url).tint(Palette.accent) }
            if let day = DayKey(checkedOn) { Text("Checked \(day.mediumText)") }
        }
        .font(.caption)
    }
}
