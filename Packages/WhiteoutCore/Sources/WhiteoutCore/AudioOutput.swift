import Foundation

/// One audio output of the current route, as far as cue panning cares (R4.9).
public struct AudioOutput: Equatable, Sendable {
    public var isHandsFree: Bool       // Bluetooth hands-free profile: always mono
    public var channelCount: Int?      // nil when iOS does not report channels

    public init(isHandsFree: Bool, channelCount: Int?) {
        self.isHandsFree = isHandsFree; self.channelCount = channelCount
    }

    /// Mono when any output is hands-free, or when every output that reports its channels has
    /// at most one. Outputs that report nothing are assumed stereo, so the normal cues stay.
    public static func isMono(_ outputs: [AudioOutput]) -> Bool {
        if outputs.contains(where: \.isHandsFree) { return true }
        let known = outputs.compactMap(\.channelCount)
        return !known.isEmpty && known.allSatisfy { $0 <= 1 }
    }
}
