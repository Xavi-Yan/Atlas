import SwiftUI
import SwiftData
import UserNotifications

@main
struct AtlasApp: App {
    private let container: ModelContainer
    @State private var appState: AppState

    init() {
        Self.useSerifTitles()
        let arguments = ProcessInfo.processInfo.arguments
        let inMemory = arguments.contains("-AtlasInMemory")
        var storeError: String?
        let container: ModelContainer
        do {
            container = try AtlasSchema.makeContainer(inMemory: inMemory)
        } catch {
            // Never crash on a damaged store; run in memory and tell the user.
            storeError = "Your saved trips couldn't be opened, so Atlas is running with temporary storage. (\(error.localizedDescription))"
            container = try! AtlasSchema.makeContainer(inMemory: true)
        }
        if inMemory || storeError != nil { WalletStore.shared = WalletStore(folder: .temporaryDirectory.appending(path: "Wallet")) }
        let defaults = (inMemory || storeError != nil) ? (UserDefaults(suiteName: "atlas.ephemeral") ?? .standard) : .standard
        if inMemory || storeError != nil { defaults.removeObject(forKey: SampleDataSeeder.defaultsKey) }
        if !arguments.contains("-AtlasNoSampleData") {
            SampleDataSeeder.seedIfNeeded(context: container.mainContext, defaults: defaults)
        }
        AtlasSchema.removeFriends(from: container.mainContext)
        WalletStore.shared.removeOrphans(in: container.mainContext)
        UNUserNotificationCenter.current().delegate = ReminderCenter.shared
        self.container = container
        let state = AppState()
        state.storeError = storeError
        ReminderCenter.shared.onOpen = { [context = container.mainContext] id in
            if let trip = try? context.fetch(FetchDescriptor<Trip>(predicate: #Predicate { $0.id == id })).first { state.show(trip: trip) }
        }
        _appState = State(initialValue: state)
    }

    /// Titles of sheets and forms match the panel titles.
    private static func useSerifTitles() {
        func serif(_ style: UIFont.TextStyle) -> UIFont {
            let base = UIFont.preferredFont(forTextStyle: style).fontDescriptor
            let bold = base.withDesign(.serif)?.withSymbolicTraits(.traitBold) ?? base
            return UIFont(descriptor: bold, size: 0)
        }
        UINavigationBar.appearance().titleTextAttributes = [.font: serif(.headline)]
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: serif(.largeTitle)]
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(appState)
        }
        .modelContainer(container)
    }
}

/// App-wide navigation and selection state.
@Observable
final class AppState {
    enum TabID: Hashable { case trip, memories, add, footprints }

    var selectedTab: TabID = .trip
    var isCreatingTrip = false
    var storeError: String?
    var today = DayKey.today()
    /// Pages opened inside the Memories and Footprints tabs.
    var memoriesPath: [MemoriesRoute] = []
    var footprintsPath: [FootprintsRoute] = [] {
        didSet {
            guard footprintsPath.isEmpty, !oldValue.isEmpty else { return }
            footprintsPage = pageToReopen
            pageToReopen = nil
        }
    }
    /// The sheet open on Footprints.
    var footprintsPage: FootprintsPage?
    /// The sheet that closed to show one of its items. Going back from the item reopens it.
    private var pageToReopen: FootprintsPage?

    /// A trip the user picked manually in the Trip tab; persisted across launches.
    var manualTripID: UUID? {
        didSet { UserDefaults.standard.set(manualTripID?.uuidString, forKey: "atlas.manualTripID") }
    }

    init() {
        manualTripID = UserDefaults.standard.string(forKey: "atlas.manualTripID").flatMap(UUID.init(uuidString:))
    }

    func refreshToday() {
        let now = DayKey.today()
        if now != today { today = now }
    }

    /// Closes the sheet and opens one of its items on the panel, with the big map.
    func openFromFootprintsPage(_ route: FootprintsRoute) {
        pageToReopen = footprintsPage
        footprintsPage = nil
        footprintsPath.open(route)
    }

    /// Back to the first page of Footprints, not to a sheet.
    func showFootprintsHome() {
        pageToReopen = nil
        footprintsPath.goToRoot()
    }

    /// Shows a trip in the Trip tab (after creation, or from Footprints).
    func show(trip: Trip) {
        manualTripID = trip.id
        selectedTab = .trip
    }
}
