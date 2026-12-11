import AppKit
import SwiftUI

struct BrewPreparedArtwork: @unchecked Sendable {
    var paintings: [String: NSImage] = [:]
    var byteCounts: [String: Int] = [:]

    init(paintings: [String: NSImage] = [:]) {
        self.paintings = paintings
        for (key, image) in paintings {
            if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                byteCounts[key] = cgImage.bytesPerRow * cgImage.height
            }
        }
    }
}

private actor BrewPreviewArtworkLoader {
    let load: @Sendable (BrewVisualStyle) -> BrewPreparedArtwork
    init(load: @escaping @Sendable (BrewVisualStyle) -> BrewPreparedArtwork) { self.load = load }
    func prepare(_ style: BrewVisualStyle) -> BrewPreparedArtwork {
        guard !Task.isCancelled else { return BrewPreparedArtwork() }
        return load(style)
    }
}

@MainActor final class BrewStylePreviewPreparation: ObservableObject {
    @Published private(set) var artwork = BrewPreparedArtwork()
    private var prepared: [BrewVisualStyle: BrewPreparedArtwork] = [:]
    private var tasks: [BrewVisualStyle: Task<BrewPreparedArtwork, Never>] = [:]
    private let loader: BrewPreviewArtworkLoader
    private var generation = UUID()
    private var selecting = false
    private var visibleStyle: BrewVisualStyle?
    var retainedStyleCount: Int { prepared.count }
    var retainedDecodedBytes: Int { artwork.byteCounts.values.reduce(0, +) }

    init(load: @escaping @Sendable (BrewVisualStyle) -> BrewPreparedArtwork = {
        BrewPreparedArtwork(paintings: BrewStyleArtworkPreparation.preparedPaintings($0))
    }) { loader = BrewPreviewArtworkLoader(load: load) }

    static func neighborhood(around style: BrewVisualStyle) -> [BrewVisualStyle] {
        let styles = BrewVisualStyle.presets
        guard let index = styles.firstIndex(of: style) else { return [style] }
        return [style, styles[(index + 1) % styles.count], styles[(index + styles.count - 1) % styles.count]]
    }

    func prepareSelection(_ style: BrewVisualStyle) async -> BrewPreparedArtwork {
        guard !Task.isCancelled else { return BrewPreparedArtwork() }
        selecting = true
        if let visibleStyle, let current = prepared[visibleStyle] { artwork = current }
        retain(around: style)
        return await resource(for: style)
    }

    func activate(_ style: BrewVisualStyle, artwork: BrewPreparedArtwork) {
        selecting = false
        visibleStyle = style
        retain(around: style)
        prepared[style] = artwork
        publish()
    }

    func prewarm(around style: BrewVisualStyle) async {
        guard !selecting else { return }
        visibleStyle = style
        retain(around: style)
        let request = generation
        for candidate in Self.neighborhood(around: style) {
            let value = await resource(for: candidate)
            guard !Task.isCancelled, generation == request else { return }
            prepared[candidate] = value
            publish()
        }
    }

    func cancel() {
        selecting = false
        generation = UUID()
        for task in tasks.values { task.cancel() }
        tasks.removeAll(); prepared.removeAll(); artwork = BrewPreparedArtwork()
    }

    private func resource(for style: BrewVisualStyle) async -> BrewPreparedArtwork {
        if let value = prepared[style] { return value }
        if let task = tasks[style] { return await task.value }
        let loader = loader
        let task = Task { await loader.prepare(style) }
        tasks[style] = task
        return await task.value
    }

    private func retain(around style: BrewVisualStyle) {
        generation = UUID()
        let wanted = Set(Self.neighborhood(around: style))
        prepared = prepared.filter { wanted.contains($0.key) }
        for key in Array(tasks.keys) where !wanted.contains(key) { tasks.removeValue(forKey: key)?.cancel() }
    }

    private func publish() {
        var result = BrewPreparedArtwork()
        for value in prepared.values {
            result.paintings.merge(value.paintings) { first, _ in first }
            result.byteCounts.merge(value.byteCounts) { first, _ in first }
        }
        artwork = result
    }
}
