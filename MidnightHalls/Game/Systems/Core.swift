import SpriteKit

// MARK: - Data models
struct Stats: Codable {
    var nerve: Int
    var agility: Int
    var wits: Int
    var grit: Int
}

enum Status: String, Codable { case quiet, breathingHard, panicked, hidden, tripped, bleeding }

struct Actor {
    let id: String
    var name: String
    var isPlayer: Bool
    var hp: Int
    var maxHP: Int
    var stats: Stats
    var statuses: Set<Status> = [.quiet]
    mutating func apply(_ s: Status) { statuses.insert(s) }
    mutating func remove(_ s: Status) { statuses.remove(s) }
    var alive: Bool { hp > 0 }
}

// Moves used across scenes
enum MoveID: String { case holdBreath, throwBottle, hallPass, taunt, lunge, improvTrap, blindingSpray }

// MARK: - CGPoint math helpers
extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat { (self - other).length() }
    static func -(lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    static func +(lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func *(lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x * rhs, y: lhs.y * rhs) }
    static func /(lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x / rhs, y: lhs.y / rhs) }
    func length() -> CGFloat { sqrt(x*x + y*y) }
    func normalized() -> CGPoint { let l = max(length(), 0.0001); return CGPoint(x: x/l, y: y/l) }
    func dot(_ o: CGPoint) -> CGFloat { x*o.x + y*o.y }
}

// MARK: - LOS (robust sampler)
/// True if straight line from `from` to `to` does **not** pass through any `blockers`.
func lineOfSight(from: CGPoint, to: CGPoint, blockers: [CGRect]) -> Bool {
    let dist = from.distance(to: to)
    let steps = max(16, Int(dist / 8)) // sample roughly every 8 pts
    if steps <= 0 { return true }
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps)
        let p = CGPoint(x: from.x + (to.x - from.x) * t,
                        y: from.y + (to.y - from.y) * t)
        // Slightly inflate blockers so grazing still counts as blocked
        for r in blockers {
            if r.insetBy(dx: -0.5, dy: -0.5).contains(p) { return false }
        }
    }
    return true
}

// MARK: - SKSpriteNode helpers
extension SKSpriteNode {
    func applyHiddenFX() {
        let pulse = SKAction.sequence([
            .fadeAlpha(to: 0.35, duration: 0.25),
            .fadeAlpha(to: 0.55, duration: 0.25)
        ])
        run(.repeatForever(pulse), withKey: "hiddenPulse")
    }
}