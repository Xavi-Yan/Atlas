import SwiftUI

// What the tabs show before there is anything to show. Old atlases filled their empty seas
// with monsters, so each tab has something odd at sea. The panel always has the same shape: a
// drawing, a headline, a line of text, and one hint about what to do next.

enum EmptyTab: CaseIterable {
    case trip, memories, footprints

    var headline: String {
        switch self {
        case .trip: "Your suitcase left without you"
        case .memories: "Pics or it didn't happen"
        case .footprints: "Couch to fridge doesn't count"
        }
    }

    var message: String {
        switch self {
        case .trip: "It's halfway across the Atlantic by now. Plan a trip and you might still catch it."
        case .memories: "Add photos from a trip and they'll wash up here, already sorted by day and place."
        case .footprints: "Mark a real trip as done, and the countries and cities you saw get inked onto this map."
        }
    }

    /// What VoiceOver says for the drawing.
    var drawing: String {
        switch self {
        case .trip: "Drawing: a suitcase sailing away with a question mark on its sail"
        case .memories: "Drawing: a photo drifting at sea in a bottle"
        case .footprints: "Drawing: a tiny island with a palm tree, and footprints from a couch to a fridge"
        }
    }
}

/// Everything below the header on an empty tab. `footer` is what to do next: just above the tab bar
/// on iPhone, and under the text in a wide window, where the tab bar is at the top.
struct EmptyPage<Footer: View>: View {
    let tab: EmptyTab
    let bottomInset: CGFloat
    @ViewBuilder var footer: Footer
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isWide: Bool { sizeClass == .regular }

    var body: some View {
        PanelScroll(bottomInset: isWide ? bottomInset : bottomInset + 48) {
            VStack(alignment: .leading, spacing: 4) {
                EmptyDrawing(tab: tab)
                    .frame(height: 104)
                    .padding(.horizontal, -Metrics.hPadding)  // The sea runs from edge to edge.
                    .padding(.top, -8)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tab.headline)
                        .font(.atlas(.title3, .bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(tab.message)
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                if isWide { footer.padding(.top, 12) }
            }
        }
        .overlay(alignment: .bottom) {
            if !isWide {
                footer
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, Metrics.hPadding)
                    .padding(.bottom, bottomInset - 10)
                    // Large text scrolls behind the hint, not through it.
                    .background(Palette.paper)
            }
        }
        // With the panel at its lowest there is only room for the header.
        .clipped()
    }
}

/// Points at the round Add Trip button in the corner of the tab bar. In a wide window the tab bar
/// is at the top, so there it is a button instead.
struct AddTripHint: View {
    let text: String
    @Environment(AppState.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// From the panel's trailing edge to the middle of the Add Trip button.
    private static let buttonCenter: CGFloat = 52

    var body: some View {
        if sizeClass == .regular {
            Button { app.isCreatingTrip = true } label: { Label("Add Trip", systemImage: "plus").fontWeight(.semibold) }
                .buttonStyle(.atlas)
        } else {
            HStack(alignment: .top, spacing: 8) {
                Spacer(minLength: 0)
                Text(text)
                    .font(.atlas(.subheadline).italic())
                    .lineLimit(1)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                    let nudge = reduceMotion ? 0 : 1.5 + 1.5 * sin(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) * 3)
                    arrow.offset(y: -nudge)
                }
                .frame(width: 44, height: 36)
                .padding(.top, 9)
            }
            .foregroundStyle(Palette.accent)
            // The arrowhead is 6 points from the drawing's trailing edge.
            .padding(.trailing, Self.buttonCenter - Metrics.hPadding - 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("To add a trip, use the Add Trip button at the end of the tab bar")
        }
    }

    /// Dashed, like a route on the map.
    private var arrow: some View {
        Canvas { context, size in
            let tip = CGPoint(x: size.width - 6, y: size.height - 2)
            let line = Path {
                $0.move(to: CGPoint(x: 1, y: 2))
                $0.addCurve(to: tip, control1: CGPoint(x: 26, y: -1), control2: CGPoint(x: tip.x + 1, y: 14))
            }
            let head = Path {
                $0.move(to: CGPoint(x: tip.x - 6, y: tip.y - 8))
                $0.addLine(to: tip)
                $0.addLine(to: CGPoint(x: tip.x + 5, y: tip.y - 9))
            }
            context.stroke(line, with: .foreground, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [6, 5]))
            context.stroke(head, with: .foreground, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
    }
}

/// One small scene at sea, drawn in ink and gently moving.
private struct EmptyDrawing: View {
    let tab: EmptyTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The space each scene is drawn in, before it is scaled to the height it gets.
    private static let size = CGSize(width: 190, height: 124)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 1.2 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { context, size in
                let scale = size.height / Self.size.height
                let margin = max(0, (size.width / scale - Self.size.width) / 2)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: margin, y: 0)
                let sea = waves(from: -margin, to: Self.size.width + margin, y: 105, time)
                switch tab {
                case .trip: drawSuitcase(aboveWater(context, sea), time)
                case .memories: drawBottle(aboveWater(context, sea), time)
                case .footprints: break
                }
                context.stroke(sea, with: .color(Palette.place), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                if tab == .footprints { drawIsland(context, time) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.drawing)
        .accessibilityAddTraits(.isImage)
    }

    private var ink: GraphicsContext.Shading { .color(Palette.text) }

    private func outlined(_ context: GraphicsContext, _ path: Path, fill: Color, line: CGFloat = 1.6) {
        context.fill(path, with: .color(fill))
        context.stroke(path, with: ink, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
    }

    private func waves(from x0: CGFloat, to x1: CGFloat, y: CGFloat, _ time: Double) -> Path {
        var line = Path()
        for (i, x) in stride(from: x0, through: x1, by: 2).enumerated() {
            let p = CGPoint(x: x, y: y + 2.2 * sin(x / 5.5 + time * 1.6))
            if i == 0 { line.move(to: p) } else { line.addLine(to: p) }
        }
        return line
    }

    /// Cuts off whatever is below the waves.
    private func aboveWater(_ context: GraphicsContext, _ line: Path) -> GraphicsContext {
        let bounds = line.boundingRect
        var air = line
        air.addLine(to: CGPoint(x: bounds.maxX, y: -20))
        air.addLine(to: CGPoint(x: bounds.minX, y: -20))
        air.closeSubpath()
        var clipped = context
        clipped.clip(to: air)
        return clipped
    }

    // MARK: Trip

    private func drawSuitcase(_ context: GraphicsContext, _ time: Double) {
        // The way it came, drawn like a route on the map.
        var wake = Path()
        wake.move(to: CGPoint(x: 2, y: 82))
        wake.addCurve(to: CGPoint(x: 72, y: 96), control1: CGPoint(x: 26, y: 52), control2: CGPoint(x: 40, y: 112))
        context.stroke(wake, with: .color(Palette.accent), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [6, 5]))

        var boat = context
        boat.translateBy(x: 112, y: 92 + 2.5 * sin(time * 1.6))
        boat.rotate(by: .degrees(5 * sin(time * 1.1) - 3))

        var mast = Path()
        mast.move(to: CGPoint(x: 0, y: -26)); mast.addLine(to: CGPoint(x: 0, y: -84))
        boat.stroke(mast, with: ink, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        let puff = 4 * sin(time * 1.3)
        var sail = Path()
        sail.move(to: CGPoint(x: 2, y: -82))
        sail.addQuadCurve(to: CGPoint(x: 42, y: -40), control: CGPoint(x: 38 + puff, y: -72))
        sail.addQuadCurve(to: CGPoint(x: 2, y: -38), control: CGPoint(x: 22, y: -34))
        sail.closeSubpath()
        outlined(boat, sail, fill: Palette.card)
        boat.draw(Text("?").font(.system(size: 23, weight: .bold, design: .serif)).foregroundStyle(Palette.accent), at: CGPoint(x: 17, y: -52))

        let handle = Path(roundedRect: CGRect(x: -21, y: -34, width: 15, height: 12), cornerRadius: 4)
        boat.stroke(handle, with: ink, lineWidth: 2.6)
        outlined(boat, Path(roundedRect: CGRect(x: -36, y: -27, width: 72, height: 46), cornerRadius: 7), fill: Palette.accent)
        for x: CGFloat in [-24, 17] {
            outlined(boat, Path(CGRect(x: x, y: -27, width: 7, height: 46)), fill: Palette.stay, line: 1)
        }
        // A luggage tag, because it belongs to somebody.
        outlined(boat, Path(roundedRect: CGRect(x: -9, y: -17, width: 18, height: 11), cornerRadius: 2), fill: Palette.card, line: 1)
    }

    // MARK: Memories

    private func drawBottle(_ context: GraphicsContext, _ time: Double) {
        var bottle = context
        bottle.translateBy(x: 96, y: 92 + 2.5 * sin(time * 1.5))
        bottle.rotate(by: .degrees(-14 + 4 * sin(time * 1.1)))

        var glass = Path()
        glass.move(to: CGPoint(x: -50, y: -22))
        glass.addLine(to: CGPoint(x: 22, y: -22))
        glass.addCurve(to: CGPoint(x: 48, y: -8), control1: CGPoint(x: 36, y: -22), control2: CGPoint(x: 38, y: -8))
        glass.addLine(to: CGPoint(x: 64, y: -8)); glass.addLine(to: CGPoint(x: 64, y: 8)); glass.addLine(to: CGPoint(x: 48, y: 8))
        glass.addCurve(to: CGPoint(x: 22, y: 22), control1: CGPoint(x: 38, y: 8), control2: CGPoint(x: 36, y: 22))
        glass.addLine(to: CGPoint(x: -50, y: 22))
        glass.addQuadCurve(to: CGPoint(x: -50, y: -22), control: CGPoint(x: -62, y: 0))
        outlined(bottle, glass, fill: Palette.ferry.opacity(0.22), line: 2)
        outlined(bottle, Path(roundedRect: CGRect(x: 60, y: -6, width: 14, height: 12), cornerRadius: 2.5), fill: Palette.stay)

        // An instant photo of somebody's holiday.
        var photo = bottle
        photo.rotate(by: .degrees(7))
        outlined(photo, Path(CGRect(x: -32, y: -18, width: 32, height: 37)), fill: Palette.card, line: 1.3)
        let picture = CGRect(x: -28.5, y: -14.5, width: 25, height: 23)
        photo.fill(Path(picture), with: .color(Palette.place.opacity(0.45)))
        photo.fill(Path(ellipseIn: CGRect(x: -13, y: -12, width: 7, height: 7)), with: .color(Palette.stay))
        var hills = Path()
        hills.move(to: CGPoint(x: -28.5, y: 8.5)); hills.addLine(to: CGPoint(x: -21, y: -3)); hills.addLine(to: CGPoint(x: -15.5, y: 3))
        hills.addLine(to: CGPoint(x: -10.5, y: -2)); hills.addLine(to: CGPoint(x: -3.5, y: 8.5)); hills.closeSubpath()
        photo.fill(hills, with: .color(Palette.footprints))
        photo.stroke(Path(picture), with: ink, lineWidth: 0.8)
        // A glint on the glass.
        bottle.stroke(Path { $0.move(to: CGPoint(x: 8, y: -15)); $0.addLine(to: CGPoint(x: 24, y: -14)) }, with: .color(Palette.card), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    // MARK: Footprints

    private func drawIsland(_ context: GraphicsContext, _ time: Double) {
        var sand = Path()
        sand.move(to: CGPoint(x: 18, y: 104))
        sand.addCurve(to: CGPoint(x: 174, y: 104), control1: CGPoint(x: 36, y: 74), control2: CGPoint(x: 156, y: 74))
        sand.addCurve(to: CGPoint(x: 18, y: 104), control1: CGPoint(x: 156, y: 128), control2: CGPoint(x: 36, y: 128))
        outlined(context, sand, fill: Palette.fill)

        // A palm tree leaning over the couch.
        let sway = 2 * sin(time * 0.9)
        let crown = CGPoint(x: 38 + sway, y: 34)
        var trunk = Path()
        trunk.move(to: CGPoint(x: 28, y: 94)); trunk.addQuadCurve(to: crown, control: CGPoint(x: 22, y: 60))
        context.stroke(trunk, with: ink, style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
        context.stroke(trunk, with: .color(Palette.stay), style: StrokeStyle(lineWidth: 3.8, lineCap: .round))
        for (dx, dy) in [(-28.0, 10.0), (-20, -10), (14, -17), (28, -5), (29, 14)] {
            let end = CGPoint(x: crown.x + dx + sway * 0.6, y: crown.y + dy)
            let mid = CGPoint(x: crown.x + dx * 0.5, y: crown.y + dy * 0.5)
            var leaf = Path()
            leaf.move(to: crown)
            leaf.addQuadCurve(to: end, control: CGPoint(x: mid.x, y: mid.y - 11))
            leaf.addQuadCurve(to: crown, control: CGPoint(x: mid.x, y: mid.y + 1))
            outlined(context, leaf, fill: Palette.train, line: 1.2)
        }

        // The couch: back, seat, then the arms in front.
        for x: CGFloat in [52, 80] {
            context.stroke(Path { $0.move(to: CGPoint(x: x, y: 94)); $0.addLine(to: CGPoint(x: x, y: 99)) }, with: ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        for x: CGFloat in [49, 66] {
            outlined(context, Path(roundedRect: CGRect(x: x, y: 65, width: 17, height: 20), cornerRadius: 4), fill: Palette.accent)
        }
        outlined(context, Path(roundedRect: CGRect(x: 47, y: 81, width: 38, height: 13), cornerRadius: 3), fill: Palette.accent)
        for x: CGFloat in [42, 80] {
            outlined(context, Path(roundedRect: CGRect(x: x, y: 75, width: 10, height: 20), cornerRadius: 4.5), fill: Palette.accent)
        }
        // The fridge.
        outlined(context, Path(roundedRect: CGRect(x: 141, y: 55, width: 24, height: 42), cornerRadius: 3), fill: Palette.card)
        context.stroke(Path { $0.move(to: CGPoint(x: 141, y: 70)); $0.addLine(to: CGPoint(x: 165, y: 70)) }, with: ink, lineWidth: 1.4)
        for (y, height) in [(61.0, 5.0), (74, 9)] {
            context.stroke(Path { $0.move(to: CGPoint(x: 145.5, y: y)); $0.addLine(to: CGPoint(x: 145.5, y: y + height)) }, with: ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }

        // Somebody walks to the fridge, waits a moment, and walks back.
        let steps = 7
        let cycle = time.truncatingRemainder(dividingBy: 9)
        let progress = cycle < 3.5 ? cycle / 3.5 : cycle < 5 ? 1 : cycle < 8.5 ? 1 - (cycle - 5) / 3.5 : 0
        for i in 0..<steps where reduceMotion || Double(i) < progress * Double(steps) {
            let x = 94 + CGFloat(i) * 6.4
            let print = Path(ellipseIn: CGRect(x: x, y: i.isMultiple(of: 2) ? 96 : 102, width: 5.4, height: 3.2))
            context.fill(print, with: .color(Palette.footprints))
        }
    }
}
