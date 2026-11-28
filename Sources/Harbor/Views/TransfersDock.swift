import SwiftUI
import DroidKit

/// Floating capsule in the corner summarising transfers; expands into a list.
struct TransfersDock: View {
    @ObservedObject var center: TransferCenter

    var body: some View {
        if !center.items.isEmpty {
            VStack(alignment: .trailing, spacing: 10) {
                if center.expanded {
                    list
                        .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.95, anchor: .bottomTrailing)))
                }
                pill
            }
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    private var pill: some View {
        Button {
            withAnimation(.spring(duration: 0.4, bounce: 0.25)) { center.expanded.toggle() }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(.primary.opacity(0.15), lineWidth: 3)
                    if let f = center.overallFraction {
                        Circle().trim(from: 0, to: f)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.smooth(duration: 0.4), value: f)
                    }
                    Image(systemName: summarySymbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(summaryTint)
                }
                .frame(width: 22, height: 22)
                Text(summary)
                    .font(.system(size: 12.5, weight: .semibold))
                    .contentTransition(.numericText())
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .bold))
                    .rotationEffect(.degrees(center.expanded ? 180 : 0))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var summary: String {
        let active = center.active
        if !active.isEmpty {
            let pct = center.overallFraction.map { " · \(Int($0 * 100))%" } ?? ""
            return active.count == 1 ? "\(verb(active[0].kind))\(pct)" : "\(active.count) transfers\(pct)"
        }
        if center.failedCount > 0 { return center.failedCount == 1 ? "1 transfer failed" : "\(center.failedCount) failed" }
        return "All done"
    }

    private func verb(_ k: TransferCenter.Kind) -> String {
        switch k {
        case .upload: "Uploading"
        case .download: "Downloading"
        case .install: "Installing"
        }
    }

    private var summarySymbol: String {
        if !center.active.isEmpty { return center.active[0].kind.symbol }
        return center.failedCount > 0 ? "exclamationmark" : "checkmark"
    }

    private var summaryTint: Color {
        if !center.active.isEmpty { return .accentColor }
        return center.failedCount > 0 ? .orange : .green
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Transfers").font(.headline)
                Spacer()
                if !center.active.isEmpty {
                    Button("Cancel All") { center.cancelAll() }.buttonStyle(.plain).foregroundStyle(.red)
                }
                Button("Clear") { center.clearFinished() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .disabled(center.items.allSatisfy { !$0.status.isFinished })
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(center.items.reversed()) { item in
                        TransferRow(item: item, center: center)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
            .frame(maxHeight: 340)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 380)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}

private struct TransferRow: View {
    var item: TransferCenter.Item
    var center: TransferCenter

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.kind.symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(item.kind.tint.gradient, in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if item.status == .running {
                    if let f = item.fraction {
                        ProgressView(value: f).progressViewStyle(.linear).tint(item.kind.tint)
                    } else {
                        ProgressView().progressViewStyle(.linear).tint(item.kind.tint)
                    }
                }
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(statusColor)
                    .lineLimit(2)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            if item.status == .running || item.status == .queued {
                Button { center.cancel(item.id) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Cancel")
            } else if item.status == .done, item.resultURL != nil {
                Button { center.reveal(item) } label: { Image(systemName: "magnifyingglass.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .help("Show in Finder")
            }
        }
        .font(.system(size: 15))
        .padding(10)
        .background(.primary.opacity(0.04), in: .rect(cornerRadius: 14))
    }

    private var statusText: String {
        switch item.status {
        case .queued: return "Waiting · \(item.detail)"
        case .running:
            if item.total > 0 {
                var s = "\(item.done.bytes) of \(item.total.bytes)"
                if item.speed > 1024 { s += " · \(item.speed.rate)" }
                if item.speed > 1024, item.total > item.done {
                    let eta = Double(item.total - item.done) / item.speed
                    s += " · " + (eta < 60 ? "\(Int(eta))s left" : "\(Int(eta / 60))m left")
                }
                return s
            }
            return item.detail
        case .done: return item.total > 0 ? "\(item.total.bytes) · Done" : "Done"
        case .failed(let message): return message
        case .cancelled: return "Cancelled"
        }
    }

    private var statusColor: Color {
        switch item.status {
        case .failed: .orange
        case .done: .green
        default: .secondary
        }
    }
}
