import Network
import SwiftUI

/// The main action of an item as a large button, and the others beside each other under it.
struct ItemActionsView: View {
    let actions: ItemActions
    var staffSubject: StaffSubject?

    @AppStorage(MapsApp.key) private var mapsApp: MapsApp?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Waits for the traveler to pick a maps app.
    @State private var waiting: ItemAction?
    @State private var problem: Problem?
    @State private var copied: String?
    @State private var showsStaffCard = false
    @State private var document: WalletDocument?

    private struct Problem {
        let title: String
        let message: String
    }

    var body: some View {
        if !actions.isEmpty {
            VStack(spacing: 8) {
                if let main = actions.main { mainButton(main) }
                if !actions.others.isEmpty { otherButtons }
                if let copied {
                    Label(copied, systemImage: "doc.on.clipboard")
                        .font(.caption).foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
            }
            .confirmationDialog("Which maps app do you use?", isPresented: Binding(get: { waiting != nil }, set: { if !$0 { waiting = nil } }),
                                titleVisibility: .visible, presenting: waiting) { action in
                ForEach(MapsApp.allCases) { app in
                    Button(app.title) {
                        mapsApp = app
                        perform(action)
                    }
                }
            } message: { _ in
                Text("Atlas will remember it. You can change it in About, on the Footprints tab.")
            }
            .alert(problem?.title ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }), presenting: problem) { _ in
                if staffSubject != nil && actions.others.contains(where: { $0.kind == .staffCard }) {
                    Button("Show Staff Card") { showsStaffCard = true }
                }
                Button("OK", role: .cancel) {}
            } message: { Text($0.message) }
            .fullScreenCover(isPresented: $showsStaffCard) {
                if let staffSubject { StaffCardView(subject: staffSubject) }
            }
            .fullScreenCover(item: $document) { DocumentViewer(document: $0) }
            .task { _ = Connection.shared }
        }
    }

    // MARK: Buttons

    private func mainButton(_ action: ItemAction) -> some View {
        Button { perform(action) } label: {
            HStack(spacing: 12) {
                Image(systemName: action.symbol).font(.title3.weight(.semibold))
                VStack(alignment: .leading, spacing: 1) {
                    Text(action.title).font(.headline)
                    if let caption = caption(of: action) {
                        Text(caption).font(.caption).opacity(0.85)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if action.kind != .staffCard && action.kind != .document { Image(systemName: "arrow.up.forward").font(.footnote.weight(.semibold)).opacity(0.85) }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4).padding(.vertical, 3)
        }
        .buttonStyle(.atlasProminent)
    }

    private func caption(of action: ItemAction) -> String? {
        if let copy = action.copies {
            let copies = "copies your \(copy.what.lowercased())"
            return action.title.contains(action.name) ? copies.prefix(1).uppercased() + copies.dropFirst() : "\(action.name) · \(copies)"
        }
        if action.kind == .document { return "From your travel wallet" }
        if action.kind == .manage { return action.title.contains(action.name) ? nil : action.name }
        if action.kind == .directions { return "To \(action.name)" }
        return nil
    }

    @ViewBuilder private var otherButtons: some View {
        if typeSize.isAccessibilitySize {
            ForEach(actions.others) { action in
                Button { perform(action) } label: {
                    Label(action.title, systemImage: action.symbol).fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.atlas)
            }
        } else {
            let visible = actions.others.count > 4 ? 3 : 4
            HStack(alignment: .top, spacing: 8) {
                ForEach(actions.others.prefix(visible)) { action in
                    Button { perform(action) } label: { tile(action.shortTitle, action.symbol) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(action.kind == .manage ? "Open \(action.name)" : action.title)
                }
                if actions.others.count > visible {
                    Menu {
                        ForEach(actions.others.dropFirst(visible)) { action in
                            Button(action.kind == .manage ? "Open \(action.name)" : action.title, systemImage: action.symbol) { perform(action) }
                        }
                    } label: { tile("More", "ellipsis") }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func tile(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(height: 20)
            Text(title).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Palette.accent)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9).padding(.horizontal, 4)
        .cardBackground()
        .contentShape(.rect)
    }

    // MARK: Doing it

    private func perform(_ action: ItemAction) {
        if let copy = action.copies {
            Clipboard.copy(copy.text)
            withAnimation(.snappy) { copied = "\(copy.what) copied. Paste it in \(action.name)." }
        }
        switch action.target {
        case .staffCard:
            showsStaffCard = true
        case .document(let document):
            self.document = document
        case .directions(let place), .search(let place):
            guard let mapsApp else { return waiting = action }
            let url = action.kind == .directions ? mapsApp.directions(to: place) : mapsApp.search(for: place)
            open(.init(app: mapsApp == .google ? url.absoluteString : nil, web: url.absoluteString), for: action, isAppleMaps: mapsApp == .apple)
        case .call(let number, let url):
            Task {
                if await !UIApplication.shared.open(url) {
                    problem = Problem(title: "This Device Can't Make Calls", message: "\(action.name): \(number)")
                }
            }
        case .page(let page):
            open(page, for: action)
        }
    }

    /// The app first, if it's installed. iOS has no reliable way to ask beforehand, so Atlas tries
    /// and falls back to the web page. Without a connection a web page is a dead end, so Atlas says
    /// what still works.
    private func open(_ page: TravelService.Page, for action: ItemAction, isAppleMaps: Bool = false) {
        Task {
            if let app = page.app, await UIApplication.shared.open(app, options: [.universalLinksOnly: true]) { return }
            if !isAppleMaps && !Connection.shared.isOnline {
                problem = Problem(title: "You're Offline", message: offlineMessage(for: action))
            } else if await !UIApplication.shared.open(page.web) {
                problem = Problem(title: "Couldn't Open", message: offlineMessage(for: action))
            }
        }
    }

    private func offlineMessage(for action: ItemAction) -> String {
        switch action.target {
        case .directions(let place), .search(let place): "Ask for this place:\n\(place)"
        default:
            if let copy = action.copies { "\(action.name) needs the internet. Your \(copy.what.lowercased()): \(copy.text)" }
            else { "\(action.name) needs the internet. Try again when you're connected." }
        }
    }
}

/// Codes stay on this device and leave the clipboard after ten minutes.
private enum Clipboard {
    static func copy(_ text: String) {
        UIPasteboard.general.setItems([["public.utf8-plain-text": text]], options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(600)])
    }
}

/// Whether the device has a connection. It only watches the network; Atlas never sends anything.
@MainActor
private final class Connection {
    static let shared = Connection()
    private(set) var isOnline = true
    private let monitor = NWPathMonitor()

    private init() {
        // For trying the offline messages without turning Wi-Fi off.
        if ProcessInfo.processInfo.arguments.contains("-AtlasOffline") {
            isOnline = false
            return
        }
        monitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            Task { @MainActor in Connection.shared.isOnline = online }
        }
        monitor.start(queue: .main)
    }
}

/// Phone and website of a hotel, place or restaurant, in its form.
struct ContactSection: View {
    @Binding var phone: String
    @Binding var website: String

    var body: some View {
        Section {
            TextField("Phone", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber)
            TextField("Website", text: $website).keyboardType(.URL).textContentType(.URL)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        } header: {
            Text("Contact (optional)")
        } footer: {
            if !website.isEmpty && Contact.websiteURL(website) == nil {
                Text("That doesn't look like a web address.").foregroundStyle(Palette.warning)
            } else if !phone.isEmpty && Contact.callURL(phone) == nil {
                Text("That doesn't look like a phone number.").foregroundStyle(Palette.warning)
            } else {
                Text("Adds buttons to call or open the website.")
            }
        }
    }
}

extension Place {
    /// Keeps what is saved when a form was left empty for a place it didn't show.
    func setContact(phone newPhone: String, website newWebsite: String, wasShown: Bool) {
        let newPhone = newPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let newWebsite = newWebsite.trimmingCharacters(in: .whitespacesAndNewlines)
        if wasShown || !newPhone.isEmpty { phone = newPhone.isEmpty ? nil : newPhone }
        if wasShown || !newWebsite.isEmpty { website = newWebsite.isEmpty ? nil : newWebsite }
    }
}
