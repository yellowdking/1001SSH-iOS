import Foundation

enum DockerDiffTone: Equatable, Hashable, Sendable {
    case amber
    case cyan
    case emerald
    case neutral
}

struct DockerVersionDiff: Equatable, Hashable, Sendable {
    var label: String = ""
    var detail: String = ""
    var tone: DockerDiffTone = .neutral
}

enum DockerFormat {
    private static let hexIdRegex = try! NSRegularExpression(pattern: "^[0-9a-fA-F]{32,}$")
    private static let isoDatePrefixRegex = try! NSRegularExpression(pattern: "^(\\d{4}-\\d{2}-\\d{2})")
    private static let isoWithFractionFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let utcDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func formatDockerDate(_ raw: String?) -> String {
        let s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.hasPrefix("0001-01-01") else { return "" }
        if let date = isoWithFractionFormatter.date(from: s) ?? isoFormatter.date(from: s) {
            return utcDateFormatter.string(from: date)
        }
        let range = NSRange(s.startIndex..<s.endIndex, in: s)
        if let match = isoDatePrefixRegex.firstMatch(in: s, options: [], range: range),
           let dateRange = Range(match.range(at: 1), in: s) {
            return String(s[dateRange])
        }
        return ""
    }

    static func isRawDockerImageId(_ image: String?) -> Bool {
        let s = (image ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return false }
        if s.lowercased().hasPrefix("sha256:") { return true }
        let range = NSRange(s.startIndex..<s.endIndex, in: s)
        return hexIdRegex.firstMatch(in: s, options: [], range: range) != nil
    }

    static func pickPreferredDockerImage(itemImage: String?, updateImage: String?) -> String {
        let upd = (updateImage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !upd.isEmpty, !isRawDockerImageId(upd) {
            return upd
        }
        return (itemImage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatDockerImageName(_ image: String?) -> String {
        let s = (image ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }
        if s.lowercased().hasPrefix("sha256:") {
            let hex = String(s.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
            return hex.isEmpty ? s : "sha256:\(hex.prefix(12))"
        }
        let range = NSRange(s.startIndex..<s.endIndex, in: s)
        if hexIdRegex.firstMatch(in: s, options: [], range: range) != nil {
            return "sha256:\(s.prefix(12))"
        }
        if let atRange = s.range(of: "@sha256:", options: .caseInsensitive) {
            let base = String(s[..<atRange.lowerBound])
            let lastSlash = base.lastIndex(of: "/")
            let lastColon = base.lastIndex(of: ":")
            if let lastColon, lastSlash == nil || lastColon > lastSlash! {
                return base
            }
            let hex = String(s[atRange.upperBound...])
            return "\(base)@sha256:\(hex.prefix(12))"
        }
        return s
    }

    static func formatDockerVersionDiff(
        imageStale: Bool = false,
        localCreated: String? = nullString,
        remoteCreated: String? = nullString,
        hasUpdate: Bool = false,
        localTagNewer: Bool = false,
        checkError: String? = nil,
        checked: Bool = false
    ) -> DockerVersionDiff {
        let localDate = formatDockerDate(localCreated)
        let remoteDate = formatDockerDate(remoteCreated)

        if hasUpdate {
            let detail: String
            if !localDate.isEmpty, !remoteDate.isEmpty {
                detail = "当前 \(localDate) → 最新 \(remoteDate)"
            } else if !remoteDate.isEmpty {
                detail = "最新 \(remoteDate)"
            } else if !localDate.isEmpty {
                detail = "当前 \(localDate)"
            } else {
                detail = "有新版本"
            }
            return DockerVersionDiff(label: "可更新", detail: detail, tone: .amber)
        }

        if imageStale || localTagNewer {
            let detail: String
            if !localDate.isEmpty, !remoteDate.isEmpty, localDate != remoteDate {
                detail = "当前 \(localDate) → 本地 \(remoteDate)"
            } else if !localDate.isEmpty {
                detail = "当前 \(localDate)"
            } else {
                detail = "本地已有新镜像"
            }
            return DockerVersionDiff(label: "待重建", detail: detail, tone: .cyan)
        }

        if !(checkError ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return DockerVersionDiff(
                label: "未检查",
                detail: localDate.isEmpty ? "" : "当前 \(localDate)",
                tone: .neutral
            )
        }

        if checked {
            let detail: String
            if !remoteDate.isEmpty {
                detail = "最新 \(remoteDate)"
            } else if !localDate.isEmpty {
                detail = "当前 \(localDate)"
            } else {
                detail = ""
            }
            return DockerVersionDiff(label: "最新", detail: detail, tone: .emerald)
        }

        return DockerVersionDiff(
            label: "",
            detail: localDate.isEmpty ? "" : "当前 \(localDate)",
            tone: .neutral
        )
    }

    private static let nullString: String? = nil
}
