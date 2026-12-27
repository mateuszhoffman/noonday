import AppKit

/// A video call link found in an event. Hosts are compared exactly, so "zoom.us.evil.com" is never offered as Zoom.
struct MeetingLink: Equatable, Hashable, Sendable {
    var service: String
    var url: URL

    private static let services: [(name: String, host: String, path: String)] = [
        ("Zoom", "zoom.us", "/(j|my|w|wc|s)/"), ("Zoom", "zoomgov.com", "/(j|my|w|s)/"),
        ("Google Meet", "meet.google.com", "/[a-z]"),
        ("Teams", "teams.microsoft.com", "/(l/meetup-join|meet|v2)/"), ("Teams", "teams.live.com", "/meet/"),
        ("Teams", "teams.microsoft.us", "/l/meetup-join/"),
        ("Webex", "webex.com", #"/(meet/|join/|wbxmjs/|webappng/|[^/]+/j\.php)"#), ("Whereby", "whereby.com", "/."),
        ("FaceTime", "facetime.apple.com", "/join"), ("GoTo", "meet.goto.com", "/."), ("GoTo", "gotomeeting.com", "/join"),
        ("Chime", "chime.aws", "/."), ("Slack", "app.slack.com", "/huddle/"), ("Jitsi", "meet.jit.si", "/."),
        ("Discord", "discord.gg", "/."), ("RingCentral", "v.ringcentral.com", "/join/"),
    ]

    /// Looks through the texts in order (URL field, location, notes) and returns the first call link.
    static func find(in texts: [String?]) -> MeetingLink? {
        for text in texts.compactMap({ $0 }) where text.localizedCaseInsensitiveContains("http") {
            let clean = text.replacingOccurrences(of: "&amp;", with: "&")
            let range = NSRange(clean.startIndex..., in: clean)
            let regex = try! NSRegularExpression(pattern: #"https?://[^\s<>"'\]\)]+"#, options: .caseInsensitive)
            for match in regex.matches(in: clean, range: range) {
                guard let r = Range(match.range, in: clean) else { continue }
                let raw = clean[r].trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
                if let url = URL(string: raw), let link = classify(url) { return link }
            }
        }
        return nil
    }

    static func classify(_ url: URL, depth: Int = 0) -> MeetingLink? {
        // Invitations come from strangers. Only web links open, and ".." can't turn a call link into something else.
        guard url.scheme?.lowercased() == "https", let host = url.host()?.lowercased(),
              !url.path(percentEncoded: false).split(separator: "/").contains("..") else { return nil }
        // Outlook and Google wrap links. Unwrap them so the call opens directly.
        if depth < 3, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            let key = host.hasSuffix(".safelinks.protection.outlook.com") ? "url"
                : (host == "www.google.com" && url.path() == "/url") ? "q" : nil
            if let key {
                let inner = parts.queryItems?.first { $0.name == key }?.value
                return inner.flatMap { URL(string: $0) }.flatMap { classify($0, depth: depth + 1) }
            }
        }
        for s in services where host == s.host || host.hasSuffix("." + s.host) {
            if url.path().range(of: "^" + s.path, options: [.regularExpression, .caseInsensitive]) != nil {
                return MeetingLink(service: s.name, url: url)
            }
        }
        return nil
    }

    /// Zoom and Teams links that open the app directly, without a leftover browser tab.
    var appURL: URL? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        switch service {
        case "Teams" where parts.host == "teams.microsoft.com":
            parts.scheme = "msteams"
            return parts.url
        case "Zoom":
            let pieces = url.pathComponents
            guard pieces.count >= 3, pieces[1] == "j", let host = parts.host, pieces[2].allSatisfy(\.isNumber) else { return nil }
            var out = URLComponents()
            out.scheme = "zoommtg"; out.host = host; out.path = "/join"
            out.queryItems = [URLQueryItem(name: "confno", value: pieces[2])]
                + (parts.queryItems ?? []).filter { $0.name == "pwd" }
            return out.url
        default: return nil
        }
    }

    @MainActor func open() {
        if let app = appURL, NSWorkspace.shared.urlForApplication(toOpen: app) != nil {
            NSWorkspace.shared.open(app)
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}
