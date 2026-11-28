import SwiftUI
import AppKit
import DroidKit

/// A sequential queue of uploads, downloads and installs with live progress.
@MainActor
final class TransferCenter: ObservableObject {
    enum Kind {
        case upload, download, install
        var symbol: String {
            switch self {
            case .upload: "arrow.up"
            case .download: "arrow.down"
            case .install: "shippingbox.fill"
            }
        }
        var tint: Color {
            switch self {
            case .upload: .blue
            case .download: .mint
            case .install: .orange
            }
        }
    }

    enum Status: Equatable {
        case queued, running, done, failed(String), cancelled
        var isFinished: Bool { self == .done || self == .cancelled || { if case .failed = self { true } else { false } }() }
    }

    struct Item: Identifiable {
        let id = UUID()
        let kind: Kind
        let title: String
        var detail: String
        var status: Status = .queued
        var done: Int64 = 0
        var total: Int64 = 0
        var speed: Double = 0
        var resultURL: URL?

        var fraction: Double? { total > 0 ? min(1, Double(done) / Double(total)) : nil }
    }

    typealias Job = @MainActor (TransferHandle) async throws -> Void

    @Published private(set) var items: [Item] = []
    @Published var expanded = false
    private var queue: [(UUID, Job)] = []
    private var current: (id: UUID, task: Task<Void, Never>)?

    var active: [Item] { items.filter { !$0.status.isFinished } }
    var failedCount: Int { items.filter { if case .failed = $0.status { true } else { false } }.count }

    /// Weighted progress over everything still active (nil when nothing reports a size).
    var overallFraction: Double? {
        let sized = active.filter { $0.total > 0 }
        guard !sized.isEmpty else { return nil }
        let total = sized.reduce(Int64(0)) { $0 + $1.total }
        let done = sized.reduce(Int64(0)) { $0 + min($1.done, $1.total) }
        return total > 0 ? Double(done) / Double(total) : nil
    }

    @discardableResult
    func enqueue(_ kind: Kind, title: String, detail: String, total: Int64 = 0, job: @escaping Job) -> UUID {
        var item = Item(kind: kind, title: title, detail: detail)
        item.total = total
        withAnimation(.spring(duration: 0.4, bounce: 0.25)) { items.append(item) }
        queue.append((item.id, job))
        pump()
        return item.id
    }

    private func pump() {
        guard current == nil, !queue.isEmpty else { return }
        let (id, job) = queue.removeFirst()
        update(id) { $0.status = .running }
        let handle = TransferHandle(center: self, id: id)
        let task = Task { [weak self] in
            do {
                try await job(handle)
                self?.finish(id, .done)
            } catch {
                self?.finish(id, (error is CancellationError || Task.isCancelled) ? .cancelled : .failed(error.localizedDescription))
            }
        }
        current = (id, task)
    }

    private func finish(_ id: UUID, _ status: Status) {
        withAnimation(.smooth(duration: 0.3)) {
            update(id) {
                $0.status = status
                $0.speed = 0
                if status == .done, $0.total > 0 { $0.done = $0.total }
            }
        }
        current = nil
        pump()
        if active.isEmpty, failedCount == 0 {
            Task {
                try? await Task.sleep(for: .seconds(6))
                if self.active.isEmpty, self.failedCount == 0, !self.expanded { self.clearFinished() }
            }
        }
    }

    func update(_ id: UUID, _ change: (inout Item) -> Void) {
        if let i = items.firstIndex(where: { $0.id == id }) { change(&items[i]) }
    }

    func cancel(_ id: UUID) {
        if current?.id == id {
            current?.task.cancel()
        } else if let qi = queue.firstIndex(where: { $0.0 == id }) {
            queue.remove(at: qi)
            update(id) { $0.status = .cancelled }
        }
    }

    func cancelAll() {
        for (id, _) in queue { update(id) { $0.status = .cancelled } }
        queue.removeAll()
        current?.task.cancel()
    }

    func clearFinished() {
        withAnimation(.smooth(duration: 0.3)) {
            items.removeAll { $0.status.isFinished }
            if items.isEmpty { expanded = false }
        }
    }

    func reveal(_ item: Item) {
        guard let url = item.resultURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

/// What a running job uses to report back.
@MainActor
struct TransferHandle {
    let center: TransferCenter
    let id: UUID

    func setTotal(_ total: Int64) { center.update(id) { $0.total = total } }
    func setDetail(_ detail: String) { center.update(id) { $0.detail = detail } }
    func setResult(_ url: URL) { center.update(id) { $0.resultURL = url } }

    /// Polls `probe` for the bytes transferred so far until the returned task is cancelled.
    func track(_ probe: @escaping @Sendable () async -> Int64?) -> Task<Void, Never> {
        Task { @MainActor in
            var lastTime = Date()
            var lastBytes: Int64 = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled, let bytes = await probe() else { continue }
                let now = Date()
                let dt = now.timeIntervalSince(lastTime)
                let instant = dt > 0 ? Double(max(0, bytes - lastBytes)) / dt : 0
                center.update(id) {
                    $0.done = bytes
                    $0.speed = $0.speed == 0 ? instant : $0.speed * 0.6 + instant * 0.4
                }
                lastTime = now
                lastBytes = bytes
            }
        }
    }
}
