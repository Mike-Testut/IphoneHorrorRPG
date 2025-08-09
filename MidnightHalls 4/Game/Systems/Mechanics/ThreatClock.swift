import SpriteKit

/// Simple escalating clock: every `stepDuration` seconds, increases level (0...3).
/// Scene can subscribe to adjust lighting, AI speed, and spawn rules.
final class ThreatClock {
    private(set) var level: Int = 0
    let maxLevel: Int = 3
    let stepDuration: TimeInterval
    private var elapsed: TimeInterval = 0

    init(stepDuration: TimeInterval = 20.0) {
        self.stepDuration = stepDuration
    }

    func update(delta: TimeInterval) -> Bool {
        elapsed += delta
        if elapsed >= stepDuration, level < maxLevel {
            elapsed = 0
            level += 1
            return true
        }
        return false
    }

    func reset() {
        level = 0
        elapsed = 0
    }
}