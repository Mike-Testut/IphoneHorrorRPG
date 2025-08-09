import SpriteKit

final class EncounterScene: SKScene {
    var trapCharges: Int = 0
    var sprayCharges: Int = 0
    var playerActor: Actor
    var killerActor: Actor
    let playerMoveIDs: [String]
    let killerMoveIDs: [String]

    let log = SKLabelNode(fontNamed: "Menlo")
    let playerHP = SKLabelNode(fontNamed: "Menlo")
    let killerHP = SKLabelNode(fontNamed: "Menlo")
    let buttons = SKNode()

    enum Phase { case playerTurn, killerTurn, victory, defeat }
    var phase: Phase = .playerTurn

    let moveCatalog: [String: MoveFile] = {
        let arr = Pack.load("moves", as: [MoveFile].self)
        return Dictionary(uniqueKeysWithValues: arr.map { ($0.id, $0) })
    }()

    init(size: CGSize, playerActor: Actor, killerActor: Actor, playerMoveIDs: [String], killerMoveIDs: [String], trapCharges: Int = 0, sprayCharges: Int = 0) {
        self.playerActor = playerActor
        self.killerActor = killerActor
        self.playerMoveIDs = playerMoveIDs
        self.trapCharges = trapCharges
        self.sprayCharges = sprayCharges
        self.killerMoveIDs = killerMoveIDs
        super.init(size: size)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        backgroundColor = .black

        let centerY = size.height * 0.5
        let pNode = SKSpriteNode(color: .white, size: CGSize(width: 40, height: 40))
        pNode.position = CGPoint(x: size.width*0.25, y: centerY)
        addChild(pNode)
        let kNode = SKSpriteNode(color: .red, size: CGSize(width: 44, height: 44))
        kNode.position = CGPoint(x: size.width*0.75, y: centerY)
        addChild(kNode)

        playerHP.fontSize = 14; killerHP.fontSize = 14
        playerHP.position = CGPoint(x: pNode.position.x, y: pNode.position.y + 40)
        killerHP.position = CGPoint(x: kNode.position.x, y: kNode.position.y + 40)
        addChild(playerHP); addChild(killerHP); refreshHP()

        log.fontSize = 12; log.horizontalAlignmentMode = .left
        log.position = CGPoint(x: 20, y: size.height - 40)
        log.numberOfLines = 0; log.preferredMaxLayoutWidth = size.width - 40
        addChild(log)

        buttons.position = CGPoint(x: size.width/2, y: 80)
        addChild(buttons)
        makeButtons()

        post("Footsteps close in… Choose your move.")
        phase = .playerTurn
    }

    func refreshHP() {
        playerHP.text = "You: \(playerActor.hp)/\(playerActor.maxHP)"
        killerHP.text  = "Killer: \(killerActor.hp)/\(killerActor.maxHP)"
    }

    func post(_ s: String) {
        log.text = (log.text ?? "").isEmpty ? s : (log.text! + "\n" + s)
    }

    func makeButtons() {
        // Nuke any previous buttons/wrappers before rebuilding
        buttons.removeAllChildren()

        // Build the move list (include charges if present)
        var allMoves = playerMoveIDs
        if trapCharges > 0 { allMoves.append("improvTrap") }
        if sprayCharges > 0 { allMoves.append("blindingSpray") }

        let spacing: CGFloat = 140
        for (i, id) in allMoves.enumerated() {
            let mf = moveCatalog[id] ?? MoveFile(id: id, name: id, description: "")
            let wrapper = button(title: mf.name) { [weak self] in
                self?.perform(moveID: id)
            }
            wrapper.position = CGPoint(x: CGFloat(i - (allMoves.count - 1)/2) * spacing, y: 0)
            buttons.addChild(wrapper)              // <-- add ONCE here
        }
    }


    func button(title: String, action: @escaping () -> Void) -> SKNode {
        // Visuals live under `content`
        let content = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: 120, height: 36), cornerRadius: 10)
        bg.fillColor = .darkGray
        bg.strokeColor = .white
        bg.name = "btn"

        let label = SKLabelNode(fontNamed: "Menlo")
        label.text = title
        label.fontSize = 12
        label.verticalAlignmentMode = .center
        label.name = "lbl"

        content.addChild(bg)
        content.addChild(label)

        // Wrapper owns `content` and handles taps
        let wrapper = ButtonHandler(node: content, action: action)

        // IMPORTANT: do NOT add `wrapper` to the scene here.
        // The caller (makeButtons) will add it exactly once.
        return wrapper
    }


    func perform(moveID: String) {
        guard phase == .playerTurn else { return }
        var me = playerActor
        var them = killerActor

        let move = MoveID(rawValue: moveID) ?? .holdBreath

        switch move {
        case .holdBreath:
            me.remove(.breathingHard)
            me.apply(.hidden)
            post("You hold your breath. (+Hidden)")

        case .throwBottle:
            post("Bottle shatters. The killer looks away!")
            if Int.random(in: 0...99) < 35 {
                post("…and slips on glass! (*Tripped*)")
                them.apply(.tripped)
            }
            me.apply(.breathingHard)

        case .hallPass:
            post("You dash to cover. (+Breathing Hard)")
            me.apply(.breathingHard)

        case .improvTrap:
            if trapCharges > 0 {
                post("You drop a quick tripwire! (*Trapped*)")
                them.apply(.tripped)
                trapCharges -= 1
            } else { post("No traps left!") }
        case .blindingSpray:
            if sprayCharges > 0 {
                post("You blast a cloud of spray! The killer coughs and misses.")
                // Simulate a miss by setting player Hidden for a turn or applying tripped to killer
                them.apply(.tripped)
                sprayCharges -= 1
            } else { post("No spray left!") }
        default:
            break
        }

        playerActor = me
        killerActor = them
        refreshHP()
        endPlayerTurn()
    }

    func endPlayerTurn() {
        phase = .killerTurn; buttons.alpha = 0.3
        run(.sequence([.wait(forDuration: 0.4)])) { [weak self] in self?.killerAI() }
    }

    func killerAI() {
        if playerActor.statuses.contains(.hidden) {
            post("Killer scans the room, confused."); playerActor.remove(.hidden)
        } else if killerActor.statuses.contains(.tripped) {
            post("Killer stumbles trying to get up. (Lost turn)"); killerActor.remove(.tripped)
        } else {
            let choice = killerMoveIDs.randomElement() ?? "lunge"
            let move = MoveID(rawValue: choice) ?? .lunge
            switch move {
            case .taunt:
                post("Killer taunts you from the dark…")
                if Int.random(in: 0...99) < 30 { post("You panic!"); playerActor.apply(.panicked) }
            case .lunge:
                let hitChance = 70 - playerActor.stats.agility * 3
                let roll = Int.random(in: 0...99)
                if roll < max(25, hitChance) {
                    let dmg = 1 + Int.random(in: 0...1)
                    playerActor.hp = max(0, playerActor.hp - dmg)
                    post("Killer lunges! You take \(dmg).")
                } else { post("You dodge at the last second!") }
            default:
                break
            }
        }
        refreshHP(); checkOutcomeOrContinue()
    }

    func checkOutcomeOrContinue() {
        if !playerActor.alive {
            phase = .defeat; post("You’re down…")
            run(.sequence([.wait(forDuration: 0.8)])) { [weak self] in self?.exit() }
            return
        }
        if killerActor.hp <= 0 {
            phase = .victory; post("You stagger the killer and escape!")
            run(.sequence([.wait(forDuration: 0.8)])) { [weak self] in self?.exit() }
            return
        }
        playerActor.remove(.hidden); playerActor.remove(.panicked)
        phase = .playerTurn; buttons.alpha = 1.0
    }

    func exit() {
        guard let view = view else { return }
        let scene = GameScene(size: size); scene.scaleMode = .resizeFill
        view.presentScene(scene, transition: .doorsCloseVertical(withDuration: 0.4))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard phase == .playerTurn, let t = touches.first else { return }
        let loc = t.location(in: self)
        nodes(at: loc).compactMap { $0.parent as? ButtonHandler }.first?.action()
    }
}

final class ButtonHandler: SKNode {
    let action: ()->Void
    init(node: SKNode, action: @escaping ()->Void) {
        self.action = action
        super.init()
        addChild(node)
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }
}
