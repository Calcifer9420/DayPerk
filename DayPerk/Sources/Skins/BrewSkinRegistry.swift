import CryptoKit
import Foundation

final class BrewSkinRegistry: @unchecked Sendable {
    static let shared = BrewSkinRegistry()

    static let bundled: [String: any BrewSkin] = [
        BrewVisualStyle.custom.rawValue: CustomSkin(),
        BrewVisualStyle.cyberpunk.rawValue: CyberpunkSkin(),
        BrewVisualStyle.postImpressionism.rawValue: PostImpressionismSkin(),
        BrewVisualStyle.ink.rawValue: InkSkin(),
        BrewVisualStyle.gothic.rawValue: GothicSkin(),
        BrewVisualStyle.ukiyoe.rawValue: UkiyoeSkin(),
        BrewVisualStyle.anime.rawValue: AnimeSkin(),
        BrewVisualStyle.artDeco.rawValue: ArtDecoSkin(),
        BrewVisualStyle.bauhaus.rawValue: BauhausSkin(),
        BrewVisualStyle.porcelain.rawValue: PorcelainSkin(),
        BrewVisualStyle.western.rawValue: WesternSkin(),
        BrewVisualStyle.cubism.rawValue: CubismSkin(),
        BrewVisualStyle.persian.rawValue: PersianSkin(),
    ]

    private let lock = NSLock()
    private var remote: [String: (manifest: BrewSkinManifest, skin: BrewManifestSkin)] = [:]
    private var order: [String] = []

    var remoteIdentifiers: [String] { lock.withLock { order } }

    func contains(_ id: String) -> Bool {
        Self.bundled[id] != nil || lock.withLock { remote[id] != nil }
    }

    func skin(for id: String) -> any BrewSkin {
        if let skin = Self.bundled[id] { return skin }
        return lock.withLock { remote[id]?.skin } ?? CustomSkin()
    }

    func manifest(for id: String) -> BrewSkinManifest? {
        lock.withLock { remote[id]?.manifest }
    }

    @discardableResult
    func register(_ manifest: BrewSkinManifest, resourcesAt directory: URL) throws -> BrewVisualStyle {
        try manifest.validate()
        guard Self.bundled[manifest.id] == nil else { throw BrewSkinManifestError.reservedIdentifier(manifest.id) }
        var files: [String: URL] = [:]
        for resource in manifest.artwork + manifest.previews {
            let url = directory.appendingPathComponent(resource.file, isDirectory: false)
            guard let data = try? Data(contentsOf: url) else { throw BrewSkinManifestError.missingResource(resource.file) }
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == resource.sha256.lowercased() else { throw BrewSkinManifestError.checksumMismatch(resource.file) }
            files[resource.name] = url
        }
        try BrewArtworkSource.register(files, owner: manifest.id)
        lock.withLock {
            if remote[manifest.id] == nil { order.append(manifest.id) }
            remote[manifest.id] = (manifest, BrewManifestSkin(manifest: manifest))
        }
        return BrewVisualStyle(rawValue: manifest.id)!
    }

    func unregister(_ id: String) {
        lock.withLock {
            remote[id] = nil
            order.removeAll { $0 == id }
        }
        BrewArtworkSource.unregister(owner: id)
    }
}
