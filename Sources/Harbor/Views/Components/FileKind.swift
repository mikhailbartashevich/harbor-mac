import SwiftUI
import AppKit
import ImageIO
import DroidKit

struct FileKind {
    let symbol: String
    let color: Color
    let label: String

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "bmp"]

    static func of(_ file: RemoteFile) -> FileKind {
        if file.isDirectory { return FileKind(symbol: "folder.fill", color: Color(red: 0.36, green: 0.66, blue: 1), label: "Folder") }
        switch file.fileExtension {
        case "jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "bmp", "dng", "raw", "svg":
            return FileKind(symbol: "photo.fill", color: .orange, label: "Image")
        case "mp4", "mkv", "mov", "webm", "3gp", "avi", "m4v":
            return FileKind(symbol: "film.fill", color: .pink, label: "Video")
        case "mp3", "m4a", "aac", "flac", "wav", "ogg", "opus", "amr":
            return FileKind(symbol: "music.note", color: .purple, label: "Audio")
        case "apk", "apks", "xapk", "apkm":
            return FileKind(symbol: "shippingbox.fill", color: .green, label: "Android app")
        case "pdf":
            return FileKind(symbol: "doc.richtext.fill", color: .red, label: "PDF")
        case "zip", "rar", "7z", "tar", "gz", "tgz", "xz":
            return FileKind(symbol: "doc.zipper", color: .brown, label: "Archive")
        case "txt", "md", "log", "json", "xml", "csv", "yaml", "yml", "ini", "conf", "prop", "html", "js", "kt", "java", "sh":
            return FileKind(symbol: "doc.text.fill", color: .gray, label: "Text")
        case "doc", "docx", "odt", "pages", "rtf":
            return FileKind(symbol: "doc.fill", color: .blue, label: "Document")
        case "xls", "xlsx", "numbers", "ods":
            return FileKind(symbol: "tablecells.fill", color: .green, label: "Spreadsheet")
        case "ppt", "pptx", "key", "odp":
            return FileKind(symbol: "play.rectangle.fill", color: .orange, label: "Presentation")
        case "":
            return FileKind(symbol: "doc.fill", color: .secondary, label: "File")
        default:
            return FileKind(symbol: "doc.fill", color: .secondary, label: file.fileExtension.uppercased() + " file")
        }
    }

    static func isThumbnailable(_ file: RemoteFile) -> Bool {
        !file.isDirectory && imageExtensions.contains(file.fileExtension) && file.size > 0 && file.size < 30_000_000
    }
}

struct FileIcon: View {
    var file: RemoteFile
    var size: CGFloat

    var body: some View {
        let kind = FileKind.of(file)
        Image(systemName: kind.symbol)
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(kind.color.gradient)
            .frame(width: size * 1.35, height: size * 1.2)
    }
}
