import SwiftData
import SwiftUI

/// "Before You Go" and "Pack" for one trip.
struct TripListsView: View {
    @Bindable var trip: Trip
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var newTitles: [TripList: String] = [:]
    @FocusState private var focused: TripList?

    var body: some View {
        AtlasNavigationStack {
            AtlasList {
                if trip.listItems.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Start from your trip").font(.atlas(.headline))
                            Text("Atlas looks at where you're going, how long you stay and how you get there. Change anything afterwards.")
                                .font(.subheadline).foregroundStyle(Palette.textSecondary)
                            Button("Suggest Lists", systemImage: "wand.and.stars") { suggest() }.buttonStyle(.atlasProminent)
                        }
                        .padding(.vertical, 4)
                    }
                }
                ForEach(TripList.allCases) { list in section(list) }
                if !trip.listItems.isEmpty {
                    Section {
                        Button("Add Missing Suggestions", systemImage: "wand.and.stars") { suggest() }
                    }
                }
            }
            .navigationTitle("Lists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .onDisappear { try? context.save() }
    }

    private func section(_ list: TripList) -> some View {
        let items = trip.items(in: list)
        return Section {
            ForEach(items) { item in
                Button { withAnimation(.snappy) { item.isDone.toggle() } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(item.isDone ? Palette.success : Palette.textTertiary)
                        Text(item.title).foregroundStyle(item.isDone ? Palette.textSecondary : Palette.text).strikethrough(item.isDone)
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.isDone ? .isSelected : [])
                .sensoryFeedback(.selection, trigger: item.isDone)
            }
            .onDelete { offsets in for i in offsets { context.delete(items[i]) } }
            TextField("Add an item", text: Binding(get: { newTitles[list] ?? "" }, set: { newTitles[list] = $0 }))
                .focused($focused, equals: list)
                .submitLabel(.next)
                .onSubmit { add(to: list) }
        } header: {
            HStack {
                Text(list.title)
                Spacer()
                if !items.isEmpty { Text("\(items.filter(\.isDone).count) of \(items.count)").monospacedDigit() }
            }
        }
    }

    private func add(to list: TripList) {
        let title = (newTitles[list] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let item = ListItem(title: title, list: list, order: (trip.listItems.map(\.order).max() ?? -1) + 1)
        context.insert(item)
        item.trip = trip
        newTitles[list] = ""
        focused = list
    }

    private func suggest() {
        withAnimation { ListSuggestions.add(to: trip, in: context) }
    }
}

/// Which reminders a trip gives, and exactly when the next ones come.
struct RemindersView: View {
    @Bindable var trip: Trip
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var settings: ReminderSettings
    @State private var isBlocked = false

    init(trip: Trip) {
        self.trip = trip
        _settings = State(initialValue: trip.reminders)
    }

    var body: some View {
        AtlasNavigationStack {
            AtlasForm {
                Section {
                    Toggle("Remind Me on This Trip", isOn: $settings.isOn.animation())
                } footer: {
                    if isBlocked {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Notifications are off for Atlas, so nothing will appear.").foregroundStyle(Palette.warning)
                            if let url = URL(string: UIApplication.openSettingsURLString) { Link("Open Settings", destination: url).tint(Palette.accent) }
                        }
                    } else {
                        Text("Reminders work offline. They never show booking codes, seats or addresses.")
                    }
                }
                if settings.isOn {
                    Section {
                        Toggle("Check-in", isOn: $settings.checkIn)
                        Toggle("Time to Leave", isOn: $settings.leave.animation())
                        if settings.leave {
                            Picker("Before a Flight", selection: $settings.flightLead) { ForEach([120, 150, 180, 210, 240, 300, 360], id: \.self) { Text(Self.text($0)).tag($0) } }
                            Picker("Before Other Journeys", selection: $settings.otherLead) { ForEach([20, 30, 45, 60, 90, 120], id: \.self) { Text(Self.text($0)).tag($0) } }
                        }
                        Toggle("Plans with a Time", isOn: $settings.plans.animation())
                        if settings.plans {
                            Picker("How Early", selection: $settings.planLead) { ForEach([15, 30, 45, 60, 90], id: \.self) { Text(Self.text($0)).tag($0) } }
                        }
                        Toggle("Unfinished Lists", isOn: $settings.lists)
                    } footer: {
                        Text("Atlas can't see traffic. Choose how long before departure you want to leave, and it tells you \(ReminderSettings.notice) minutes ahead.")
                    }
                    preview
                }
            }
            .navigationTitle("Reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: settings) { old, new in
            trip.reminders = new
            try? context.save()
            Task {
                if new.isOn && !old.isOn { _ = await ReminderCenter.shared.requestPermission() }
                await check()
                ReminderCenter.shared.sync(context)
            }
        }
        .task { await check() }
    }

    private func check() async {
        let isAllowed = await ReminderCenter.shared.isAllowed()
        withAnimation { isBlocked = settings.isOn && !isAllowed }
    }

    @ViewBuilder private var preview: some View {
        let reminders = ReminderPlanner.reminders(for: trip)
        Section(reminders.isEmpty ? "Coming Up" : "Coming Up · \(reminders.count)") {
            if reminders.isEmpty { Text("Nothing ahead with a time.").foregroundStyle(Palette.textSecondary) }
            ForEach(reminders) { reminder in
                let zone = TimeZone(identifier: reminder.timeZoneID) ?? .current
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Format.day(reminder.date, in: zone)), \(Format.time(reminder.date, in: zone)) \(Format.zoneAbbreviation(zone, at: reminder.date))")
                        .font(.caption.weight(.semibold)).foregroundStyle(Palette.accent)
                    Text(reminder.title).font(.subheadline.weight(.semibold))
                    Text(reminder.body).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private static func text(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}

/// Wallet, guide, lists and reminders behind the suitcase button in the trip's header.
struct TripKitMenu: View {
    let trip: Trip
    let onOpen: (TripKitPage) -> Void

    var body: some View {
        ForEach(TripKitPage.allCases) { page in
            Button { onOpen(page) } label: {
                Text(page.title)
                Text(page.status(for: trip))
                Image(systemName: page == .reminders && trip.reminders.isOn ? "bell.fill" : page.symbol)
            }
        }
    }
}

enum TripKitPage: String, CaseIterable, Identifiable {
    case wallet, guide, lists, reminders
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wallet: "Wallet"
        case .guide: "Guide"
        case .lists: "Lists"
        case .reminders: "Reminders"
        }
    }

    var symbol: String {
        switch self {
        case .wallet: "wallet.bifold"
        case .guide: "book"
        case .lists: "checklist"
        case .reminders: "bell"
        }
    }

    /// What the trip has so far, or what the page is for while it has nothing.
    func status(for trip: Trip) -> String {
        switch self {
        case .wallet: trip.documents.isEmpty ? "Passes and tickets" : Format.count(trip.documents.count, "item")
        case .guide: "Phrases and local tips"
        case .lists: trip.listItems.isEmpty ? "Packing and to-dos" : "\(trip.listItems.filter(\.isDone).count) of \(trip.listItems.count) done"
        case .reminders: trip.reminders.isOn ? "On" : "Off"
        }
    }
}

struct TripKitSheet: View {
    let page: TripKitPage
    let trip: Trip

    var body: some View {
        switch page {
        case .wallet: TripWalletView(trip: trip)
        case .guide: CountryGuideView(trip: trip)
        case .lists: TripListsView(trip: trip)
        case .reminders: RemindersView(trip: trip)
        }
    }
}
