//
//  GameScene.swift
//  SlasherRPG
//
//  Created by Michael Testut on 8/9/25.
//

import SpriteKit

final class GameScene: SKScene {
    // Grid
    let tileSize: CGFloat = 32
    let cols = 14
    let rows = 20
    
    // Nodes
    let world = SKNode()
    let player = SKSpriteNode(color: .white, size: CGSize(width: 28, height: 28))
    let killer = SKSpriteNode(color: .red, size: CGSize(width: 28, height: 28))
    var walls: [SKSpriteNode] = []
    var lockers: [SKSpriteNode] = []
    var noisePips: [SKShapeNode] = []
    
    // Systems
    var canMove = true
    var playerHidden = false
    var patrolPoints: [CGPoint] = []
    var killerTargetNoise: SKNode?
    var tick: TimeInterval = 0
    
    // Camera
    let cam = SKCameraNode()
    
    // UI
    let tip = SKLabelNode(fontNamed: "Menlo")
    
    override func didMove(to view: SKView) {
        backgroundColor = .black
        addChild(world)
        createHallwayMap()
        spawnPlayerAndKiller()
        setupCamera()
        setupUI()
    }
    
    func setupUI() {
        camera = cam
        addChild(cam)
        tip.fontSize = 12
        tip.text = "Tap to move. Double-tap to sprint (more noise). Tap locker to hide. Avoid red cone."
        tip.position = CGPoint(x: 0, y: size.height*0.45)
        tip.numberOfLines = 2
        tip.preferredMaxLayoutWidth = size.width - 40
        cam.addChild(tip)
    }
    
    func setupCamera() {
        cam.position = player.position
        let follow = SKAction.follow(CGPath(rect: CGRect(origin: .zero, size: size), transform: nil), asOffset: false, orientToPath: false, speed: 0)
        cam.run(follow) // noop; placeholder to keep camera node active
    }
    
    func createHallwayMap() {
        world.position = CGPoint(x: size.width/2, y: size.height/2)
        // Build a simple corridor with classrooms (= wall gaps) and lockers
        let startX: CGFloat = -CGFloat(cols)/2 * tileSize
        let startY: CGFloat = -CGFloat(rows)/2 * tileSize
        
        func placeWall(_ c: Int, _ r: Int, width: Int = 1, height: Int = 1) {
            for i in 0..<width {
                for j in 0..<height {
                    let node = SKSpriteNode(color: .darkGray, size: CGSize(width: tileSize, height: tileSize))
                    node.position = CGPoint(x: startX + CGFloat(c+i)*tileSize + tileSize/2,
                                            y: startY + CGFloat(r+j)*tileSize + tileSize/2)
                    node.name = "wall"
                    node.zPosition = 1
                    world.addChild(node)
                    walls.append(node)
                }
            }
        }
        
        // Border walls
        placeWall(0, 0, width: cols, height: 1)
        placeWall(0, rows-1, width: cols, height: 1)
        placeWall(0, 0, width: 1, height: rows)
        placeWall(cols-1, 0, width: 1, height: rows)
        
        // Middle walls to form classrooms and doors
        for r in stride(from: 2, to: rows-2, by: 3) {
            placeWall(2, r, width: cols-4, height: 1) // horizontal wall row
            // Door gap
            if let last = walls.last {
                last.color = .clear; last.name = "door" // simple door opening
            }
            // Lockers along hall
            for c in stride(from: 3, to: cols-3, by: 4) {
                let locker = SKSpriteNode(color: .blue, size: CGSize(width: tileSize, height: tileSize))
                locker.position = CGPoint(x: startX + CGFloat(c)*tileSize + tileSize/2,
                                          y: startY + CGFloat(r+1)*tileSize + tileSize/2)
                locker.name = "locker"
                locker.zPosition = 1
                lockers.append(locker)
                world.addChild(locker)
            }
        }
        
        // Patrol points down the hall
        patrolPoints = [
            gridToPoint(2, 2), gridToPoint(cols-3, 2),
            gridToPoint(cols-3, rows-3), gridToPoint(2, rows-3)
        ]
    }
    
    func gridToPoint(_ c: Int, _ r: Int) -> CGPoint {
        let startX: CGFloat = -CGFloat(cols)/2 * tileSize + tileSize/2
        let startY: CGFloat = -CGFloat(rows)/2 * tileSize + tileSize/2
        return CGPoint(x: startX + CGFloat(c)*tileSize, y: startY + CGFloat(r)*tileSize)
    }
    
    func spawnPlayerAndKiller() {
        player.position = gridToPoint(2, 3)
        player.zPosition = 2
        player.name = "player"
        world.addChild(player)
        
        killer.position = gridToPoint(cols-3, rows-4)
        killer.zPosition = 2
        killer.name = "killer"
        world.addChild(killer)
        
        // add the killer's vision cone
        let cone = SKShapeNode(path: {
            let p = CGMutablePath()
            p.move(to: .zero)
            p.addArc(center: .zero, radius: 140, startAngle: -.pi/6, endAngle: .pi/6, clockwise: false)
            p.closeSubpath()
            return p
        }())
        cone.fillColor = .red; cone.alpha = 0.15; cone.zPosition = 0
        cone.name = "cone"
        killer.addChild(cone)
    }
    
    // MARK: - Input
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard canMove, let t = touches.first else { return }
        let loc = t.location(in: world)
        handleTap(to: loc, speedBoost: t.tapCount >= 2)
    }
    
    func handleTap(to target: CGPoint, speedBoost: Bool) {
        // Interact: if tapping a locker near player, toggle hide
        let nearLockers = lockers.filter { $0.position.distance(to: player.position) < 40 }
        if let lk = nearLockers.first, lk.contains(target) {
            playerHidden.toggle()
            player.color = playerHidden ? .gray : .white
            playerHidden ? player.applyHiddenFX() : player.removeAllActions()
            return
        }
        
        // Move (with simple wall avoidance)
        let speed: CGFloat = speedBoost ? 220 : 140
        let noise = speedBoost ? 2 : 1
        move(node: player, to: clampToWalkable(target), speed: speed)
        dropNoisePip(at: player.position, strength: noise)
    }
    
    func clampToWalkable(_ p: CGPoint) -> CGPoint {
        // keep inside bounds and avoid walls by clamping to corridor Y bands
        var dest = p
        let bounds = CGRect(x: -CGFloat(cols)/2 * tileSize + tileSize,
                            y: -CGFloat(rows)/2 * tileSize + tileSize,
                            width: CGFloat(cols-2)*tileSize,
                            height: CGFloat(rows-2)*tileSize)
        dest.x = max(bounds.minX, min(bounds.maxX, dest.x))
        dest.y = max(bounds.minY, min(bounds.maxY, dest.y))
        return dest
    }
    
    func move(node: SKNode, to: CGPoint, speed: CGFloat) {
        node.removeAction(forKey: "move")
        let dist = node.position.distance(to: to)
        let time = TimeInterval(dist / speed)
        node.run(.move(to: to, duration: time), withKey: "move")
    }
    
    func dropNoisePip(at p: CGPoint, strength: Int) {
        let pip = SKShapeNode(circleOfRadius: 6)
        pip.fillColor = .white; pip.alpha = 0.8
        pip.position = p
        pip.zPosition = 0
        pip.name = "noise"
        world.addChild(pip)
        noisePips.append(pip)
        // fade out
        pip.run(.sequence([.wait(forDuration: 2.0 + Double(strength)),
                           .fadeOut(withDuration: 0.5),
                           .removeFromParent()]))
    }
    
    // MARK: - Update loop
    override func update(_ currentTime: TimeInterval) {
        cam.position = player.position
        tick += fixedDelta
        if tick >= 0.15 { tick = 0; stepAI() }
        checkDetection()
    }
    
    var fixedDelta: TimeInterval { 1.0/60.0 }
    
    func stepAI() {
        // Killer investigates nearest noise, otherwise patrols
        if killerTargetNoise == nil || killerTargetNoise?.parent == nil {
            killerTargetNoise = noisePips.min(by: { a, b in
                a.position.distance(to: killer.position) < b.position.distance(to: killer.position)
            })
        }
        
        let target = killerTargetNoise?.position ?? nextPatrolPoint()
        move(node: killer, to: target, speed: 120)
        
        // rotate killer + cone toward movement direction
        let dir = (target - killer.position).normalized()
        killer.zRotation = atan2(dir.y, dir.x)
        
        // clear consumed noise
        if let n = killerTargetNoise, killer.position.distance(to: n.position) < 16 {
            n.removeFromParent()
            killerTargetNoise = nil
        }
    }
    
    var patrolIndex = 0
    func nextPatrolPoint() -> CGPoint {
        let p = patrolPoints[patrolIndex]
        if killer.position.distance(to: p) < 10 {
            patrolIndex = (patrolIndex + 1) % patrolPoints.count
        }
        return patrolPoints[patrolIndex]
    }
    
    func checkDetection() {
        guard !playerHidden else { return }
        // compute simple LOS with wall rects
        let blockerRects = walls.map { $0.calculateAccumulatedFrame() }
        // cone check
        let dir = CGPoint(x: cos(killer.zRotation), y: sin(killer.zRotation))
        let toPlayer = (player.position - killer.position)
        let inFront = dir.dot(toPlayer.normalized()) > cos(.pi/6)
        let withinRadius = toPlayer.length() < 140
        let hasLOS = lineOfSight(from: killer.position, to: player.position, blockers: blockerRects)
        if inFront && withinRadius && hasLOS {
            // DETECTED: transition to encounter
            run(.sequence([.wait(forDuration: 0.1)])) { [weak self] in
                self?.enterEncounter()
            }
        }
    }
    
    func enterEncounter() {
        guard let view = view else { return }
        let survivor = Actor(id: "p1", name: "Senior", isPlayer: true, hp: 8, maxHP: 8,
                             stats: Stats(nerve: 6, agility: 6, wits: 5, grit: 8))
        let slasher = Actor(id: "k1", name: "Homecoming Killer", isPlayer: false, hp: 10, maxHP: 10,
                            stats: Stats(nerve: 8, agility: 5, wits: 3, grit: 10))
        let enc = EncounterScene(size: size, playerActor: survivor, killerActor: slasher)
        enc.scaleMode = .resizeFill
        view.presentScene(enc, transition: .doorsOpenVertical(withDuration: 0.35))
    }
}

// MARK: - Little vector helpers
extension CGPoint {
    func distance(to: CGPoint) -> CGFloat { (self - to).length() }
    static func -(lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    static func +(lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func *(lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x * rhs, y: lhs.y * rhs) }
    func length() -> CGFloat { sqrt(x*x + y*y) }
    func normalized() -> CGPoint { let l = max(length(), 0.0001); return CGPoint(x: x/l, y: y/l) }
    func dot(_ o: CGPoint) -> CGFloat { x*o.x + y*o.y }
}

extension SKSpriteNode {
    func applyHiddenFX() {
        let pulse = SKAction.sequence([.fadeAlpha(to: 0.35, duration: 0.25),
                                       .fadeAlpha(to: 0.55, duration: 0.25)])
        run(.repeatForever(pulse), withKey: "hiddenPulse")
    }
}
