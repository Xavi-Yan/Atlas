import SwiftUI

/// The record of one dining experience: information first, not an advert.
struct DiningDetailView: View {
    @Bindable var dining: DiningVisit
    let memories: MemoryContext

    var body: some View {
        let category = dining.place?.diningCategory ?? .restaurant
        VStack(alignment: .leading, spacing: 18) {
            PlaceHeader(symbol: category.symbol, color: Palette.dining, title: dining.name,
                        subtitle: [dining.place?.cuisine ?? category.title, dining.place?.locality].compactMap { $0 }.joined(separator: " · "),
                        badge: StatusBadge(text: dining.status == .planned ? (dining.reservationReference.isEmpty ? "Planned" : "Reserved") : dining.status.title,
                                           color: dining.status == .visited ? Palette.success : (dining.status == .skipped ? Palette.textSecondary : Palette.dining)))

            ItemActionsView(actions: .make(for: dining))

            InfoGrid(items: [
                InfoItem(label: "Date", value: dining.day.weekdayText),
                InfoItem(label: dining.status == .visited ? "Time" : "Reservation", value: dining.time.map { Format.time($0, in: dining.timeZone) } ?? "Any time"),
                InfoItem(label: "Party", value: dining.partySize.map { "\($0)" } ?? ""),
                InfoItem(label: "Price", value: dining.priceText ?? ""),
                InfoItem(label: "Cuisine", value: dining.place?.cuisine ?? ""),
                InfoItem(label: "Reference", value: dining.reservationReference, monospaced: true),
            ])

            if !dining.memories.isEmpty { MemoriesSection(memories: dining.memories, context: memories) }
            if dining.status == .visited || dining.rating != nil {
                DetailSection(title: "Your Rating") {
                    HStack {
                        RatingPicker(rating: $dining.rating)
                        Spacer()
                        Button {
                            dining.isFavorite.toggle()
                        } label: {
                            Label(dining.isFavorite ? "Favorite" : "Mark Favorite", systemImage: dining.isFavorite ? "heart.fill" : "heart")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(dining.isFavorite ? Palette.dining : Palette.textSecondary)
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.impact(weight: .light), trigger: dining.isFavorite)
                    }
                    .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14)
                    .cardBackground()
                }
            }

            if !dining.favoriteDishes.isEmpty {
                DetailSection(title: "Favorite Dishes") {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(dining.favoriteDishes.enumerated()), id: \.offset) { i, dish in
                            HStack(spacing: 10) {
                                Image(systemName: "fork.knife").font(.caption).foregroundStyle(Palette.dining)
                                Text(dish).font(.subheadline)
                                Spacer()
                            }
                            .padding(.horizontal, Metrics.cardPadding).padding(.vertical, 10)
                            if i < dining.favoriteDishes.count - 1 { RuleLine().padding(.leading, 42) }
                        }
                    }
                    .cardBackground()
                }
            }

            if let place = dining.place {
                MiniMapView(content: MapContentBuilder.content(place: place, target: .item(.dining(dining.id)), symbol: category.symbol, color: Palette.dining),
                            selection: .item(.dining(dining.id)), focusPoints: [MapProjection.project(place.coordinate)], maxZoom: 14)
            }

            if let trip = dining.trip {
                DocumentsSection(documents: dining.documents, trip: trip, attachment: .dining(dining.id))
            }
            StatusPickerCard(title: "Status", options: VisitStatus.allCases, label: \.title, selection: $dining.status)
            if !dining.notes.isEmpty {
                DetailSection(title: "Notes") {
                    Text(dining.notes).font(.subheadline).padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).cardBackground()
                }
            }
            if let history = historyText {
                Label(history, systemImage: "clock.arrow.circlepath").font(.footnote).foregroundStyle(Palette.textSecondary).padding(.horizontal, Metrics.cardPadding)
            }
            if let trip = dining.trip { LinkedTripRow(trip: trip) }
            if dining.memories.isEmpty { MemoriesSection(memories: [], context: memories) }
        }
    }

    private var historyText: String? {
        guard let place = dining.place else { return nil }
        let visited = place.diningVisits.filter { $0.status == .visited }.count
        guard visited > (dining.status == .visited ? 1 : 0) else { return nil }
        return "You've eaten here \(Format.count(visited, "time")) across your trips."
    }
}
