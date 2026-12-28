import SwiftData
import SwiftUI

/// What to show full screen, and where to start.
struct MemoryViewerRequest: Identifiable {
    let id = UUID()
    let items: [MemoryItem]
    let start: UUID
    /// Leaves the viewer for the plan the memory belongs to.
    var onShowInTrip: ((Memory) -> Void)? = nil
}

/// Photos and notes, one at a time, on black. Swipe for the next, pinch to look closer, tap to hide the text.
struct MemoryViewer: View {
    private let onShowInTrip: ((Memory) -> Void)?
    @State private var items: [MemoryItem]
    @State private var current: UUID?
    @State private var showsText = true
    @State private var editing: Memory?
    @State private var confirmDelete = false
    @State private var shared: SharedPhoto?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private struct SharedPhoto { let id: UUID; let image: Image }

    init(request: MemoryViewerRequest) {
        onShowInTrip = request.onShowInTrip
        _items = State(initialValue: request.items)
        _current = State(initialValue: request.start)
    }

    private var index: Int { items.firstIndex { $0.id == current } ?? 0 }
    private var item: MemoryItem? { items.indices.contains(index) ? items[index] : nil }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(items) { item in
                        page(item)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .accessibilityHidden(item.id != current)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .ignoresSafeArea()

            if let item {
                VStack(spacing: 0) {
                    topBar(item)
                    Spacer(minLength: 0)
                    if showsText, item.asset != nil { caption(item) }
                }
                .opacity(showsText || item.asset == nil ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: showsText)
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden(!showsText)
        .sensoryFeedback(.selection, trigger: item?.memory.isFavorite)
        .task(id: current) {
            shared = nil
            guard let asset = item?.asset, let image = await PhotoStore.load(asset, .full) else { return }
            shared = SharedPhoto(id: asset.id, image: Image(uiImage: image))
        }
        .sheet(item: $editing) { memory in
            AtlasNavigationStack {
                if let trip = memory.trip { MemoryEditorView(trip: trip, attachment: .trip, existing: memory) }
            }
        }
        .onChange(of: editing?.id) { _, id in if id == nil { reload() } }
        .confirmationDialog(item?.asset == nil ? "Delete this note?" : "Delete this photo?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        } message: {
            Text(deleteMessage)
        }
    }

    @ViewBuilder
    private func page(_ item: MemoryItem) -> some View {
        if let asset = item.asset {
            FullPhoto(asset: asset, isCurrent: item.id == current, label: item.memory.title) { showsText.toggle() }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "quote.opening").font(.title.weight(.bold)).foregroundStyle(.white.opacity(0.5)).accessibilityHidden(true)
                    Text(item.memory.title).font(.atlas(.title, .bold))
                    if !item.memory.text.isEmpty { Text(item.memory.text).font(.system(.title3, design: .serif)).lineSpacing(5) }
                    Text(place(item.memory)).font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                .padding(28)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center)
            .safeAreaPadding(.vertical, 110)
        }
    }

    private func topBar(_ item: MemoryItem) -> some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: { icon("xmark") }.accessibilityLabel("Close")
            Spacer(minLength: 0)
            Button {
                item.memory.isFavorite.toggle()
                try? context.save()
            } label: { icon(item.memory.isFavorite ? "heart.fill" : "heart") }
                .accessibilityLabel(item.memory.isFavorite ? "Remove from favorites" : "Add to favorites")
            Menu {
                if let shared, shared.id == item.asset?.id {
                    ShareLink(item: shared.image, preview: SharePreview(item.memory.title, image: shared.image)) { Label("Share Photo", systemImage: "square.and.arrow.up") }
                }
                Button("Edit Text and Date", systemImage: "pencil") { editing = item.memory }
                if let onShowInTrip {
                    Button("Show in Trip", systemImage: "suitcase.rolling") {
                        dismiss()
                        onShowInTrip(item.memory)
                    }
                }
                Divider()
                Button(item.asset == nil ? "Delete Note" : "Delete Photo", systemImage: "trash", role: .destructive) { confirmDelete = true }
            } label: { icon("ellipsis") }
                .accessibilityLabel("More")
        }
        .buttonStyle(.plain)
        .overlay {
            if items.count > 1 {
                Text("\(index + 1) of \(items.count)").font(.footnote.weight(.semibold).monospacedDigit())
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .shadow(color: .black.opacity(0.6), radius: 3)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
            .frame(width: 40, height: 40)
            .background(.black.opacity(0.45), in: .circle)
            .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.75))
            .contentShape(.circle)
    }

    private func caption(_ item: MemoryItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.memory.title).font(.atlas(.title3, .bold))
            if !item.memory.text.isEmpty { Text(item.memory.text).font(.system(.subheadline, design: .serif)).lineLimit(5) }
            Text(place(item.memory)).font(.caption).foregroundStyle(.white.opacity(0.8))
            if item.asset?.kind == .artwork {
                Text("Sample picture, drawn by Atlas").font(.caption2).foregroundStyle(.white.opacity(0.65))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.top, 44).padding(.bottom, 14)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5)).ignoresSafeArea())
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    private func place(_ memory: Memory) -> String {
        let name = memory.contextTitle ?? memory.locationName
        return [memory.isUndated ? "No date" : memory.day.fullText, name == memory.title ? nil : name, memory.trip?.name].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Changes

    private var deleteMessage: String {
        guard let item else { return "" }
        if item.asset != nil, item.memory.media.count > 1 { return "It will be removed from Atlas. The original in your photo library stays." }
        if item.asset != nil, !item.memory.text.isEmpty { return "Its text will be kept as a note. The original in your photo library stays." }
        return item.asset == nil ? "Its text will be permanently removed." : "It will be removed from Atlas, along with its memory. The original in your photo library stays."
    }

    private func delete() {
        guard let item else { return }
        let next = items.indices.contains(index + 1) ? items[index + 1].id : index > 0 ? items[index - 1].id : nil
        let memory = item.memory
        // Words are kept when the last photo goes, as a note in the same place.
        let becomesNote = item.asset != nil && memory.media.count == 1 && !memory.text.isEmpty
        if let asset = item.asset, memory.media.count > 1 || becomesNote {
            memory.media.removeAll { $0.id == asset.id }
            context.delete(asset)
        } else {
            context.delete(memory)
        }
        memory.trip?.touch()
        try? context.save()
        if becomesNote {
            items[index] = MemoryItem(memory: memory, asset: nil)
            current = memory.id
            return
        }
        items.removeAll { $0.id == item.id }
        guard let next else { return dismiss() }
        current = next
    }

    /// Photos may have been added while editing.
    private func reload() {
        var seen = Set<UUID>()
        items = items.filter { !$0.memory.isDeleted }.flatMap { item in
            seen.insert(item.memory.id).inserted ? MemoryLibrary.items([item.memory]) : []
        }
        if !items.contains(where: { $0.id == current }) { current = items.first?.id }
    }
}

private struct FullPhoto: View {
    let asset: MediaAsset
    let isCurrent: Bool
    let label: String
    let onTap: () -> Void
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image = image ?? PhotoStore.cached(asset, .full) ?? PhotoStore.cached(asset, .thumbnail) {
                ZoomableImage(image: image, isCurrent: isCurrent, onTap: onTap)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task(id: asset.id) { image = await PhotoStore.load(asset, .full) }
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(asset.kind == .artwork ? "Sample illustration: \(label)" : "Photo: \(label)")
    }
}

/// Pinch and double-tap to zoom, as in Photos.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let isCurrent: Bool
    let onTap: () -> Void

    func makeUIView(context: Context) -> ZoomView { ZoomView() }

    func updateUIView(_ view: ZoomView, context: Context) {
        view.onTap = onTap
        view.show(image)
        // The next time it comes on screen it starts whole again.
        if !isCurrent, view.zoomScale != 1 { view.setZoomScale(1, animated: false) }
    }

    final class ZoomView: UIScrollView, UIScrollViewDelegate {
        private let imageView = UIImageView()
        private var laidOutSize = CGSize.zero
        var onTap: () -> Void = {}

        init() {
            super.init(frame: .zero)
            delegate = self
            maximumZoomScale = 5
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            imageView.contentMode = .scaleAspectFit
            addSubview(imageView)
            let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
            double.numberOfTapsRequired = 2
            let single = UITapGestureRecognizer(target: self, action: #selector(tapped))
            single.require(toFail: double)
            addGestureRecognizer(double)
            addGestureRecognizer(single)
        }

        required init?(coder: NSCoder) { nil }

        func show(_ image: UIImage) {
            guard imageView.image !== image else { return }
            imageView.image = image
            laidOutSize = .zero
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let image = imageView.image, image.size.width > 0, bounds.width > 0 else { return }
            if laidOutSize != bounds.size {
                laidOutSize = bounds.size
                zoomScale = 1
                let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
                imageView.frame = CGRect(origin: .zero, size: CGSize(width: image.size.width * scale, height: image.size.height * scale))
                contentSize = imageView.frame.size
            }
            // Keeps a photo smaller than the screen in the middle.
            contentInset = UIEdgeInsets(top: max(0, (bounds.height - contentSize.height) / 2), left: max(0, (bounds.width - contentSize.width) / 2), bottom: 0, right: 0)
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc private func tapped() { onTap() }

        @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
            if zoomScale > 1 { return setZoomScale(1, animated: true) }
            let p = gesture.location(in: imageView), size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: p.x - size.width / 2, y: p.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}
