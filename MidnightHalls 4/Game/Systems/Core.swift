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

enum MoveID: String { case holdBreath, throwBottle, hallPass, taunt, lunge, improvTrap, blindingSpray }

// MARK: - Math helpers
extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat { return (self - other).length() }
    static func -(lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    static func +(lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func *(lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x * rhs, y: lhs.y * rhs) }
    static func /(lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x / rhs, y: lhs.y / rhs) }
    func length() -> CGFloat { sqrt(x*x + y*y) }
    func normalized() -> CGPoint { let l = max(length(), 0.0001); return CGPoint(x: x/l, y: y/l) }
    func dot(_ o: CGPoint) -> CGFloat { x*o.x + y*o.y }
    func angle(to other: CGPoint) -> CGFloat { atan2(other.y - y, other.x - x) }
}

extension CGSize {
    static func +(lhs: CGSize, rhs: CGSize) -> CGSize { CGSize(width: lhs.width + rhs.width, height: lhs.height + rhs.height) }
    static func -(lhs: CGSize, rhs: CGSize) -> CGSize { CGSize(width: lhs.width - rhs.width, height: lhs.height - rhs.height) }
    static func *(lhs: CGSize, rhs: CGFloat) -> CGSize { CGSize(width: lhs.width * rhs, height: lhs.height * rhs) }
    static func /(lhs: CGSize, rhs: CGFloat) -> CGSize { CGSize(width: lhs.width / rhs, height: lhs.height / rhs) }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
    func inset(by amount: CGFloat) -> CGRect { insetBy(dx: amount, dy: amount) }
    func contains(_ point: CGPoint, padding: CGFloat) -> Bool { inset(by: -padding).contains(point) }
}

// MARK: - LOS helpers
func lineOfSight(from: CGPoint, to: CGPoint, blockers: [CGRect]) -> Bool {
    for r in blockers { if r.intersectsLine(from, to) { return false } }
    return true
}
extension CGRect {
    func intersectsLine(_ p1: CGPoint, _ p2: CGPoint) -> Bool {
        let edges = [
            (CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: minY)),
            (CGPoint(x: maxX, y: minY), CGPoint(x: maxX, y: maxY)),
            (CGPoint(x: maxX, y: maxY), CGPoint(x: minX, y: maxY)),
            (CGPoint(x: minX, y: maxY), CGPoint(x: minX, y: minY))
        ]
        for (a, b) in edges { if segmentsIntersect(p1, p2, a, b) { return true } }
        return contains(p1) || contains(p2)
    }
}
func orientation(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> Int {
    let val = (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y)
    if abs(val) < 0.0001 { return 0 }; return (val > 0) ? 1 : 2
}
func onSegment(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> Bool {
    return q.x <= max(p.x, r.x) && q.x >= min(p.x, r.x) &&
           q.y <= max(p.y, r.y) && q.y >= min(p.y, r.y)
}
func segmentsIntersect(_ p1: CGPoint, _ q1: CGPoint, _ p2: CGPoint, _ q2: CGPoint) -> Bool {
    let o1 = orientation(p1, q1, p2), o2 = orientation(p1, q1, q2)
    let o3 = orientation(p2, q2, p1), o4 = orientation(p2, q2, q1)
    if o1 != o2 && o3 != o4 { return true }
    if o1 == 0 && onSegment(p1, p2, q1) { return true }
    if o2 == 0 && onSegment(p2, q2, q1) { return true }
    if o3 == 0 && onSegment(p2, p1, q2) { return true }
    if o4 == 0 && onSegment(p2, q1, q1) { return true }
    return false
}

// MARK: - SK helpers
extension SKSpriteNode {
    func applyHiddenFX() {
        let pulse = SKAction.sequence([
            .fadeAlpha(to: 0.35, duration: 0.25),
            .fadeAlpha(to: 0.55, duration: 0.25)
        ])
        run(.repeatForever(pulse), withKey: "hiddenPulse")
    }
}
