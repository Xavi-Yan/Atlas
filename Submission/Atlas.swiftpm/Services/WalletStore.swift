import Foundation
import LocalAuthentication
import PDFKit
import SwiftData
import UIKit

/// Keeps the files of the travel wallet. Each is written with complete protection: iOS encrypts it,
/// and it can't be read while the device is locked.
struct WalletStore {
    /// Set once at launch. A run with throwaway data gets a throwaway folder, so it never touches real files.
    static var shared = WalletStore(folder: .applicationSupportDirectory.appending(path: "Wallet"))

    let folder: URL
    static let maxBytes = 25 * 1024 * 1024

    enum Problem: LocalizedError, Equatable {
        case tooLarge, unreadable, needsPassword, couldntSave

        var errorDescription: String? {
            switch self {
            case .tooLarge: "This file is larger than 25 MB."
            case .unreadable: "Atlas can only keep PDFs and pictures."
            case .needsPassword: "This PDF needs a password. Save a copy without one, then add that."
            case .couldntSave: "The file couldn't be saved. There may not be enough space."
            }
        }
    }

    private func url(for id: UUID) -> URL { folder.appending(path: id.uuidString) }

    /// Checks a file and prepares it for saving. Pictures are saved as JPEG, large enough for a barcode.
    static func prepare(_ data: Data) throws(Problem) -> (data: Data, isImage: Bool) {
        guard data.count <= maxBytes else { throw .tooLarge }
        if let pdf = PDFDocument(data: data) {
            if pdf.isLocked { throw .needsPassword }
            guard pdf.pageCount > 0 else { throw .unreadable }
            return (data, false)
        }
        guard let picture = PhotoProcessing.downscaledJPEG(data, maxDimension: 3000) else { throw .unreadable }
        return (picture, true)
    }

    func save(_ data: Data, for id: UUID) throws(Problem) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url(for: id), options: [.atomic, .completeFileProtection])
        } catch { throw .couldntSave }
    }

    func data(for id: UUID) -> Data? { try? Data(contentsOf: url(for: id)) }

    /// Removes files whose document was deleted, alone or together with its item or trip.
    func removeFiles(except kept: Set<UUID>) {
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            if let id = UUID(uuidString: file.lastPathComponent), !kept.contains(id) { try? FileManager.default.removeItem(at: file) }
        }
    }

    func removeOrphans(in context: ModelContext) {
        // If the documents can't be listed, nothing is known to be an orphan.
        guard let documents = try? context.fetch(FetchDescriptor<WalletDocument>()) else { return }
        removeFiles(except: Set(documents.map(\.id)))
    }

    /// One page per picture, so tickets of either kind open in the same viewer and can be zoomed.
    func pdf(for document: WalletDocument) -> PDFDocument? {
        if let key = document.sampleKey { return PDFDocument(data: SampleTicket.pdf(key: key)) }
        guard let data = data(for: document.id) else { return nil }
        guard document.isImage else { return PDFDocument(data: data) }
        guard let image = UIImage(data: data), let page = PDFPage(image: image) else { return nil }
        let pdf = PDFDocument()
        pdf.insert(page, at: 0)
        return pdf
    }
}

/// Opens the wallet with Face ID, Touch ID or the passcode, and closes it when Atlas is left.
@Observable
final class WalletLock {
    enum Outcome { case success, failure, noPasscode }

    private(set) var isUnlocked = false
    /// The device has no passcode, so there is nothing to lock with.
    private(set) var hasNoPasscode = false
    private let authenticate: () async -> Outcome

    init(authenticate: @escaping () async -> Outcome = WalletLock.askDevice) { self.authenticate = authenticate }

    func unlock() async -> Bool {
        if isUnlocked { return true }
        let outcome = await authenticate()
        hasNoPasscode = outcome == .noPasscode
        isUnlocked = outcome != .failure
        return isUnlocked
    }

    func lock() { isUnlocked = false }

    private static func askDevice() async -> Outcome {
        let context = LAContext()
        var error: NSError?
        #if targetEnvironment(simulator)
        // A simulator has no passcode but says it can ask for one, and the question then never appears.
        // Turn on Face ID in the simulator's Features menu to see the lock.
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .noPasscode }
        #endif
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return error?.code == LAError.passcodeNotSet.rawValue ? .noPasscode : .failure
        }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open your travel wallet")) == true ? .success : .failure
    }
}

/// Example documents, drawn by Atlas. They carry no barcode and no company's design, and say what they are.
enum SampleTicket {
    static let texts: [String: (title: String, lines: [(String, String)])] = [
        "flight": ("Boarding Pass", [("Flight", "UA 7"), ("From", "Houston IAH"), ("To", "Tokyo NRT"), ("Departs", "10:50 AM")]),
        "train": ("Train Ticket", [("Train", "Nozomi 225"), ("From", "Tokyo Station"), ("To", "Kyoto Station"), ("Departs", "11:00 AM")]),
    ]

    static func pdf(key: String) -> Data {
        let page = CGRect(x: 0, y: 0, width: 360, height: 520)
        let ticket = texts[key] ?? ("Document", [])
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            UIColor(red: 0.99, green: 0.98, blue: 0.94, alpha: 1).setFill()
            context.fill(page)
            let ink = UIColor(red: 0.15, green: 0.19, blue: 0.17, alpha: 1), red = UIColor(red: 0.65, green: 0.24, blue: 0.17, alpha: 1)
            func draw(_ text: String, _ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor, at point: CGPoint) {
                let font = UIFont(descriptor: UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor.withDesign(.serif) ?? .init(), size: size)
                (text as NSString).draw(at: point, withAttributes: [.font: font, .foregroundColor: color])
            }
            red.setStroke()
            let border = UIBezierPath(roundedRect: page.insetBy(dx: 16, dy: 16), cornerRadius: 12)
            border.lineWidth = 2
            border.stroke()
            draw("SAMPLE", 34, .heavy, red, at: CGPoint(x: 36, y: 34))
            draw("Not valid for travel", 15, .medium, red, at: CGPoint(x: 36, y: 76))
            draw(ticket.title, 28, .bold, ink, at: CGPoint(x: 36, y: 122))
            for (i, line) in ticket.lines.enumerated() {
                let y = 178 + CGFloat(i) * 54
                draw(line.0, 13, .regular, ink.withAlphaComponent(0.65), at: CGPoint(x: 36, y: y))
                draw(line.1, 21, .semibold, ink, at: CGPoint(x: 36, y: y + 17))
            }
            draw("Drawn by Atlas as an example", 12, .regular, ink.withAlphaComponent(0.65), at: CGPoint(x: 36, y: 470))
        }
    }
}
