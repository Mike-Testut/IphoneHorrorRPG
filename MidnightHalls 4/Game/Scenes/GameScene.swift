import SpriteKit

final class GameScene: SKScene {
    // Data / tilemap
    private var map: MapFile!
    private var tileSet: SKTileSet!
    private var tileMap: SKTileMapNode!

    // World & actors
    private let world = SKNode()
    private let player = SKSpriteNode(color: .white, size: CGSize(width: 28, height: 28))
    private let killer = SKSpriteNode(color: .red, size: CGSize(width: 28, height: 28))

    // Geometry / gameplay
    private var walls: [CGRect] = []
    private var lockers: [SKSpriteNode] = []
    private var encounters: [CGRect] = []
    private var noisePips: [SKShapeNode] = []
    private var playerHidden = false
    private var canMove = true
    private var isTransitioningToEncounter = false

    // AI
    private var patrolPoints: [CGPoint] = []
    private var killerTargetNoise: SKNode?
    private var patrolIndex = 0
    private var tick: TimeInterval = 0

    // Camera / UI
    private let cam = SKCameraNode()
    private let tip = SKLabelNode(fontNamed: "Menlo")

    // Threat system & overlays
    private let threat = ThreatClock(stepDuration: 20)
    private var lastUpdateTime: TimeInterval = 0
    private var darkness = SKSpriteNode(color: .black, size: .zero)
    private var killerBaseSpeed: CGFloat = 120

    // Pickup charges that feed encounter moves
    private var trapCharges = 0
    private var sprayCharges = 0

    // MARK: - Scene lifecycle

    override func didMove(to view: SKView) {
        backgroundColor = .black
        addChild(world)

        // Load data (if your JSON lives under DataPack/maps/, see note below)
        map = Pack.load("map_school", as: MapFile.self)

        tileSet = TilesetFactory.makeTileSet(textureName: map.tileset.image,
                                             columns: map.tileset.columns,
                                             rows: map.tileset.rows,
                                             tileSize: map.tileSize)
        buildTileMap()
        spawnActors()
        setupCameraUI()
    }

    // MARK: - Build world

    private func buildTileMap() {
        tileMap = SKTileMapNode(tileSet: tileSet,
                                columns: map.cols,
                                rows: map.rows,
                                tileSize: CGSize(width: map.tileSize, height: map.tileSize))
        tileMap.position = .zero   // center on world origin
        world.addChild(tileMap)

        for layer in map.layers {
            if let data = layer.data {
                // Paint tiles (single tile map; last painted wins visually)
                for r in 0..<map.rows {
                    for c in 0..<map.cols {
                        let idx = data[r * map.cols + c]
                        if idx >= 0 && idx < tileSet.tileGroups.count {
                            tileMap.setTileGroup(tileSet.tileGroups[idx], forColumn: c, row: r)
                        }
                    }
                }

                // Collisions
                if layer.collidable == true {
                    let ts = CGFloat(map.tileSize)
                    for r in 0..<map.rows {
                        for c in 0..<map.cols {
                            let idx = data[r * map.cols + c]
                            if idx >= 0 {
                                let p = pointForGrid(c, r)
                                let rect = CGRect(x: p.x - ts/2, y: p.y - ts/2, width: ts, height: ts)
                                walls.append(rect)
                            }
                        }
                    }
                }
            }

            // Objects
            if let objs = layer.objects {
                for o in objs {
                    let p = pointForGrid(o.c, o.r)
                    switch o.type {
                    case "locker":
                        let n = SKSpriteNode(color: .blue, size: CGSize(width: map.tileSize, height: map.tileSize))
                        n.position = p; n.name = "locker"; n.zPosition = 1
                        world.addChild(n)
                        lockers.append(n)
                        walls.append(n.calculateAccumulatedFrame()) // blocks LOS too

                    case "encounter":
                        let rect = CGRect(x: p.x - 12, y: p.y - 12, width: 24, height: 24)
                        encounters.append(rect)
                        #if DEBUG
                        let marker = SKShapeNode(rectOf: CGSize(width: 18, height: 18), cornerRadius: 3)
                        marker.strokeColor = .gray; marker.alpha = 0.2; marker.position = p; marker.zPosition = 0
                        world.addChild(marker)
                        #endif

                    case "trap_pickup":
                        let n = SKSpriteNode(color: .green, size: CGSize(width: map.tileSize, height: map.tileSize))
                        n.position = p; n.name = "trap_pickup"; n.zPosition = 1
                        world.addChild(n)

                    case "spray_pickup":
                        let n = SKSpriteNode(color: .cyan, size: CGSize(width: map.tileSize, height: map.tileSize))
                        n.position = p; n.name = "spray_pickup"; n.zPosition = 1
                        world.addChild(n)

                    default:
                        break
                    }
                }
            }
        }

        // Patrol loop around the outer ring
        patrolPoints = [
            pointForGrid(2, 2),
            pointForGrid(map.cols - 3, 2),
            pointForGrid(map.cols - 3, map.rows - 3),
            pointForGrid(2, map.rows - 3)
        ]
    }

    private func spawnActors() {
        player.position = pointForGrid(2, 3)
        player.zPosition = 2
        world.addChild(player)

        killer.position = pointForGrid(map.cols - 3, map.rows - 4)
        killer.zPosition = 2
        world.addChild(killer)

        // Vision cone
        let cone = SKShapeNode(path: {
            let p = CGMutablePath()
            p.move(to: .zero)
            p.addArc(center: .zero, radius: 140, startAngle: -.pi/6, endAngle: .pi/6, clockwise: false)
            p.closeSubpath()
            return p
        }())
        cone.fillColor = .red
        cone.alpha = 0.15
        cone.zPosition = 0
        cone.name = "cone"
        killer.addChild(cone)
    }

    private func setupCameraUI() {
        camera = cam
        addChild(cam)
        cam.position = player.position

        tip.fontSize = 12
        tip.position = CGPoint(x: 0, y: size.height * 0.45)
        tip.numberOfLines = 2
        tip.preferredMaxLayoutWidth = size.width - 40
        tip.text = "Tap to move. Double-tap to sprint (noise). Tap locker to hide. Avoid the red cone."
        cam.addChild(tip)

        darkness = SKSpriteNode(color: .black, size: size)
        darkness.alpha = 0.0
        darkness.zPosition = 10
        darkness.isUserInteractionEnabled = false
        addChild(darkness)
    }

    // MARK: - Input

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard canMove, let t = touches.first else { return }
        let loc = t.location(in: world)

        // Locker toggle if the tap hits a nearby locker
        if let near = lockers.first(where: { $0.position.distance(to: player.position) < 40 }),
           near.contains(loc) {
            playerHidden.toggle()
            player.color = playerHidden ? .gray : .white
            if playerHidden {
                player.applyHiddenFX()
            } else {
                player.removeAllActions()
            }
            return
        }

        // Move & make noise
        let speed: CGFloat = (t.tapCount >= 2) ? 220 : 140
        let noise = (t.tapCount >= 2) ? 2 : 1
        move(node: player, to: clampToWalkable(loc), speed: speed)
        dropNoisePip(at: player.position, strength: noise)
    }

    private func clampToWalkable(_ p: CGPoint) -> CGPoint {
        // Keep within map bounds; pathfinding is a later upgrade
        let start = pointForGrid(0, 0)
        var dest = p
        let bounds = CGRect(
            x: start.x,
            y: start.y,
            width: CGFloat(map.cols - 1) * CGFloat(map.tileSize),
            height: CGFloat(map.rows - 1) * CGFloat(map.tileSize)
        ).insetBy(dx: -CGFloat(map.tileSize)/2, dy: -CGFloat(map.tileSize)/2)

        dest.x = max(bounds.minX, min(bounds.maxX, dest.x))
        dest.y = max(bounds.minY, min(bounds.maxY, dest.y))
        return dest
    }

    private func move(node: SKNode, to: CGPoint, speed: CGFloat) {
        node.removeAction(forKey: "move")
        let dist = node.position.distance(to: to)
        let time = TimeInterval(dist / speed)
        node.run(.move(to: to, duration: time), withKey: "move")
    }

    private func dropNoisePip(at p: CGPoint, strength: Int) {
        let pip = SKShapeNode(circleOfRadius: 6)
        pip.fillColor = .white
        pip.alpha = 0.8
        pip.position = p
        pip.zPosition = 0
        world.addChild(pip)
        noisePips.append(pip)
        pip.run(.sequence([
            .wait(forDuration: 2.0 + Double(strength)),
            .fadeOut(withDuration: 0.5),
            .removeFromParent()
        ]))
    }

    // MARK: - Update loop

    override func update(_ currentTime: TimeInterval) {
        if lastUpdateTime == 0 { lastUpdateTime = currentTime }
        let dt = currentTime - lastUpdateTime
        lastUpdateTime = currentTime

        // Threat clock: darken & speed up killer a bit
        if threat.update(delta: dt) {
            let newAlpha = min(0.7, darkness.alpha + 0.2)
            darkness.run(.fadeAlpha(to: newAlpha, duration: 0.6))
            killerBaseSpeed += 20
            tip.text = "It gets darker... (Threat \(threat.level))"
        }

        // Keep overlay centered and camera following
        darkness.position = player.position
        cam.position = player.position

        // AI ticks
        tick += dt
        if tick >= 0.15 {
            tick = 0
            stepAI()
        }

        // Checks
        checkDetection()
        checkEncounterPad()
        checkPickups()
    }

    // MARK: - AI & detection

    private func stepAI() {
        // Choose nearest noise pip; else patrol
        if killerTargetNoise == nil || killerTargetNoise?.parent == nil {
            killerTargetNoise = noisePips.min {
                $0.position.distance(to: killer.position) < $1.position.distance(to: killer.position)
            }
        }

        let target = killerTargetNoise?.position ?? nextPatrolPoint()
        move(node: killer, to: target, speed: killerBaseSpeed)

        let dir = (target - killer.position).normalized()
        killer.zRotation = atan2(dir.y, dir.x)

        if let n = killerTargetNoise, killer.position.distance(to: n.position) < 16 {
            n.removeFromParent()
            killerTargetNoise = nil
        }
    }

    private func nextPatrolPoint() -> CGPoint {
        let p = patrolPoints[patrolIndex]
        if killer.position.distance(to: p) < 10 {
            patrolIndex = (patrolIndex + 1) % patrolPoints.count
        }
        return patrolPoints[patrolIndex]
    }

    private func checkDetection() {
        guard !playerHidden, !isTransitioningToEncounter else { return }

        let dir = CGPoint(x: cos(killer.zRotation), y: sin(killer.zRotation))
        let toPlayer = (player.position - killer.position)
        let inFront = dir.dot(toPlayer.normalized()) > cos(.pi/6)
        let within = toPlayer.length() < 140
        let los = lineOfSight(from: killer.position, to: player.position, blockers: walls)

        if inFront && within && los {
            enterEncounter(level: 1)
        }
    }

    private func checkEncounterPad() {
        guard !isTransitioningToEncounter else { return }
        for pad in encounters where pad.contains(player.position) {
            enterEncounter(level: 1)
            return
        }
    }

    private func checkPickups() {
        // Simple proximity check to absorb pickups
        let radius: CGFloat = 20
        for n in world.children {
            guard let name = n.name else { continue }
            if name == "trap_pickup" || name == "spray_pickup" {
                if n.position.distance(to: player.position) <= radius {
                    if name == "trap_pickup" { trapCharges += 1; tip.text = "Picked up a Trap (\(trapCharges))" }
                    if name == "spray_pickup" { sprayCharges += 1; tip.text = "Picked up a Spray (\(sprayCharges))" }
                    n.removeFromParent()
                }
            }
        }
    }

    // MARK: - Encounter transition

    private func enterEncounter(level: Int) {
        // Avoid spamming; but don't freeze the scene if the view isn't ready yet.
        guard !isTransitioningToEncounter else { return }
        isTransitioningToEncounter = true
        canMove = false

        // Tiny visual cue so you know detection fired
        tip.text = "Detected! (loading encounter…)"

        // Build actors from data
        let survivor = Pack.load("actors_player", as: ActorFile.self)
        let slasher  = Pack.load("actors_killer", as: ActorFile.self)

        let p = Actor(id: survivor.id, name: survivor.name, isPlayer: survivor.isPlayer,
                      hp: survivor.hp, maxHP: survivor.maxHP, stats: survivor.stats)
        let k = Actor(id: slasher.id, name: slasher.name, isPlayer: slasher.isPlayer,
                      hp: slasher.hp, maxHP: slasher.maxHP, stats: slasher.stats)

        // Build the encounter scene now
        let next = EncounterScene(
            size: size,
            playerActor: p,
            killerActor: k,
            playerMoveIDs: survivor.moves,
            killerMoveIDs: slasher.moves,
            trapCharges: trapCharges,
            sprayCharges: sprayCharges
        )
        next.scaleMode = .resizeFill

        // Present on the next runloop tick to avoid timing weirdness
        // (sometimes `view` can be temporarily nil or mid-update)
        run(.sequence([.wait(forDuration: 0.01)])) { [weak self] in
            guard let self = self else { return }
            if let skView = self.view {
                skView.isPaused = false // just in case
                skView.presentScene(next, transition: .doorsOpenVertical(withDuration: 0.35))
            } else {
                // If the view wasn't ready, try again next frame instead of freezing
                self.isTransitioningToEncounter = false
                self.run(.wait(forDuration: 0.01)) { [weak self] in
                    self?.enterEncounter(level: level)
                }
            }
        }
    }


    // MARK: - Grid helpers

    private func pointForGrid(_ c: Int, _ r: Int) -> CGPoint {
        let ts = CGFloat(map.tileSize)
        let startX = -CGFloat(map.cols) / 2 * ts + ts / 2
        let startY = -CGFloat(map.rows) / 2 * ts + ts / 2
        return CGPoint(x: startX + CGFloat(c) * ts, y: startY + CGFloat(r) * ts)
    }
}
