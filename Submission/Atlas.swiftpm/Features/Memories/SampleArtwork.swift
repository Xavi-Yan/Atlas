import SwiftUI

/// Procedurally drawn illustrations used for sample memories. They ship as code, so the
/// app needs no bundled photo files and no image licensing.
struct SampleArtwork: View {
    let key: String

    /// Drawn once at a photo's size, then used like any other photo.
    static func image(_ key: String) -> UIImage? {
        let renderer = ImageRenderer(content: SampleArtwork(key: key).frame(width: 360, height: 450))
        renderer.scale = 2
        return renderer.uiImage
    }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let rect = CGRect(origin: .zero, size: size)
            switch key {
            case "wing-sunrise":
                sky(&ctx, rect, [.init(red: 0.10, green: 0.14, blue: 0.32), .init(red: 0.95, green: 0.55, blue: 0.35)])
                sun(&ctx, CGPoint(x: w * 0.7, y: h * 0.72), r: h * 0.12, .init(red: 1, green: 0.85, blue: 0.6))
                for i in 0..<6 {
                    let y = h * (0.75 + Double(i % 3) * 0.07)
                    ctx.fill(Path(ellipseIn: CGRect(x: w * Double(i) * 0.2 - 30, y: y, width: w * 0.45, height: h * 0.12)), with: .color(.white.opacity(0.75)))
                }
                var wing = Path()
                wing.move(to: CGPoint(x: 0, y: h * 0.32)); wing.addLine(to: CGPoint(x: w * 0.62, y: h * 0.5))
                wing.addLine(to: CGPoint(x: w * 0.6, y: h * 0.56)); wing.addLine(to: CGPoint(x: 0, y: h * 0.48)); wing.closeSubpath()
                ctx.fill(wing, with: .color(.init(white: 0.12)))
            case "lantern-alley":
                sky(&ctx, rect, [.init(red: 0.06, green: 0.04, blue: 0.08), .init(red: 0.22, green: 0.08, blue: 0.06)])
                for row in 0..<3 {
                    for i in 0..<5 {
                        let c = CGPoint(x: w * (0.1 + Double(i) * 0.2), y: h * (0.2 + Double(row) * 0.22))
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 26, y: c.y - 26, width: 52, height: 52)), with: .color(.orange.opacity(0.18)))
                        ctx.fill(Path(roundedRect: CGRect(x: c.x - 11, y: c.y - 15, width: 22, height: 30), cornerRadius: 10), with: .color(.init(red: 1, green: 0.55, blue: 0.2)))
                    }
                }
                ctx.fill(Path(CGRect(x: 0, y: h * 0.82, width: w, height: h * 0.18)), with: .color(.init(red: 0.12, green: 0.06, blue: 0.05)))
            case "coast-bridge":
                sky(&ctx, rect, [.init(white: 0.86), .init(red: 0.6, green: 0.68, blue: 0.74)])
                ctx.fill(Path(CGRect(x: 0, y: h * 0.72, width: w, height: h * 0.28)), with: .color(.init(red: 0.25, green: 0.4, blue: 0.5)))
                var arch = Path()
                arch.move(to: CGPoint(x: w * 0.15, y: h * 0.72))
                arch.addQuadCurve(to: CGPoint(x: w * 0.85, y: h * 0.72), control: CGPoint(x: w * 0.5, y: h * 0.25))
                ctx.stroke(arch, with: .color(.init(white: 0.95)), lineWidth: 6)
                ctx.fill(Path(CGRect(x: 0, y: h * 0.42, width: w, height: h * 0.04)), with: .color(.init(white: 0.93)))
                for i in 0..<9 { ctx.fill(Path(CGRect(x: w * (0.18 + Double(i) * 0.08), y: h * 0.46, width: 3, height: h * 0.26)), with: .color(.init(white: 0.9))) }
                ctx.fill(Path(CGRect(x: 0, y: h * 0.3, width: w, height: h * 0.3)), with: .color(.white.opacity(0.25)))
            case "cliff-sunset":
                sky(&ctx, rect, [.init(red: 0.35, green: 0.2, blue: 0.45), .init(red: 0.98, green: 0.5, blue: 0.3), .init(red: 1, green: 0.8, blue: 0.45)])
                sun(&ctx, CGPoint(x: w * 0.6, y: h * 0.66), r: h * 0.13, .init(red: 1, green: 0.9, blue: 0.6))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.68, width: w, height: h * 0.32)), with: .color(.init(red: 0.22, green: 0.22, blue: 0.4)))
                var cliff = Path()
                cliff.move(to: CGPoint(x: 0, y: h * 0.4)); cliff.addLine(to: CGPoint(x: w * 0.22, y: h * 0.45))
                cliff.addLine(to: CGPoint(x: w * 0.32, y: h * 0.7)); cliff.addLine(to: CGPoint(x: w * 0.36, y: h)); cliff.addLine(to: CGPoint(x: 0, y: h)); cliff.closeSubpath()
                ctx.fill(cliff, with: .color(.init(red: 0.1, green: 0.08, blue: 0.14)))
            case "aegean-blue":
                sky(&ctx, rect, [.init(red: 0.45, green: 0.72, blue: 0.95), .init(red: 0.85, green: 0.92, blue: 1)])
                ctx.fill(Path(CGRect(x: 0, y: h * 0.55, width: w, height: h * 0.45)), with: .color(.init(red: 0.05, green: 0.3, blue: 0.6)))
                for i in 0..<5 {
                    let x = w * (0.05 + Double(i) * 0.19), y = h * (0.42 + Double(i % 2) * 0.06)
                    ctx.fill(Path(CGRect(x: x, y: y, width: w * 0.16, height: h * 0.2)), with: .color(.white))
                    if i % 2 == 0 {
                        ctx.fill(Path(ellipseIn: CGRect(x: x + w * 0.02, y: y - h * 0.07, width: w * 0.12, height: h * 0.14)), with: .color(.init(red: 0.1, green: 0.35, blue: 0.75)))
                    }
                    ctx.fill(Path(CGRect(x: x + w * 0.06, y: y + h * 0.1, width: w * 0.04, height: h * 0.06)), with: .color(.init(red: 0.1, green: 0.35, blue: 0.75)))
                }
            case "city-lights":
                sky(&ctx, rect, [.init(red: 0.05, green: 0.06, blue: 0.15), .init(red: 0.2, green: 0.12, blue: 0.3)])
                var seed: UInt64 = 7
                for i in 0..<9 {
                    let bw = w * 0.1, bh = h * (0.3 + Double((i * 37) % 40) / 100)
                    let x = Double(i) * w * 0.11
                    ctx.fill(Path(CGRect(x: x, y: h - bh, width: bw, height: bh)), with: .color(.init(white: 0.08)))
                    for wy in stride(from: h - bh + 8, to: h - 6, by: 12) {
                        for wx in stride(from: x + 5, to: x + bw - 5, by: 9) {
                            seed = seed &* 6364136223846793005 &+ 1442695040888963407
                            if seed >> 61 > 3 { ctx.fill(Path(CGRect(x: wx, y: wy, width: 4, height: 5)), with: .color(.yellow.opacity(0.8))) }
                        }
                    }
                }
            case "golden-gate":
                let red = Color(red: 0.75, green: 0.25, blue: 0.18)
                sky(&ctx, rect, [.init(red: 0.55, green: 0.74, blue: 0.88), .init(red: 0.93, green: 0.90, blue: 0.84)])
                hill(&ctx, rect, from: 0.62, peak: 0.50, at: 0.85, .init(red: 0.42, green: 0.50, blue: 0.36))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.66, width: w, height: h * 0.34)), with: .color(.init(red: 0.20, green: 0.40, blue: 0.50)))
                for x in [0.24, 0.76] {
                    for leg in [-0.028, 0.014] { ctx.fill(Path(CGRect(x: w * (x + leg), y: h * 0.18, width: w * 0.016, height: h * 0.54)), with: .color(red)) }
                    for y in [0.20, 0.31, 0.42] { ctx.fill(Path(CGRect(x: w * (x - 0.028), y: h * y, width: w * 0.058, height: h * 0.018)), with: .color(red)) }
                }
                var cable = Path()
                cable.move(to: CGPoint(x: 0, y: h * 0.42)); cable.addQuadCurve(to: CGPoint(x: w * 0.24, y: h * 0.18), control: CGPoint(x: w * 0.14, y: h * 0.38))
                cable.addQuadCurve(to: CGPoint(x: w * 0.76, y: h * 0.18), control: CGPoint(x: w * 0.5, y: h * 0.86)); cable.addQuadCurve(to: CGPoint(x: w, y: h * 0.42), control: CGPoint(x: w * 0.86, y: h * 0.38))
                ctx.stroke(cable, with: .color(red), lineWidth: 4)
                for i in 1..<13 {
                    let t = Double(i) / 13, x = 0.24 + 0.52 * t, y = 0.18 * (1 - t) * (1 - t) + 2 * 0.86 * t * (1 - t) + 0.18 * t * t
                    ctx.fill(Path(CGRect(x: w * x, y: h * y, width: 1.5, height: max(0, h * (0.56 - y)))), with: .color(red.opacity(0.8)))
                }
                ctx.fill(Path(CGRect(x: 0, y: h * 0.555, width: w, height: h * 0.022)), with: .color(red))
                fog(&ctx, rect, y: 0.60)
            case "coast-road":
                sky(&ctx, rect, [.init(red: 0.50, green: 0.72, blue: 0.90), .init(red: 0.95, green: 0.93, blue: 0.86)])
                ctx.fill(Path(CGRect(x: 0, y: h * 0.40, width: w, height: h * 0.60)), with: .color(.init(red: 0.10, green: 0.42, blue: 0.58)))
                var land = Path()
                land.move(to: CGPoint(x: w, y: h * 0.22)); land.addCurve(to: CGPoint(x: w * 0.30, y: h), control1: CGPoint(x: w * 0.45, y: h * 0.34), control2: CGPoint(x: w * 0.62, y: h * 0.72))
                land.addLine(to: CGPoint(x: w, y: h)); land.closeSubpath()
                ctx.fill(land, with: .color(.init(red: 0.60, green: 0.56, blue: 0.32)))
                ctx.stroke(land, with: .color(.white.opacity(0.8)), lineWidth: 5)
                ctx.fill(land, with: .color(.init(red: 0.60, green: 0.56, blue: 0.32)))
                var road = Path()
                road.move(to: CGPoint(x: w * 0.86, y: h * 0.34)); road.addCurve(to: CGPoint(x: w * 0.62, y: h * 1.05), control1: CGPoint(x: w * 0.56, y: h * 0.46), control2: CGPoint(x: w * 0.98, y: h * 0.70))
                ctx.stroke(road, with: .color(.init(white: 0.28)), lineWidth: w * 0.075)
                ctx.stroke(road, with: .color(.init(red: 0.98, green: 0.80, blue: 0.25)), style: StrokeStyle(lineWidth: 2.5, dash: [12, 9]))
                ctx.fill(Path(roundedRect: CGRect(x: w * 0.735, y: h * 0.60, width: w * 0.055, height: h * 0.045), cornerRadius: 4), with: .color(.init(red: 0.78, green: 0.20, blue: 0.15)))
            case "surf-rocks":
                sky(&ctx, rect, [.init(red: 0.62, green: 0.42, blue: 0.55), .init(red: 0.98, green: 0.66, blue: 0.44)])
                sun(&ctx, CGPoint(x: w * 0.50, y: h * 0.47), r: h * 0.055, .init(red: 1, green: 0.94, blue: 0.72))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.50, width: w, height: h * 0.28)), with: .color(.init(red: 0.24, green: 0.32, blue: 0.48)))
                var rock = Path()
                rock.move(to: CGPoint(x: w * 0.12, y: h * 0.72)); rock.addLine(to: CGPoint(x: w * 0.20, y: h * 0.36)); rock.addLine(to: CGPoint(x: w * 0.46, y: h * 0.28)); rock.addLine(to: CGPoint(x: w * 0.80, y: h * 0.36)); rock.addLine(to: CGPoint(x: w * 0.88, y: h * 0.72)); rock.closeSubpath()
                rock.move(to: CGPoint(x: w * 0.44, y: h * 0.72)); rock.addLine(to: CGPoint(x: w * 0.45, y: h * 0.52)); rock.addQuadCurve(to: CGPoint(x: w * 0.57, y: h * 0.52), control: CGPoint(x: w * 0.51, y: h * 0.43)); rock.addLine(to: CGPoint(x: w * 0.58, y: h * 0.72)); rock.closeSubpath()
                ctx.fill(rock, with: .color(.init(red: 0.16, green: 0.12, blue: 0.18)), style: FillStyle(eoFill: true))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.72, width: w, height: h * 0.28)), with: .color(.init(red: 0.72, green: 0.52, blue: 0.52)))
                for i in 0..<3 {
                    var foam = Path(); let y = h * (0.73 + Double(i) * 0.055)
                    foam.move(to: CGPoint(x: 0, y: y)); foam.addCurve(to: CGPoint(x: w, y: y + 6), control1: CGPoint(x: w * 0.3, y: y + 20), control2: CGPoint(x: w * 0.65, y: y - 16))
                    ctx.stroke(foam, with: .color(.white.opacity(0.75 - Double(i) * 0.2)), lineWidth: 6 - Double(i))
                }
            case "pier-wheel":
                sky(&ctx, rect, [.init(red: 0.16, green: 0.14, blue: 0.36), .init(red: 0.92, green: 0.45, blue: 0.45), .init(red: 1, green: 0.76, blue: 0.45)])
                let c = CGPoint(x: w * 0.56, y: h * 0.40), r = w * 0.27
                var frame = Path(); frame.move(to: CGPoint(x: c.x - r * 0.6, y: h * 0.70)); frame.addLine(to: c); frame.addLine(to: CGPoint(x: c.x + r * 0.6, y: h * 0.70))
                ctx.stroke(frame, with: .color(.init(white: 0.95)), lineWidth: 5)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(.init(white: 0.95)), lineWidth: 4)
                let cars: [Color] = [.init(red: 0.98, green: 0.78, blue: 0.25), .init(red: 0.90, green: 0.32, blue: 0.28), .init(red: 0.30, green: 0.70, blue: 0.72)]
                for i in 0..<12 {
                    let a = Double(i) * .pi / 6, p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                    var spoke = Path(); spoke.move(to: c); spoke.addLine(to: p); ctx.stroke(spoke, with: .color(.white.opacity(0.7)), lineWidth: 1.5)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 10, y: p.y - 10, width: 20, height: 20)), with: .color(cars[i % 3]))
                }
                ctx.fill(Path(CGRect(x: 0, y: h * 0.78, width: w, height: h * 0.22)), with: .color(.init(red: 0.22, green: 0.18, blue: 0.38)))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.70, width: w, height: h * 0.035)), with: .color(.init(red: 0.24, green: 0.15, blue: 0.14)))
                for i in 0..<9 { ctx.fill(Path(CGRect(x: w * (0.04 + Double(i) * 0.115), y: h * 0.73, width: 7, height: h * 0.14)), with: .color(.init(red: 0.20, green: 0.12, blue: 0.13))) }
            case "thames-dusk":
                sky(&ctx, rect, [.init(red: 0.14, green: 0.20, blue: 0.38), .init(red: 0.75, green: 0.55, blue: 0.60)])
                let stone = Color(red: 0.13, green: 0.13, blue: 0.20)
                for (x, bw, top) in [(0.0, 0.16, 0.44), (0.14, 0.10, 0.38), (0.72, 0.14, 0.40), (0.84, 0.18, 0.46)] { ctx.fill(Path(CGRect(x: w * x, y: h * top, width: w * bw, height: h * (0.62 - top))), with: .color(stone.opacity(0.7))) }
                ctx.fill(Path(CGRect(x: w * 0.44, y: h * 0.24, width: w * 0.12, height: h * 0.40)), with: .color(stone))
                var spire = Path(); spire.move(to: CGPoint(x: w * 0.43, y: h * 0.24)); spire.addLine(to: CGPoint(x: w * 0.50, y: h * 0.09)); spire.addLine(to: CGPoint(x: w * 0.57, y: h * 0.24)); spire.closeSubpath()
                ctx.fill(spire, with: .color(stone))
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.458, y: h * 0.265, width: w * 0.084, height: w * 0.084)), with: .color(.init(red: 1, green: 0.90, blue: 0.62)))
                var hands = Path(); let hub = CGPoint(x: w * 0.5, y: h * 0.265 + w * 0.042)
                hands.move(to: CGPoint(x: hub.x, y: hub.y - w * 0.030)); hands.addLine(to: hub); hands.addLine(to: CGPoint(x: hub.x + w * 0.020, y: hub.y + w * 0.012))
                ctx.stroke(hands, with: .color(stone), lineWidth: 2.5)
                ctx.fill(Path(CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.38)), with: .color(.init(red: 0.16, green: 0.20, blue: 0.32)))
                for i in 0..<14 { ctx.fill(Path(CGRect(x: w * (0.30 + Double((i * 29) % 40) / 100), y: h * (0.66 + Double(i) * 0.022), width: w * 0.12, height: 3)), with: .color(.init(red: 1, green: 0.85, blue: 0.55).opacity(0.65))) }
            case "pastry":
                ctx.fill(Path(rect), with: .color(.init(red: 0.86, green: 0.80, blue: 0.70)))
                for i in 0..<5 { ctx.fill(Path(CGRect(x: 0, y: h * Double(i) * 0.2, width: w, height: 2)), with: .color(.init(red: 0.70, green: 0.60, blue: 0.48))) }
                disc(&ctx, CGPoint(x: w * 0.5, y: h * 0.52), w * 0.40, .init(white: 0.97)); disc(&ctx, CGPoint(x: w * 0.5, y: h * 0.52), w * 0.31, .init(white: 0.92))
                disc(&ctx, CGPoint(x: w * 0.5, y: h * 0.52), w * 0.24, .init(red: 0.80, green: 0.52, blue: 0.24))
                var swirl = Path()
                for i in 0...150 {
                    let a = Double(i) / 150 * 5 * .pi, r = w * 0.225 * Double(i) / 150, p = CGPoint(x: w * 0.5 + cos(a) * r, y: h * 0.52 + sin(a) * r)
                    if i == 0 { swirl.move(to: p) } else { swirl.addLine(to: p) }
                }
                ctx.stroke(swirl, with: .color(.init(red: 0.45, green: 0.24, blue: 0.10)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                for i in 0..<16 { disc(&ctx, CGPoint(x: w * (0.5 + 0.17 * cos(Double(i) * 2.4) * Double(i % 4 + 1) / 4), y: h * 0.52 + w * 0.17 * sin(Double(i) * 2.4) * Double(i % 4 + 1) / 4), 5, .init(red: 0.52, green: 0.68, blue: 0.30)) }
                disc(&ctx, CGPoint(x: w * 0.86, y: h * 0.16), w * 0.13, .init(white: 0.97)); disc(&ctx, CGPoint(x: w * 0.86, y: h * 0.16), w * 0.10, .init(red: 0.30, green: 0.17, blue: 0.09))
            case "glass-pyramid":
                sky(&ctx, rect, [.init(red: 0.30, green: 0.48, blue: 0.72), .init(red: 0.92, green: 0.86, blue: 0.80)])
                ctx.fill(Path(CGRect(x: 0, y: h * 0.40, width: w, height: h * 0.28)), with: .color(.init(red: 0.80, green: 0.72, blue: 0.58)))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.36, width: w, height: h * 0.05)), with: .color(.init(red: 0.38, green: 0.42, blue: 0.48)))
                for i in 0..<9 { ctx.fill(Path(roundedRect: CGRect(x: w * (0.03 + Double(i) * 0.11), y: h * 0.47, width: w * 0.05, height: h * 0.16), cornerRadius: 8), with: .color(.init(red: 0.46, green: 0.40, blue: 0.34))) }
                ctx.fill(Path(CGRect(x: 0, y: h * 0.68, width: w, height: h * 0.32)), with: .color(.init(red: 0.70, green: 0.66, blue: 0.62)))
                let top = CGPoint(x: w * 0.5, y: h * 0.30), left = CGPoint(x: w * 0.12, y: h * 0.76), right = CGPoint(x: w * 0.88, y: h * 0.76)
                var glass = Path(); glass.move(to: top); glass.addLine(to: right); glass.addLine(to: left); glass.closeSubpath()
                ctx.fill(glass, with: .linearGradient(Gradient(colors: [.init(red: 0.82, green: 0.92, blue: 0.96), .init(red: 0.45, green: 0.62, blue: 0.74)]), startPoint: top, endPoint: CGPoint(x: w * 0.5, y: h * 0.76)))
                var lines = Path()
                for i in 1..<9 {
                    let t = Double(i) / 9
                    func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
                    lines.move(to: mix(left, right)); lines.addLine(to: mix(left, top)); lines.move(to: mix(left, right)); lines.addLine(to: CGPoint(x: right.x + (top.x - right.x) * (1 - t), y: right.y + (top.y - right.y) * (1 - t)))
                }
                ctx.stroke(lines, with: .color(.white.opacity(0.75)), lineWidth: 1.5); ctx.stroke(glass, with: .color(.white), lineWidth: 3)
            case "temple":
                sky(&ctx, rect, [.init(red: 0.98, green: 0.72, blue: 0.48), .init(red: 1, green: 0.92, blue: 0.76)])
                hill(&ctx, rect, from: 0.80, peak: 0.66, at: 0.5, .init(red: 0.62, green: 0.50, blue: 0.36))
                let marble = Color(red: 0.96, green: 0.91, blue: 0.82), shade = Color(red: 0.78, green: 0.66, blue: 0.52)
                var roof = Path(); roof.move(to: CGPoint(x: w * 0.14, y: h * 0.38)); roof.addLine(to: CGPoint(x: w * 0.5, y: h * 0.25)); roof.addLine(to: CGPoint(x: w * 0.70, y: h * 0.32)); roof.addLine(to: CGPoint(x: w * 0.72, y: h * 0.38)); roof.closeSubpath()
                ctx.fill(roof, with: .color(marble)); ctx.fill(Path(CGRect(x: w * 0.12, y: h * 0.38, width: w * 0.76, height: h * 0.05)), with: .color(shade))
                for i in 0..<7 {
                    let x = w * (0.145 + Double(i) * 0.107)
                    ctx.fill(Path(CGRect(x: x, y: h * 0.43, width: w * 0.062, height: h * 0.26)), with: .color(marble)); ctx.fill(Path(CGRect(x: x + w * 0.042, y: h * 0.43, width: w * 0.020, height: h * 0.26)), with: .color(shade))
                }
                ctx.fill(Path(CGRect(x: w * 0.10, y: h * 0.69, width: w * 0.80, height: h * 0.035)), with: .color(marble)); ctx.fill(Path(CGRect(x: w * 0.07, y: h * 0.725, width: w * 0.86, height: h * 0.03)), with: .color(shade))
            case "ferry-wake":
                sky(&ctx, rect, [.init(red: 0.38, green: 0.66, blue: 0.92), .init(red: 0.86, green: 0.94, blue: 0.98)])
                hill(&ctx, rect, from: 0.40, peak: 0.31, at: 0.24, .init(red: 0.62, green: 0.62, blue: 0.66))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.40, width: w, height: h * 0.60)), with: .color(.init(red: 0.06, green: 0.32, blue: 0.62)))
                var wake = Path(); wake.move(to: CGPoint(x: w * 0.50, y: h * 0.40)); wake.addCurve(to: CGPoint(x: w * 0.92, y: h), control1: CGPoint(x: w * 0.54, y: h * 0.60), control2: CGPoint(x: w * 0.70, y: h * 0.82))
                wake.addLine(to: CGPoint(x: w * 0.08, y: h)); wake.addCurve(to: CGPoint(x: w * 0.50, y: h * 0.40), control1: CGPoint(x: w * 0.30, y: h * 0.82), control2: CGPoint(x: w * 0.46, y: h * 0.60))
                ctx.fill(wake, with: .linearGradient(Gradient(colors: [.white.opacity(0.35), .white.opacity(0.9)]), startPoint: CGPoint(x: 0, y: h * 0.4), endPoint: CGPoint(x: 0, y: h)))
                ctx.fill(Path(CGRect(x: 0, y: h * 0.86, width: w, height: h * 0.022)), with: .color(.white)); ctx.fill(Path(CGRect(x: 0, y: h * 0.93, width: w, height: h * 0.014)), with: .color(.white))
                for i in 0..<5 { ctx.fill(Path(CGRect(x: w * (0.06 + Double(i) * 0.215), y: h * 0.86, width: 8, height: h * 0.14)), with: .color(.white)) }
                var flag = Path(); flag.move(to: CGPoint(x: w * 0.735, y: h * 0.56)); flag.addQuadCurve(to: CGPoint(x: w * 0.95, y: h * 0.58), control: CGPoint(x: w * 0.84, y: h * 0.52)); flag.addLine(to: CGPoint(x: w * 0.95, y: h * 0.68)); flag.addQuadCurve(to: CGPoint(x: w * 0.735, y: h * 0.66), control: CGPoint(x: w * 0.84, y: h * 0.62)); flag.closeSubpath()
                ctx.fill(flag, with: .color(.init(red: 0.12, green: 0.40, blue: 0.75))); ctx.fill(Path(CGRect(x: w * 0.72, y: h * 0.54, width: 6, height: h * 0.32)), with: .color(.white))
                ctx.fill(Path(CGRect(x: w * 0.735, y: h * 0.60, width: w * 0.215, height: h * 0.018)), with: .color(.white))
            case "aurora":
                sky(&ctx, rect, [.init(red: 0.02, green: 0.04, blue: 0.1), .init(red: 0.05, green: 0.12, blue: 0.2)])
                for band in 0..<3 {
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: h * (0.35 + Double(band) * 0.08)))
                    for x in stride(from: 0.0, through: w, by: 8) {
                        p.addLine(to: CGPoint(x: x, y: h * (0.35 + Double(band) * 0.08) + sin(x / 40 + Double(band)) * 18))
                    }
                    ctx.stroke(p, with: .color(.green.opacity(0.45 - Double(band) * 0.1)), lineWidth: 26)
                }
                var hills = Path()
                hills.move(to: CGPoint(x: 0, y: h * 0.8)); hills.addLine(to: CGPoint(x: w * 0.3, y: h * 0.68))
                hills.addLine(to: CGPoint(x: w * 0.55, y: h * 0.78)); hills.addLine(to: CGPoint(x: w * 0.8, y: h * 0.66))
                hills.addLine(to: CGPoint(x: w, y: h * 0.76)); hills.addLine(to: CGPoint(x: w, y: h)); hills.addLine(to: CGPoint(x: 0, y: h)); hills.closeSubpath()
                ctx.fill(hills, with: .color(.black))
            default:
                sky(&ctx, rect, [.init(red: 0.3, green: 0.45, blue: 0.7), .init(red: 0.9, green: 0.75, blue: 0.6)])
                sun(&ctx, CGPoint(x: w * 0.7, y: h * 0.4), r: h * 0.1, .white)
                var m = Path()
                m.move(to: CGPoint(x: 0, y: h)); m.addLine(to: CGPoint(x: w * 0.35, y: h * 0.5)); m.addLine(to: CGPoint(x: w * 0.6, y: h * 0.8))
                m.addLine(to: CGPoint(x: w * 0.8, y: h * 0.6)); m.addLine(to: CGPoint(x: w, y: h)); m.closeSubpath()
                ctx.fill(m, with: .color(.init(red: 0.15, green: 0.2, blue: 0.3)))
            }
        }
        .accessibilityLabel("Sample illustration")
    }

    private func disc(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }

    private func hill(_ ctx: inout GraphicsContext, _ rect: CGRect, from base: Double, peak: Double, at x: Double, _ color: Color) {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: 0, y: h * base)); p.addQuadCurve(to: CGPoint(x: w, y: h * base), control: CGPoint(x: w * x, y: h * (2 * peak - base)))
        p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.closeSubpath()
        ctx.fill(p, with: .color(color))
    }

    private func fog(_ ctx: inout GraphicsContext, _ rect: CGRect, y: Double) {
        for i in 0..<5 { ctx.fill(Path(ellipseIn: CGRect(x: rect.width * (Double(i) * 0.22 - 0.12), y: rect.height * (y + Double(i % 2) * 0.03), width: rect.width * 0.42, height: rect.height * 0.10)), with: .color(.white.opacity(0.45))) }
    }

    private func sky(_ ctx: inout GraphicsContext, _ rect: CGRect, _ colors: [Color]) {
        ctx.fill(Path(rect), with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: 0, y: rect.height)))
    }

    private func sun(_ ctx: inout GraphicsContext, _ c: CGPoint, r: CGFloat, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 2, y: c.y - r * 2, width: r * 4, height: r * 4)), with: .color(color.opacity(0.2)))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(color))
    }
}
