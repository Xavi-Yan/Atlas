import SwiftData
import SwiftUI

/// Four destinations (Trip, Friends, Memories, Footprints) share the tab bar. "Add Trip" sits apart in its
/// own circle and behaves as a button that presents the Create Trip sheet.
///
/// All of them use `MapPanelScreen` and share one `SheetState`, so the panel stays the same
/// size and in the same place when switching tabs.
struct RootTabView: View {
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context

    @State private var sheet = SheetState()
    @State private var walletLock = WalletLock()

    var body: some View {
        @Bindable var app = app
        TabView(selection: tabSelection) {
            Tab("Trip", systemImage: "airplane.departure", value: AppState.TabID.trip) {
                TripHomeView()
            }
            Tab("Friends", systemImage: "person.2.fill", value: AppState.TabID.friends) {
                FriendsView()
            }
            Tab("Memories", systemImage: "photo.stack.fill", value: AppState.TabID.memories) {
                MemoriesView()
            }
            Tab("Footprints", systemImage: "globe.americas.fill", value: AppState.TabID.footprints) {
                FootprintsView()
            }
            Tab("Add Trip", systemImage: "plus", value: AppState.TabID.add, role: Self.separatedRole) {
                Color.clear
            }
        }
        .tint(Palette.accent)
        .environment(sheet)
        .environment(walletLock)
        .toggleStyle(SwitchToggleStyle(tint: Palette.success))
        .sheet(isPresented: $app.isCreatingTrip) {
            CreateTripView()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { app.refreshToday() }
            // Face ID itself makes the app inactive for a moment, so only leaving it locks the wallet.
            if phase == .background { walletLock.lock() }
            // Plans may have changed since the reminders were scheduled.
            if phase != .inactive { ReminderCenter.shared.sync(context) }
        }
        .alert("Storage Unavailable", isPresented: Binding(get: { app.storeError != nil }, set: { if !$0 { app.storeError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(app.storeError ?? "")
        }
    }

    /// The role that makes the system draw a tab detached from the others. iOS 27 has a dedicated
    /// one; on iOS 26 only the search role gets that placement.
    private static var separatedRole: TabRole {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return .prominent }
        #endif
        return .search
    }

    private var tabSelection: Binding<AppState.TabID> {
        Binding(
            get: { app.selectedTab },
            set: { newValue in
                if newValue == .add {
                    app.isCreatingTrip = true
                } else if newValue == app.selectedTab {
                    // Tapping the current tab returns to its first page.
                    if newValue == .friends { app.friendsPath.goToRoot() }
                    if newValue == .memories { app.memoriesPath.goToRoot() }
                    if newValue == .footprints { app.footprintsPath.goToRoot() }
                } else {
                    app.selectedTab = newValue
                }
            })
    }
}


#Preview {
    RootTabView()
        .environment(AppState())
}
