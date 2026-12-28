import PDFKit
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// All documents of a trip, grouped by the item they belong to.
struct TripWalletView: View {
    let trip: Trip
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        AtlasNavigationStack {
            AtlasList {
                ForEach(groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.documents) { DocumentRow(document: $0) }
                    }
                }
                Section {
                    AddDocumentMenu(trip: trip, attachment: .trip) { Label("Add for the Whole Trip", systemImage: "plus") }
                } footer: {
                    Text("To add a ticket to a flight or hotel, open that item. Files are encrypted on this device, open with Face ID or your passcode, and are never shared with friends. Keep photos of your passport somewhere made for them.")
                }
            }
            .navigationTitle("Travel Wallet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    /// In the order of the trip, with documents for the whole trip last.
    private var groups: [(title: String, documents: [WalletDocument])] {
        func day(_ d: WalletDocument) -> DayKey? { d.journey?.departureDay ?? d.stay?.checkInDay ?? d.visit?.day ?? d.diningVisit?.day }
        var order: [String] = [], byTitle: [String: [WalletDocument]] = [:]
        for document in trip.documents.sorted(by: { (day($0) ?? trip.endDay.adding(days: 1), $0.createdAt) < (day($1) ?? trip.endDay.adding(days: 1), $1.createdAt) }) {
            let title = document.itemTitle ?? "Whole Trip"
            if byTitle[title] == nil { order.append(title) }
            byTitle[title, default: []].append(document)
        }
        return order.map { ($0, byTitle[$0] ?? []) }
    }
}

/// The documents of one item, on its page.
struct DocumentsSection: View {
    let documents: [WalletDocument]
    let trip: Trip
    let attachment: MemoryAttachment

    var body: some View {
        DetailSection(title: "Travel Wallet", trailing: AnyView(
            AddDocumentMenu(trip: trip, attachment: attachment) {
                Label("Add", systemImage: "plus").font(.subheadline.weight(.semibold)).labelStyle(.titleAndIcon)
            })) {
            if documents.isEmpty {
                Text("Add a ticket, boarding pass or booking, as a PDF or a picture.")
                    .font(.subheadline).foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Metrics.cardPadding).padding(.vertical, 14).cardBackground()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(documents.sorted { $0.createdAt < $1.createdAt }.enumerated()), id: \.element.id) { index, document in
                        if index > 0 { RuleLine().padding(.leading, 52) }
                        DocumentRow(document: document).padding(.horizontal, Metrics.cardPadding).padding(.vertical, 11)
                    }
                }
                .cardBackground()
            }
        }
    }
}

private struct DocumentRow: View {
    let document: WalletDocument
    @Environment(\.modelContext) private var context
    @State private var isOpen = false
    @State private var isRenaming = false
    @State private var isDeleting = false
    @State private var name = ""

    private var caption: String {
        if document.sampleKey != nil { return "Example · \(document.kind.title)" }
        // A document without a name of its own is called after its type already.
        return document.title == document.kind.title ? "Added \(document.createdAt.formatted(date: .abbreviated, time: .omitted))" : document.kind.title
    }

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 12) {
                Image(systemName: document.kind.symbol).font(.title3).foregroundStyle(Palette.accent).frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(document.title).font(.subheadline.weight(.medium)).foregroundStyle(Palette.text)
                    Text(caption).font(.caption).foregroundStyle(Palette.textSecondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "lock.fill").font(.caption).foregroundStyle(Palette.textTertiary).accessibilityLabel("Locked")
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Rename", systemImage: "pencil") { name = document.title; isRenaming = true }
            Button("Delete", systemImage: "trash", role: .destructive) { isDeleting = true }
        }
        .accessibilityAction(named: "Rename") { name = document.title; isRenaming = true }
        .accessibilityAction(named: "Delete") { isDeleting = true }
        .fullScreenCover(isPresented: $isOpen) { DocumentViewer(document: document) }
        .alert("Rename Document", isPresented: $isRenaming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { document.title = trimmed; try? context.save() }
            }
        }
        .confirmationDialog("Delete \(document.title)?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(document)
                try? context.save()
                WalletStore.shared.removeOrphans(in: context)
            }
        } message: { Text("The file is removed from Atlas. This can't be undone.") }
    }
}

// MARK: - Adding

/// Picks a file or a picture, then asks what it is.
struct AddDocumentMenu<Title: View>: View {
    let trip: Trip
    let attachment: MemoryAttachment
    @ViewBuilder var label: Title

    @State private var isPickingFile = false
    @State private var isPickingPhoto = false
    @State private var photo: PhotosPickerItem?
    @State private var draft: Draft?
    @State private var problem: String?

    struct Draft: Identifiable {
        let id = UUID()
        let data: Data
        let isImage: Bool
        let name: String
    }

    var body: some View {
        Menu {
            Button("Choose a File", systemImage: "folder") { isPickingFile = true }
            Button("Choose a Picture", systemImage: "photo") { isPickingPhoto = true }
        } label: { label.foregroundStyle(Palette.accent) }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.pdf, .image]) { result in
            guard case .success(let url) = result else { return }
            let isOutside = url.startAccessingSecurityScopedResource()
            defer { if isOutside { url.stopAccessingSecurityScopedResource() } }
            // Asked first, so a huge file isn't loaded just to be turned away.
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > WalletStore.maxBytes {
                return problem = WalletStore.Problem.tooLarge.localizedDescription
            }
            take(try? Data(contentsOf: url), name: url.deletingPathExtension().lastPathComponent)
        }
        .photosPicker(isPresented: $isPickingPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                take(try? await item.loadTransferable(type: Data.self), name: "")
                photo = nil
            }
        }
        .sheet(item: $draft) { AddDocumentView(trip: trip, attachment: attachment, draft: $0) }
        .alert("Couldn't Add This", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(problem ?? "") }
    }

    private func take(_ data: Data?, name: String) {
        guard let data else { return problem = WalletStore.Problem.unreadable.localizedDescription }
        do {
            let ready = try WalletStore.prepare(data)
            draft = Draft(data: ready.data, isImage: ready.isImage, name: name)
        } catch { problem = error.localizedDescription }
    }
}

private struct AddDocumentView<Title: View>: View {
    let trip: Trip
    let attachment: MemoryAttachment
    let draft: AddDocumentMenu<Title>.Draft
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var kind: DocumentKind
    @State private var problem: String?

    init(trip: Trip, attachment: MemoryAttachment, draft: AddDocumentMenu<Title>.Draft) {
        self.trip = trip
        self.attachment = attachment
        self.draft = draft
        _title = State(initialValue: draft.name)
        let kind: DocumentKind = switch attachment {
        case .journey(let id): trip.journeys.first { $0.id == id }?.mode == .flight ? .boardingPass : .ticket
        case .stay, .dining: .booking
        case .visit: .ticket
        case .trip: .other
        }
        _kind = State(initialValue: kind)
    }

    var body: some View {
        AtlasNavigationStack {
            AtlasForm {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(DocumentKind.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    TextField("Name (optional)", text: $title)
                } footer: {
                    Text("The name shows on the trip page. The document itself opens with Face ID or your passcode.")
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.danger) }
            }
            .navigationTitle("Add to Wallet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).fontWeight(.semibold) }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let document = WalletDocument(title: name.isEmpty ? kind.title : name, kind: kind, isImage: draft.isImage)
        do { try WalletStore.shared.save(draft.data, for: document.id) } catch { return problem = error.localizedDescription }
        context.insert(document)
        document.trip = trip
        switch attachment {
        case .trip: break
        case .journey(let id): document.journey = trip.journeys.first { $0.id == id }
        case .stay(let id): document.stay = trip.stays.first { $0.id == id }
        case .visit(let id): document.visit = trip.visits.first { $0.id == id }
        case .dining(let id): document.diningVisit = trip.diningVisits.first { $0.id == id }
        }
        trip.touch()
        try? context.save()
        dismiss()
    }
}

// MARK: - Showing

/// The document, once the wallet is unlocked. The screen turns bright and stays on for a scanner.
struct DocumentViewer: View {
    let document: WalletDocument
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(WalletLock.self) private var lock
    @State private var pdf: PDFDocument?
    @State private var isMissing = false

    var body: some View {
        AtlasNavigationStack {
            Group {
                if !lock.isUnlocked {
                    ContentUnavailableView {
                        Label("Wallet Locked", systemImage: "lock.fill")
                    } description: {
                        Text("Open it with Face ID or your passcode.")
                    } actions: {
                        Button("Unlock") { Task { await open() } }.buttonStyle(.atlasProminent)
                    }
                } else if let pdf {
                    PDFPages(document: pdf).ignoresSafeArea(edges: .bottom).accessibilityLabel(document.title)
                } else if isMissing {
                    ContentUnavailableView("Can't Open This", systemImage: "doc.questionmark",
                                           description: Text("The file isn't on this device anymore. Delete it and add it again."))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.paper)
            .safeAreaInset(edge: .bottom) {
                if lock.isUnlocked && lock.hasNoPasscode {
                    Text("This device has no passcode, so the wallet isn't locked. Set one in Settings to protect it.")
                        .font(.footnote).foregroundStyle(Palette.textSecondary).padding(.horizontal, 16).padding(.vertical, 13)
                }
            }
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        // Hides the document in the app switcher.
        .overlay { if scenePhase != .active { Palette.paper.ignoresSafeArea() } }
        .task { await open() }
        .onChange(of: lock.isUnlocked) { _, isUnlocked in if !isUnlocked { pdf = nil } }
        .modifier(BrightScreen(isOn: pdf != nil && scenePhase == .active))
    }

    private func open() async {
        guard await lock.unlock() else { return }
        pdf = WalletStore.shared.pdf(for: document)
        isMissing = pdf == nil
    }
}

private struct PDFPages: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.backgroundColor = .clear
        view.document = document
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}

/// Turns the screen all the way up and keeps it awake, and puts both back afterwards.
private struct BrightScreen: ViewModifier {
    let isOn: Bool
    @State private var before: CGFloat?

    func body(content: Content) -> some View {
        content
            .onChange(of: isOn, initial: true) { _, isOn in set(isOn) }
            .onDisappear { set(false) }
    }

    private func set(_ isOn: Bool) {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        UIApplication.shared.isIdleTimerDisabled = isOn
        if isOn, before == nil {
            before = screen?.brightness
            screen?.brightness = 1
        } else if !isOn, let before {
            screen?.brightness = before
            self.before = nil
        }
    }
}
