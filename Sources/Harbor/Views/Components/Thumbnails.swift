import SwiftUI
import AppKit
import ImageIO
import DroidKit

/// At most a few pulls at once, so thumbnails never starve real transfers.
actor AsyncLimiter {
    private let limit: Int
    private var count = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(_ limit: Int) { self.limit = limit }

    func acquire() async {
        if count < limit { count += 1; return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty { count -= 1 } else { waiters.removeFirst().resume() }
    }
}

/// Pulls images from the device and downsamples them for the grid. Memory-only cache.
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()
    private let limiter = AsyncLimiter(3)
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Harbor Thumbs")

    init() {
        cache.countLimit = 600
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func cached(_ file: RemoteFile, serial: String) -> NSImage? { cache.object(forKey: key(file, serial)) }

    func thumbnail(_ file: RemoteFile, client: DeviceClient) async -> NSImage? {
        let k = key(file, client.serial)
        if let hit = cache.object(forKey: k) { return hit }
        await limiter.acquire()
        defer { Task { await limiter.release() } }
        guard !Task.isCancelled else { return nil }
        let local = dir.appendingPathComponent(UUID().uuidString + "." + file.fileExtension)
        defer { try? FileManager.default.removeItem(at: local) }
        guard (try? await client.pull(file.path, to: local)) != nil,
              let src = CGImageSourceCreateWithURL(local as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 260,
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(image, forKey: k)
        return image
    }

    private func key(_ f: RemoteFile, _ serial: String) -> NSString {
        "\(serial)|\(f.path)|\(f.modified.timeIntervalSince1970)|\(f.size)" as NSString
    }
}

final class ThumbLoader: ObservableObject {
    @Published var image: NSImage?
    var task: Task<Void, Never>?
}

struct RemoteThumbnail: View {
    var file: RemoteFile
    var client: DeviceClient
    @StateObject private var loader = ThumbLoader()

    var body: some View {
        ZStack {
            if let image = loader.image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                FileIcon(file: file, size: 34)
            }
        }
        .onAppear {
            if let hit = ThumbnailCache.shared.cached(file, serial: client.serial) { loader.image = hit; return }
            loader.task = Task { @MainActor in
                let img = await ThumbnailCache.shared.thumbnail(file, client: client)
                withAnimation(.smooth(duration: 0.3)) { loader.image = img }
            }
        }
        .onDisappear { loader.task?.cancel() }
    }
}
