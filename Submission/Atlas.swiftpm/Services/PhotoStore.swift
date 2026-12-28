import SwiftUI

/// Small, already decoded pictures, so a grid scrolls without reading full photos again.
enum PhotoStore {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 80 * 1024 * 1024
        return cache
    }()

    enum Size: Int {
        case thumbnail = 480
        case full = 2048
    }

    static func cached(_ asset: MediaAsset, _ size: Size) -> UIImage? {
        cache.object(forKey: key(asset, size))
    }

    static func load(_ asset: MediaAsset, _ size: Size) async -> UIImage? {
        if let image = cached(asset, size) { return image }
        let image: UIImage?
        switch asset.kind {
        case .artwork: image = SampleArtwork.image(asset.artworkKey ?? "")
        case .photo:
            guard let data = asset.imageData else { return nil }
            image = await PhotoProcessing.decode(data, maxPixel: size.rawValue)
        }
        if let image {
            cache.setObject(image, forKey: key(asset, size), cost: Int(image.size.width * image.scale * image.size.height * image.scale) * 4)
        }
        return image
    }

    private static func key(_ asset: MediaAsset, _ size: Size) -> NSString {
        // Sample pictures are shared by their name.
        "\(asset.kind == .artwork ? asset.artworkKey ?? "" : asset.id.uuidString)-\(asset.kind == .artwork ? 0 : size.rawValue)" as NSString
    }
}

/// A photo filling whatever frame it is given.
struct MediaImageView: View {
    let asset: MediaAsset
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image = image ?? PhotoStore.cached(asset, .thumbnail) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Palette.fill.overlay(Image(systemName: "photo").foregroundStyle(Palette.textTertiary))
                }
            }
            .clipped()
            .contentShape(.rect)
            .task(id: asset.id) { image = await PhotoStore.load(asset, .thumbnail) }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(asset.kind == .artwork ? "Sample illustration" : asset.caption.isEmpty ? "Photo" : asset.caption)
    }
}
