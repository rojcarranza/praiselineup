import Foundation

/// Which keys of the pad sound, and how loud (PLS-329). Each key is a layer whose level moves at a steady pace toward its target:
/// a song change sends the new key up from silence and every other key down over the same seconds, so the two cross with no gap.
/// A level becomes a gain on an equal-power curve, so two different keys crossing keep the pad's loudness level.
public struct PadMix: Equatable, Sendable {
    public struct Layer: Equatable, Sendable {
        public var pitchClass: Int
        /// 0 is silent, 1 full.
        public var level: Double
        public var target: Double
        /// How far the level moves a second.
        public var pace: Double

        public init(pitchClass: Int, level: Double, target: Double, pace: Double) {
            self.pitchClass = pitchClass
            self.level = level
            self.target = target
            self.pace = pace
        }

        var gain: Float { Float(sin(level * .pi / 2)) }
    }

    /// The most keys that sound at once: one coming in and two still going out after two quick song changes.
    static let most = 3
    public private(set) var layers: [Layer] = []

    /// The key the pad settles on; nil once it is fading out, or silent.
    var settling: Int? { layers.first { $0.target == 1 }?.pitchClass }
    public var isSilent: Bool { layers.isEmpty }

    /// Brings `pitchClass` up to full from where it is, and every other key down to silence, each over `seconds`. With the most
    /// keys already sounding, the quietest of them stops at once to make room.
    public mutating func fade(to pitchClass: Int, over seconds: TimeInterval) {
        let pace = 1 / max(seconds, 0.001)
        for i in layers.indices {
            layers[i].target = layers[i].pitchClass == pitchClass ? 1 : 0
            layers[i].pace = pace
        }
        guard !layers.contains(where: { $0.pitchClass == pitchClass }) else { return }
        if layers.count >= Self.most, let quietest = layers.indices.min(by: { layers[$0].level < layers[$1].level }) {
            layers.remove(at: quietest)
        }
        layers.append(Layer(pitchClass: pitchClass, level: 0, target: 1, pace: pace))
    }

    /// Every key down to silence over `seconds`.
    mutating func fadeOut(over seconds: TimeInterval) {
        let pace = 1 / max(seconds, 0.001)
        for i in layers.indices {
            layers[i].target = 0
            layers[i].pace = pace
        }
    }

    /// Moves every level `seconds` on toward its target and drops the keys that reached silence.
    public mutating func advance(by seconds: TimeInterval) {
        for i in layers.indices {
            let step = layers[i].pace * max(seconds, 0)
            let level = layers[i].level
            let target = layers[i].target
            layers[i].level = level < target ? min(level + step, target) : max(level - step, target)
        }
        layers.removeAll { $0.target == 0 && $0.level == 0 }
    }
}
