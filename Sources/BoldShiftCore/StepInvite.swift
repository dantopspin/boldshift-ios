import Foundation

/// "Do this one with me": a link that names one exercise and nothing about the person who sent it.
public struct StepInvite: Equatable, Sendable {
    public let stepID: Int
    public init(stepID: Int) { self.stepID = stepID }

    /// `boldshift://with?step=12`, or the same on the web address once there is one.
    public init?(url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              url.scheme == "boldshift" ? url.host == "with" : url.scheme == "https" && url.path == "/with",
              let value = parts.queryItems?.first(where: { $0.name == "step" })?.value,
              let id = Int(value), id > 0 else { return nil }
        stepID = id
    }

    /// The link to send. Without a web address there's none: a message can't open `boldshift://`.
    public func url(on site: URL?) -> URL? {
        guard let site, var parts = URLComponents(url: site, resolvingAgainstBaseURL: false) else { return nil }
        parts.path = "/with"
        parts.queryItems = [URLQueryItem(name: "step", value: String(stepID))]
        return parts.url
    }
}

extension Curriculum {
    /// Whether a friend can do the same one. The steps for an interview or a talk belong to that person's day.
    public func canInvite(to step: Challenge) -> Bool { shared(StepInvite(stepID: step.id)) != nil }

    /// The exercise an invitation names, when this version of the app has it.
    public func shared(_ invite: StepInvite) -> Challenge? {
        guard eventsByID[invite.stepID] == nil else { return nil }
        return Path.allCases.lazy.compactMap { exercise(path: $0, id: invite.stepID) }.first
    }
}
