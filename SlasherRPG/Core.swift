//
//  Core.swift
//  SlasherRPG
//
//  Created by Michael Testut on 8/9/25.
//

import Foundation

import SpriteKit

// MARK: - Stats / Status / Moves

struct Stats {
    var nerve: Int     // panic resist
    var agility: Int   // dodge/escape
    var wits: Int      // traps & items
    var grit: Int      // HP
}

enum Status: String {
    case quiet, breathingHard, panicked, hidden, tripped, bleeding
}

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

enum MoveID: String { case holdBreath, throwBottle, hallPass, taunt, lunge }

struct Move {
    let id: MoveID
    let name: String
    let description: String
    let execute: (_ user: inout Actor, _ target: inout Actor, _ scene: SKScene) -> String
}

// MARK: - Random + Geometry helpers
extension CGFloat {
    static func rand(_ a: CGFloat, _ b: CGFloat) -> CGFloat { .random(in: a...b) }
}

extension SKNode {
    func flash(_ duration: TimeInterval = 0.15) {
        let a = SKAction.sequence([
            .fadeAlpha(to: 0.3, duration: duration),
            .fadeAlpha(to: 1.0, duration: duration)
        ])
        run(a)
    }
}

func lineOfSight(from: CGPoint, to: CGPoint, blockers: [CGRect]) -> Bool {
    // simple LOS: if the line segment intersects any blocking rect, it's not visible
    for r in blockers {
        if r.intersectsLine(from, to) { return false }
    }
    return true
}

extension CGRect {
    func intersectsLine(_ p1: CGPoint, _ p2: CGPoint) -> Bool {
        // Coarse check using 4 edges
        let edges = [
            (CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: minY)),
            (CGPoint(x: maxX, y: minY), CGPoint(x: maxX, y: maxY)),
            (CGPoint(x: maxX, y: maxY), CGPoint(x: minX, y: maxY)),
            (CGPoint(x: minX, y: maxY), CGPoint(x: minY, y: minY))
        ]
        for (a, b) in edges {
            if segmentsIntersect(p1, p2, a, b) { return true }
        }
        return contains(p1) || contains(p2)
    }
}

// Segment intersection
func orientation(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> Int {
    let val = (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y)
    if abs(val) < 0.0001 { return 0 }
    return (val > 0) ? 1 : 2
}

func onSegment(_ p: CGPoint, _ q: CGPoint, _ r: CGPoint) -> Bool {
    return q.x <= max(p.x, r.x) && q.x >= min(p.x, r.x) &&
           q.y <= max(p.y, r.y) && q.y >= min(p.y, r.y)
}

func segmentsIntersect(_ p1: CGPoint, _ q1: CGPoint, _ p2: CGPoint, _ q2: CGPoint) -> Bool {
    let o1 = orientation(p1, q1, p2)
    let o2 = orientation(p1, q1, q2)
    let o3 = orientation(p2, q2, p1)
    let o4 = orientation(p2, q2, q1)
    if o1 != o2 && o3 != o4 { return true }
    if o1 == 0 && onSegment(p1, p2, q1) { return true }
    if o2 == 0 && onSegment(p1, q2, q1) { return true }
    if o3 == 0 && onSegment(p2, p1, q2) { return true }
    if o4 == 0 && onSegment(p2, q1, q2) { return true }
    return false
}
