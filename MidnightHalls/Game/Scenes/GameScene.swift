import SpriteKit

final class GameScene: SKScene {
    // MARK: - Map / world
    private var map: MapFile!
    private var tileSet: SKTileSet!
    private var tileMap: SKTileMapNode!
    private let world = SKNode()

    // Actors
    private let player = SKSpriteNode(color: .white, size: CGSize(width: 28, height: 28))
    private let killer = SKSpriteNode(color: .red, size: CGSize(width: 28, height: 28))

    // Colliders / points of interest
    private var walls: [CGRect] = []
    private var lockers: [SKSpriteNode] = []
    private var encounters: [CGRect] = []

    // State
    private var playerHidden = false
    private var canMove = true
    private var isTransitioningToEncounter = false

    // MARK: - AI
    private var patrolPoints: [CGPoint] = []
    private var patrolIndex = 0
    private var tick: TimeInterval = 0

    // Noise “memory” (no stale SKNodes)
    private var lastNoiseHeard: CGPoint?
    private var lastNoiseTime: TimeInterval = -1
    
    // Noise gating
    private var lastNoiseSavedPos: CGPoint?
    private var reactToNoiseAfter: TimeInterval = 0


    // Anti-stuck
    private var lastKillerPos = CGPoint.zero
    private var stuckTimer: TimeInterval = 0

    // MARK: - Camera / tip UI
    private let cam = SKCameraNode()
    private let tipBox = SKCropNode()
    private let tipBg  = SKShapeNode()
    private let tipText = SKLabelNode(fontNamed: "Menlo")
    private let tipHeight: CGFloat = 80
    private let tipPadding: CGFloat = 16

    // MARK: - Threat & timing
    private let threat = ThreatClock(stepDuration: 20)
    private var lastUpdateTime: TimeInterval = 0
    private var gameTime: TimeInterval = 0
    private var darkness = SKSpriteNode(color: .black, size: .zero)
    private var killerBaseSpeed: CGFloat = 120

    // MARK: - Player pickups → encounter moves
    private var trapCharges = 0
    private var sprayCharges = 0

    // MARK: - Scene transition queue
    private var nextSceneToPresent: SKScene? = nil

    // MARK: - Vision / cone (synced with logic)
    private var alertedUntil: TimeInterval = 0
    private let baseFOV: CGFloat = .pi / 3       // 60°
    private let alertedFOV: CGFloat = .pi * 5/9  // ~100°
    private var visionRadius: CGFloat = 160
    private var killerCone: SKShapeNode!

    // MARK: - Debug HUD
    private let debugHUD = SKNode()
    private let debugLabel = SKLabelNode(fontNamed: "Menlo")
    private let debugBG = SKShapeNode()
    private var debugEnabled = true

    // MARK: - Lifecycle
    override func didMove(to view: SKView) {
        backgroundColor = .black
        addChild(world)

        // Load map & tiles
        map = Pack.load("map_school", as: MapFile.self)
        tileSet = TilesetFactory.makeTileSet(textureName: map.tileset.image,
                                             columns: map.tileset.columns,
                                             rows: map.tileset.rows,
                                             tileSize: map.tileSize)

        buildTileMap()
        spawnActors()
        setupCameraUI()
        setupDebugHUD()
        showTip("Tap to move. Double-tap to sprint (noise). Tap a locker to hide. Avoid the red cone.")
    }

    // MARK: - Build world
    private func buildTileMap() {
        tileMap = SKTileMapNode(tileSet: tileSet,
                                columns: map.cols,
                                rows: map.rows,
                                tileSize: CGSize(width: map.tileSize, height: map.tileSize))
        tileMap.position = .zero
        world.addChild(tileMap)

        for layer in map.layers {
            if let data = layer.data {
                for r in 0..<map.rows {
                    for c in 0..<map.cols {
                        let idx = data[r * map.cols + c]
                        if idx >= 0 && idx < tileSet.tileGroups.count {
                            tileMap.setTileGroup(tileSet.tileGroups[idx], forColumn: c, row: r)
                        }
                    }
                }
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
            if let objs = layer.objects {
                for o in objs {
                    let p = pointForGrid(o.c, o.r)
                    switch o.type {
                    case "locker":
                        let n = SKSpriteNode(color: .blue, size: CGSize(width: map.tileSize, height: map.tileSize))
                        n.position = p; n.name = "locker"; n.zPosition = 1
                        world.addChild(n); lockers.append(n)
                        walls.append(n.calculateAccumulatedFrame())
                    case "encounter":
                        let rect = CGRect(x: p.x - 12, y: p.y - 12, width: 24, height: 24)
                        encounters.append(rect)
                    case "trap_pickup":
                        let n = SKSpriteNode(color: .green, size: CGSize(width: map.tileSize, height: map.tileSize))
                        n.position = p; n.name = "trap_pickup"; n.zPosition = 1
                        world.addChild(n)
                    case "spray_pickup":
                        let n = SKSpriteNode(color: .cyan, size: CGSize(width: map.tileSize, height: map.tileSize))
                        n.position = p; n.name = "spray_pickup"; n.zPosition = 1
                        world.addChild(n)
                    default: break
                    }
                }
            }
        }

        patrolPoints = [
            pointForGrid(2, 2),
            pointForGrid(map.cols - 3, 2),
            pointForGrid(map.cols - 3, map.rows - 3),
            pointForGrid(2, map.rows - 3)
        ]
    }

    private func spawnActors() {
        player.position = pointForGrid(2, 3); player.zPosition = 2; world.addChild(player)
        killer.position = pointForGrid(map.cols - 3, map.rows - 4); killer.zPosition = 2; world.addChild(killer)

        // Vision cone node attached to killer (points along +X in local space)
        killerCone = SKShapeNode()
        killerCone.fillColor = .red
        killerCone.alpha = 0.15
        killerCone.zPosition = 0
        killerCone.name = "cone"
        killer.addChild(killerCone)
        updateCone(fov: baseFOV, radius: visionRadius)
    }

    // MARK: - Camera UI
    private func setupCameraUI() {
        camera = cam
        addChild(cam)
        cam.position = player.position

        let width = size.width - 40

        let mask = SKShapeNode(rectOf: CGSize(width: width, height: tipHeight), cornerRadius: 10)
        mask.fillColor = .white
        mask.strokeColor = .clear

        tipBg.path = CGPath(roundedRect: CGRect(x: -width/2, y: -tipHeight/2, width: width, height: tipHeight),
                            cornerWidth: 10, cornerHeight: 10, transform: nil)
        tipBg.fillColor = .black.withAlphaComponent(0.55)
        tipBg.strokeColor = .white.withAlphaComponent(0.25)
        tipBg.zPosition = 100

        tipText.fontSize = 12
        tipText.horizontalAlignmentMode = .left
        tipText.verticalAlignmentMode = .top
        tipText.numberOfLines = 0
        tipText.preferredMaxLayoutWidth = width - tipPadding*2
        tipText.position = CGPoint(x: -width/2 + tipPadding, y: tipHeight/2 - 8)
        tipText.zPosition = 101

        tipBox.maskNode = mask
        tipBox.addChild(tipBg)
        tipBox.addChild(tipText)
        tipBox.zPosition = 100
        tipBox.position = CGPoint(x: 0, y: -size.height * 0.42)
        cam.addChild(tipBox)

        darkness = SKSpriteNode(color: .black, size: size)
        darkness.alpha = 0.0
        darkness.zPosition = 10
        darkness.isUserInteractionEnabled = false
        addChild(darkness)
    }

    private func setupDebugHUD() {
        debugBG.path = CGPath(roundedRect: CGRect(x: -150, y: -40, width: 300, height: 72),
                              cornerWidth: 8, cornerHeight: 8, transform: nil)
        debugBG.fillColor = .black.withAlphaComponent(0.5)
        debugBG.strokeColor = .white.withAlphaComponent(0.2)
        debugBG.zPosition = 200

        debugLabel.fontSize = 10
        debugLabel.verticalAlignmentMode = .center
        debugLabel.numberOfLines = 0
        debugLabel.preferredMaxLayoutWidth = 280
        debugLabel.zPosition = 201

        debugHUD.addChild(debugBG)
        debugHUD.addChild(debugLabel)
        debugHUD.position = CGPoint(x: 0, y: size.height * 0.42)
        cam.addChild(debugHUD)
    }

    private func showTip(_ s: String) { tipText.text = s }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        let width = size.width - 40
        tipText.preferredMaxLayoutWidth = width - tipPadding*2
        tipBg.path = CGPath(roundedRect: CGRect(x: -width/2, y: -tipHeight/2, width: width, height: tipHeight),
                            cornerWidth: 10, cornerHeight: 10, transform: nil)
        if let mask = tipBox.maskNode as? SKShapeNode {
            mask.path = CGPath(roundedRect: CGRect(x: -width/2, y: -tipHeight/2, width: width, height: tipHeight),
                               cornerWidth: 10, cornerHeight: 10, transform: nil)
        }
        tipBox.position = CGPoint(x: 0, y: -size.height * 0.42)
    }

    // MARK: - Input
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard canMove, let t = touches.first else { return }
        let loc = t.location(in: world)

        // Toggle hiding if tapping a nearby locker
        if let near = lockers.first(where: { $0.position.distance(to: player.position) < 40 }),
           near.contains(loc) {
            playerHidden.toggle()
            player.color = playerHidden ? .gray : .white
            if playerHidden { player.applyHiddenFX() } else { player.removeAllActions() }
            return
        }

        let speed: CGFloat = (t.tapCount >= 2) ? 220 : 140
        let noise = (t.tapCount >= 2) ? 2 : 1
        move(node: player, to: clampToWalkable(loc), speed: speed)
        dropNoisePip(at: player.position, strength: noise)
    }

    private func clampToWalkable(_ p: CGPoint) -> CGPoint {
        let ts = CGFloat(map.tileSize)
        let startX = -CGFloat(map.cols)/2 * ts + ts/2
        let startY = -CGFloat(map.rows)/2 * ts + ts/2
        let bounds = CGRect(x: startX, y: startY,
                            width: CGFloat(map.cols - 1) * ts,
                            height: CGFloat(map.rows - 1) * ts)
            .insetBy(dx: -ts/2, dy: -ts/2)
        var dest = p
        dest.x = max(bounds.minX, min(bounds.maxX, dest.x))
        dest.y = max(bounds.minY, min(bounds.maxY, dest.y))
        return dest
    }

    private func move(node: SKNode, to: CGPoint, speed: CGFloat) {
        node.removeAction(forKey: "move")
        let dist = node.position.distance(to: to)
        node.run(.move(to: to, duration: TimeInterval(dist / speed)), withKey: "move")
    }

    private func dropNoisePip(at p: CGPoint, strength: Int) {
        // Visual pip is fine for both walk & sprint
        let pip = SKShapeNode(circleOfRadius: 6)
        pip.fillColor = .white
        pip.alpha = 0.8
        pip.position = p
        pip.zPosition = 0
        world.addChild(pip)
        pip.run(.sequence([.wait(forDuration: 2.0 + Double(strength)),
                           .fadeOut(withDuration: 0.5),
                           .removeFromParent()]))

        // --- NOISE MEMORY: sprint only ---
        guard strength >= 2 else { return }  // <- walking is quiet

        // Only save if far enough from last saved point (prevents jitter)
        let minSeparation: CGFloat = 48
        if let lp = lastNoiseSavedPos, lp.distance(to: p) < minSeparation {
            // too close to last saved noise; ignore
        } else {
            lastNoiseHeard = p
            lastNoiseTime = gameTime
            lastNoiseSavedPos = p

            // Alert window from sprint
            alertedUntil = max(alertedUntil, gameTime + 3.0)

            // Small reaction delay so AI doesn’t snap instantly
            reactToNoiseAfter = gameTime + 0.25
        }
    }


    // MARK: - Update loop
    override func update(_ currentTime: TimeInterval) {
        if lastUpdateTime == 0 { lastUpdateTime = currentTime }
        let dt = currentTime - lastUpdateTime
        lastUpdateTime = currentTime
        gameTime += dt

        // Threat ramp
        if threat.update(delta: dt) {
            darkness.run(.fadeAlpha(to: min(0.7, darkness.alpha + 0.2), duration: 0.6))
            killerBaseSpeed += 20
            showTip("It gets darker... (Threat \(threat.level))")
        }

        // Follow player with camera and overlay
        darkness.position = player.position
        cam.position = player.position

        // AI tick
        tick += dt
        if tick >= 0.15 { tick = 0; stepAI() }

        // Detection & interactions
        checkDetection()
        checkEncounterPad()
        checkPickups()

        // Sync cone visuals with logic
        let alerted = (gameTime < alertedUntil)
        let activeFOV = alerted ? alertedFOV : baseFOV
        let activeRadius: CGFloat = alerted ? (visionRadius + 40) : visionRadius
        updateCone(fov: activeFOV, radius: activeRadius)

        // Debug HUD
        if debugEnabled {
            let dist = Int((player.position - killer.position).length())
            let fovDeg = Int(activeFOV * 180.0 / .pi)
            let tgt: String = alerted
                ? "PLAYER"
                : ((lastNoiseHeard != nil && (gameTime - lastNoiseTime < 2.5)) ? "NOISE" : "PATROL")
            let losOK = lineOfSight(from: killer.position, to: player.position, blockers: walls)
            debugLabel.text = "dist: \(dist)  alerted: \(alerted ? "YES" : "no")\nFOV: \(fovDeg)°  target: \(tgt)\nLOS: \(losOK ? "YES" : "no")"
        } else {
            debugHUD.isHidden = true
        }
    }

    override func didFinishUpdate() {
        if let next = nextSceneToPresent, let v = view {
            nextSceneToPresent = nil
            v.isPaused = false
            v.presentScene(next, transition: .doorsOpenVertical(withDuration: 0.35))
        }
    }

    // MARK: - AI
    private func stepAI() {
        let alerted = (gameTime < alertedUntil)
        let noiseFresh = (lastNoiseHeard != nil)
                         && (gameTime - lastNoiseTime < 1.6)   // shorter TTL
                         && (gameTime >= reactToNoiseAfter)    // don’t react instantly


        var target: CGPoint
        if alerted {
            // Alerted: chase player, ignore stale noise
            target = player.position
        } else if noiseFresh, let heard = lastNoiseHeard {
            target = heard
        } else {
            lastNoiseHeard = nil
            target = nextPatrolPoint()
        }

        // Move + face target
        move(node: killer, to: target, speed: killerBaseSpeed)
        let dir = (target - killer.position).normalized()
        killer.zRotation = atan2(dir.y, dir.x)

        // Clear noise when reached or expired
        if let heard = lastNoiseHeard {
            if killer.position.distance(to: heard) < 12 || (gameTime - lastNoiseTime) >= 2.5 {
                lastNoiseHeard = nil
            }
        }

        // Encounter snaps
        let d = killer.position.distance(to: player.position)
        if alerted && d < 56 { enterEncounter(level: 1); return }
        if alerted && d < visionRadius + 40 &&
           lineOfSight(from: killer.position, to: player.position, blockers: walls) {
            enterEncounter(level: 1); return
        }

        // Anti-stuck: if killer barely moves for ~1.2s, replan
        let moved = killer.position.distance(to: lastKillerPos)
        if moved < 4 {
            stuckTimer += 0.15
            if stuckTimer > 1.2 {
                if d < 64 { enterEncounter(level: 1); return }
                lastNoiseHeard = nil
                patrolIndex = (patrolIndex + 1) % max(1, patrolPoints.count)
                stuckTimer = 0
            }
        } else {
            stuckTimer = 0
            lastKillerPos = killer.position
        }
    }

    private func nextPatrolPoint() -> CGPoint {
        let p = patrolPoints[patrolIndex]
        if killer.position.distance(to: p) < 10 {
            patrolIndex = (patrolIndex + 1) % patrolPoints.count
        }
        return patrolPoints[patrolIndex]
    }

    // MARK: - Detection & pickups
    private func checkDetection() {
        guard !playerHidden, !isTransitioningToEncounter else { return }

        let toPlayer = (player.position - killer.position)
        let distance = toPlayer.length()

        let alerted = (gameTime < alertedUntil)
        let fov = alerted ? alertedFOV : baseFOV
        let effectiveRadius: CGFloat = alerted ? (visionRadius + 40) : visionRadius

        // Big proximity snap while alerted
        if distance < (alerted ? 56 : 28) { enterEncounter(level: 1); return }

        let forward = CGPoint(x: cos(killer.zRotation), y: sin(killer.zRotation))
        let inFront = forward.dot(toPlayer.normalized()) > cos(fov / 2)
        let within = distance < effectiveRadius
        let losOK = alerted ? true : lineOfSight(from: killer.position, to: player.position, blockers: walls)

        if inFront && within && losOK { enterEncounter(level: 1) }
    }

    private func checkEncounterPad() {
        guard !isTransitioningToEncounter else { return }
        for pad in encounters where pad.contains(player.position) {
            enterEncounter(level: 1); return
        }
    }

    private func checkPickups() {
        let radius: CGFloat = 20
        for n in world.children {
            guard let name = n.name else { continue }
            if name == "trap_pickup" || name == "spray_pickup" {
                if n.position.distance(to: player.position) <= radius {
                    if name == "trap_pickup" { trapCharges += 1; showTip("Picked up a Trap (\(trapCharges))") }
                    if name == "spray_pickup" { sprayCharges += 1; showTip("Picked up a Spray (\(sprayCharges))") }
                    n.removeFromParent()
                }
            }
        }
    }

    // MARK: - Encounter transition
    private func enterEncounter(level: Int) {
        guard !isTransitioningToEncounter else { return }
        isTransitioningToEncounter = true
        canMove = false

        player.removeAllActions()
        killer.removeAllActions()
        showTip("Detected…")

        // Build actors from data
        let survivor = Pack.load("actors_player", as: ActorFile.self)
        let slasher  = Pack.load("actors_killer", as: ActorFile.self)
        let p = Actor(id: survivor.id, name: survivor.name, isPlayer: survivor.isPlayer,
                      hp: survivor.hp, maxHP: survivor.maxHP, stats: survivor.stats)
        let k = Actor(id: slasher.id, name: slasher.name, isPlayer: slasher.isPlayer,
                      hp: slasher.hp, maxHP: slasher.maxHP, stats: slasher.stats)

        let enc = EncounterScene(size: size,
                                 playerActor: p, killerActor: k,
                                 playerMoveIDs: survivor.moves, killerMoveIDs: slasher.moves,
                                 trapCharges: trapCharges, sprayCharges: sprayCharges)
        enc.scaleMode = .resizeFill

        // Queue present; didFinishUpdate() will present on next frame
        nextSceneToPresent = enc

        // Watchdog: if present fails, unlock so detection can re-trigger
        run(.wait(forDuration: 0.35)) { [weak self] in
            guard let self = self, self.nextSceneToPresent != nil else { return }
            self.nextSceneToPresent = nil
            self.isTransitioningToEncounter = false
            self.canMove = true
            self.showTip("Retrying encounter trigger…")
        }
    }

    // MARK: - Vision cone helper
    private func updateCone(fov: CGFloat, radius: CGFloat) {
        guard killerCone != nil else { return }
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addArc(center: .zero, radius: radius, startAngle: -fov/2, endAngle: fov/2, clockwise: false)
        p.closeSubpath()
        killerCone.path = p
    }

    // MARK: - Grid helpers
    private func pointForGrid(_ c: Int, _ r: Int) -> CGPoint {
        let ts = CGFloat(map.tileSize)
        let startX = -CGFloat(map.cols)/2 * ts + ts/2
        let startY = -CGFloat(map.rows)/2 * ts + ts/2
        return CGPoint(x: startX + CGFloat(c) * ts, y: startY + CGFloat(r) * ts)
    }
}

