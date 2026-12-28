import Foundation
import SwiftData

enum AtlasSchema {
    static let models: [any PersistentModel.Type] = [
        Trip.self, Place.self, Journey.self, Stay.self, Visit.self, DiningVisit.self,
        Memory.self, MediaAsset.self, FriendProfile.self, TripParticipant.self,
        WalletDocument.self, ListItem.self,
    ]

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(models)
        // This is the name of the file holding saved trips, never shown. Renaming it, even to change
        // its capitals, would make an iPhone start again with an empty file.
        let configuration = ModelConfiguration("ATLAS", schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: configuration)
    }

    /// Earlier versions came with fictional friends and their trips. Deletes them, so those trips
    /// never pass for the traveler's own.
    static func removeFriends(from context: ModelContext) {
        guard let friends = try? context.fetch(FetchDescriptor<FriendProfile>()), !friends.isEmpty else { return }
        for friend in friends {
            friend.trips.forEach(context.delete)
            context.delete(friend)
        }
        try? context.save()
    }
}

/// From earlier versions; only `AtlasSchema.removeFriends` uses it. It stays in the saved file's format
/// because it is what tells a friend's trip from the traveler's own.
@Model
final class FriendProfile {
    @Attribute(.unique) var id: UUID = UUID()
    var name: String = ""
    var handle: String = ""
    var homeCity: String = ""
    var colorIndex: Int = 0
    var isSample: Bool = false
    var sampleKey: String?
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \Trip.owner) var trips: [Trip] = []
    @Relationship(deleteRule: .cascade, inverse: \TripParticipant.friend) var participations: [TripParticipant] = []

    init(name: String) {
        self.name = name
    }
}

/// From earlier versions: what the traveler shared with a friend. Deleted along with the friend.
@Model
final class TripParticipant {
    @Attribute(.unique) var id: UUID = UUID()
    var trip: Trip?
    var friend: FriendProfile?
    var permissionsData: Data = Data()
    var addedAt: Date = Date()

    init(trip: Trip, friend: FriendProfile) {
        self.trip = trip
        self.friend = friend
    }
}
