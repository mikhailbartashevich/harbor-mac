import SwiftUI
import AppKit
import DroidKit

extension Int64 {
    var bytes: String { ByteCountFormatter.string(fromByteCount: self, countStyle: .file) }
}

extension Double {
    var rate: String { Int64(self).bytes + "/s" }
}
