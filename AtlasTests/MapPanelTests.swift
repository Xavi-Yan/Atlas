import SwiftData
import SwiftUI
import Testing
@testable import Atlas

@MainActor
@Suite("Map panel")
struct MapPanelTests {
    private func configuredSheet() -> SheetState {
        let sheet = SheetState()
        sheet.reduceMotion = true
        sheet.configure(fullHeight: 874, safeTop: 62, safeBottom: 83)
        return sheet
    }

    @Test("The three heights are ordered and the tallest fits on screen")
    func heights() {
        let sheet = configuredSheet()
        #expect(sheet.height(.compact) < sheet.height(.medium))
        #expect(sheet.height(.medium) < sheet.height(.large))
        #expect(sheet.height(.large) <= 874 - 62)
    }

    @Test("Laying out another page with the same frame keeps the panel where it was")
    func keepsPositionAcrossPages() {
        let sheet = configuredSheet()
        sheet.set(.large)
        let before = sheet.currentHeight
        sheet.configure(fullHeight: 874, safeTop: 62, safeBottom: 83)
        #expect(sheet.detent == .large)
        #expect(sheet.currentHeight == before)
    }

    @Test("Releasing a drag snaps to the nearest height")
    func dragSnaps() {
        let sheet = configuredSheet()
        sheet.endDrag(translation: 230, predicted: 230)
        #expect(sheet.detent == .compact)
        sheet.endDrag(translation: -480, predicted: -480)
        #expect(sheet.detent == .large)
        #expect(sheet.dragOffset == 0)
    }

    @Test("An interrupted drag still snaps to a height")
    func interruptedDragSettles() {
        let sheet = configuredSheet()
        sheet.dragOffset = -49
        sheet.settle()
        #expect(sheet.dragOffset == 0)
        #expect(sheet.currentHeight == sheet.height(.medium))
    }

    @Test("Dragging content up raises the panel first, then scrolls the content")
    func contentDragUp() {
        let sheet = configuredSheet()
        let distance = sheet.height(.large) - sheet.height(.medium)
        #expect(sheet.contentDragged(by: -distance / 2, contentIsAtTop: true))
        #expect(sheet.currentHeight == sheet.height(.medium) + distance / 2)
        #expect(sheet.contentDragged(by: -distance, contentIsAtTop: true))
        #expect(sheet.detent == .large && sheet.dragOffset == 0)
        #expect(!sheet.contentDragged(by: -10, contentIsAtTop: true))
    }

    @Test("Dragging content down scrolls to its top first, then lowers the panel")
    func contentDragDown() {
        let sheet = configuredSheet()
        sheet.set(.large)
        #expect(!sheet.contentDragged(by: 40, contentIsAtTop: false))
        #expect(sheet.currentHeight == sheet.height(.large))
        #expect(sheet.contentDragged(by: 40, contentIsAtTop: true))
        #expect(sheet.currentHeight == sheet.height(.large) - 40)
    }

    @Test("A flick on the content moves to the next height; a slow release snaps back")
    func contentFlick() {
        let sheet = configuredSheet()
        _ = sheet.contentDragged(by: -30, contentIsAtTop: true)
        sheet.endContentDrag(velocity: -900)
        #expect(sheet.detent == .large)
        _ = sheet.contentDragged(by: 30, contentIsAtTop: true)
        sheet.endContentDrag(velocity: 900)
        #expect(sheet.detent == .medium)
        _ = sheet.contentDragged(by: 30, contentIsAtTop: true)
        sheet.endContentDrag(velocity: 20)
        #expect(sheet.detent == .medium && sheet.dragOffset == 0)
    }

    @Test("Opened pages go back one at a time, or straight to the first page")
    func pageStack() {
        let id = UUID()
        var path: [FriendsRoute] = []
        path.open(.friend(id))
        path.open(.friend(id))
        #expect(path.count == 1)
        path.open(.trip(id))
        path.goBack()
        #expect(path == [.friend(id)])
        path.open(.trip(id))
        path.goToRoot()
        path.goBack()
        #expect(path.isEmpty)
    }

    @Test("Worldwide travel is centered in the part of the map above the panel")
    func fitsWorldAbovePanel() {
        let map = MapController()
        map.viewSize = CGSize(width: 402, height: 874)
        map.insets = EdgeInsets(top: 86, leading: 36, bottom: 461, trailing: 66)
        map.fit([CGPoint(x: 0.1, y: 0.3), CGPoint(x: 0.55, y: 0.5)], animated: false)
        let screenY = (0.4 - map.camera.center.y) * map.camera.scale + 437
        #expect(abs(screenY - (86 + (874 - 86 - 461) / 2)) < 1)
        #expect(map.camera.zoom >= map.minZoom)
    }

    @Test("A trip opens on its places, not on the flight from home")
    func opensOnPlaces() throws {
        let container = try Fixture.container()
        let context = container.mainContext
        let home = Fixture.place("IAH", kind: .airport, city: "Houston", cc: "US", tz: "America/Chicago", lat: 29.98, lon: -95.34, in: context)
        let narita = Fixture.place("NRT", kind: .airport, city: "Narita", cc: "JP", tz: "Asia/Tokyo", lat: 35.77, lon: 140.39, in: context)
        let tokyo = Fixture.place("Tokyo", city: "Tokyo", cc: "JP", tz: "Asia/Tokyo", lat: 35.68, lon: 139.77, in: context)
        let kyoto = Fixture.place("Kyoto", city: "Kyoto", cc: "JP", tz: "Asia/Tokyo", lat: 34.99, lon: 135.76, in: context)
        let suburb = Fixture.place("Katy", city: "Katy", cc: "US", tz: "America/Chicago", lat: 29.79, lon: -95.82, in: context)
        let trip = Fixture.trip("Japan", "2027-05-19", "2027-05-28", in: context)

        // Nothing but flights and no destination: there is no area, so the flights are shown.
        Fixture.journey(trip, .flight, from: home, to: narita, depart: ("2027-05-19", 10, 0), arrive: ("2027-05-20", 14, 0), in: context)
        #expect(MapContentBuilder.tripArea(for: trip).isEmpty)

        // The drive to the airport leaves from home; the train is part of the trip.
        Fixture.journey(trip, .drive, from: suburb, to: home, depart: ("2027-05-19", 6, 0), arrive: ("2027-05-19", 7, 0), in: context)
        Fixture.journey(trip, .train, from: tokyo, to: kyoto, depart: ("2027-05-22", 9, 0), arrive: ("2027-05-22", 11, 15), in: context)
        let area = MapContentBuilder.tripArea(for: trip)
        let japan = CGRect(x: 0.85, y: 0.35, width: 0.06, height: 0.08)
        #expect(!area.isEmpty && area.allSatisfy(japan.contains))
        // A friend who doesn't share journeys doesn't give them away through the map.
        #expect(MapContentBuilder.tripArea(for: trip, permissions: SharingPermissions(itinerary: false, stays: true, places: true, dining: true, memories: true)).isEmpty)

        let map = MapController()
        map.viewSize = CGSize(width: 402, height: 874)
        map.fit(area, maxZoom: 12, animated: false)
        #expect(map.isFitted(to: area, maxZoom: 12))
        #expect(map.camera.zoom > 5)
        map.fit(MapContentBuilder.content(for: trip).allPoints, maxZoom: 12, animated: false)
        #expect(!map.isFitted(to: area, maxZoom: 12))
        #expect(map.camera.zoom < 3)
    }

    @Test("Sample friends can be brought back once, without the sample trips")
    func sampleFriendsReturn() throws {
        let container = try Fixture.container()
        let context = container.mainContext
        let today = Fixture.day("2027-02-01")
        SampleDataSeeder.addSampleFriends(context: context, today: today)
        SampleDataSeeder.addSampleFriends(context: context, today: today)
        let friends = try context.fetch(FetchDescriptor<FriendProfile>())
        let trips = try context.fetch(FetchDescriptor<Trip>())
        #expect(friends.count == 3)
        #expect(!trips.isEmpty && trips.allSatisfy { !$0.isMine })
        // Their travel is not yours, so Footprints stays empty until you mark something done.
        #expect(FootprintsCalculator.compute(trips: trips.filter(\.isMine), today: today).isEmpty)
        let mine = Fixture.trip("Kyoto", "2027-01-02", "2027-01-05", in: context)
        let a = Fixture.place("A", city: "A", cc: "JP", tz: "Asia/Tokyo", lat: 35, lon: 135, in: context)
        let b = Fixture.place("B", city: "B", cc: "JP", tz: "Asia/Tokyo", lat: 34, lon: 136, in: context)
        Fixture.journey(mine, .train, from: a, to: b, depart: ("2027-01-02", 9, 0), arrive: ("2027-01-02", 10, 0), in: context)
        #expect(!FootprintsCalculator.compute(trips: [mine], today: today).isEmpty)
    }
}
