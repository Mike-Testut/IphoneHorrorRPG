import SpriteKit

final class EncounterScene: SKScene {
    var playerActor: Actor
    var killerActor: Actor
    let playerMoveIDs: [String]
    let killerMoveIDs: [String]
    var trapCharges: Int = 0
    var sprayCharges: Int = 0

    let playerHP = SKLabelNode(fontNamed: "Menlo")
    let killerHP  = SKLabelNode(fontNamed: "Menlo")
    let buttons   = SKNode()

    let logBox = SKCropNode()
    let logBg  = SKShapeNode()
    let logText = SKLabelNode(fontNamed: "Menlo")
    let logWidthPadding: CGFloat = 20
    let logHeight: CGFloat = 110
    private var logLines: [String] = []

    enum Phase { case playerTurn, killerTurn, victory, defeat }
    var phase: Phase = .playerTurn

    let moveCatalog: [String: MoveFile] = {
        let arr = Pack.load("moves", as: [MoveFile].self)
        return Dictionary(uniqueKeysWithValues: arr.map { ($0.id, $0) })
    }()

    init(size: CGSize, playerActor: Actor, killerActor: Actor,
         playerMoveIDs: [String], killerMoveIDs: [String],
         trapCharges: Int = 0, sprayCharges: Int = 0) {
        self.playerActor = playerActor
        self.killerActor = killerActor
        self.playerMoveIDs = playerMoveIDs
        self.killerMoveIDs = killerMoveIDs
        self.trapCharges = trapCharges
        self.sprayCharges = sprayCharges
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

        let width = size.width - 40
        let maskNode = SKShapeNode(rectOf: CGSize(width: width, height: logHeight), cornerRadius: 10)
        maskNode.fillColor = .white; maskNode.strokeColor = .clear
        logBg.path = CGPath(roundedRect: CGRect(x: -width/2, y: -logHeight/2, width: width, height: logHeight),
                            cornerWidth: 10, cornerHeight: 10, transform: nil)
        logBg.fillColor = .black.withAlphaComponent(0.45)
        logBg.strokeColor = .white.withAlphaComponent(0.25)
        logText.fontSize = 12
        logText.horizontalAlignmentMode = .left
        logText.verticalAlignmentMode = .top
        logText.numberOfLines = 0
        logText.preferredMaxLayoutWidth = width - logWidthPadding*2
        logText.text = ""
        logText.position = CGPoint(x: -width/2 + logWidthPadding, y: logHeight/2 - 8)
        logBox.maskNode = maskNode; logBox.addChild(logBg); logBox.addChild(logText)
        logBox.position = CGPoint(x: size.width/2, y: 140 + logHeight/2)
        addChild(logBox)

        buttons.position = CGPoint(x: size.width/2, y: 80)
        addChild(buttons); makeButtons()

        post("Footsteps drum closer—too close. Choose your move.")
        phase = .playerTurn
    }

    func refreshHP() {
        playerHP.text = "You: \(playerActor.hp)/\(playerActor.maxHP)"
        killerHP.text  = "Killer: \(killerActor.hp)/\(killerActor.maxHP)"
    }
    func post(_ s: String) { logLines.append(s); redrawLog() }
    private func redrawLog() {
        logText.text = logLines.joined(separator: "\n")
        run(.wait(forDuration: 0.0)) { [weak self] in
            guard let self = self else { return }
            while self.logText.frame.height > (self.logHeight - 12) && self.logLines.count > 1 {
                self.logLines.removeFirst()
                self.logText.text = self.logLines.joined(separator: "\n")
            }
        }
    }

    func makeButtons() {
        buttons.removeAllChildren()
        var all = playerMoveIDs
        if trapCharges > 0 { all.append("improvTrap") }
        if sprayCharges > 0 { all.append("blindingSpray") }
        let spacing: CGFloat = 140
        for (i, id) in all.enumerated() {
            let mf = moveCatalog[id] ?? MoveFile(id: id, name: id, description: "")
            let w = button(title: mf.name) { [weak self] in self?.perform(moveID: id) }
            w.position = CGPoint(x: CGFloat(i - (all.count - 1)/2) * spacing, y: 0)
            buttons.addChild(w)
        }
    }
    func button(title: String, action: @escaping () -> Void) -> SKNode {
        let content = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: 120, height: 36), cornerRadius: 10)
        bg.fillColor = .darkGray; bg.strokeColor = .white; bg.name = "btn"
        let label = SKLabelNode(fontNamed: "Menlo")
        label.text = title; label.fontSize = 12; label.verticalAlignmentMode = .center; label.name = "lbl"
        content.addChild(bg); content.addChild(label)
        return ButtonHandler(node: content, action: action)
    }

    func perform(moveID: String) {
        guard phase == .playerTurn else { return }
        var me = playerActor, them = killerActor
        let move = MoveID(rawValue: moveID) ?? .holdBreath
        switch move {
        case .holdBreath:
            me.remove(.breathingHard); me.apply(.hidden)
            post("You clamp down on your breathing, pressing into the shadows until even your heartbeat seems to hush. (+Hidden)")
        case .throwBottle:
            post("You hurl the bottle; it detonates in a spray of glittering shards. The killer’s head snaps toward the crash, attention torn away!")
            if Int.random(in: 0...99) < 35 { post("…his boot skates over the glass, balance gone—he pitches forward with a snarl. (*Tripped*)"); them.apply(.tripped) }
            me.apply(.breathingHard)
        case .hallPass:
            post("You explode into motion, diving behind cover as adrenaline scorches your lungs. (+Breathing Hard)"); me.apply(.breathingHard)
        case .improvTrap:
            if trapCharges > 0 { post("You yank a cord taut between desk legs; the killer charges straight into it and eats the floor. (*Tripped*)"); them.apply(.tripped); trapCharges -= 1; makeButtons() }
            else { post("Your hands pat empty pockets—no more rigged tricks to lay.") }
        case .blindingSpray:
            if sprayCharges > 0 { post("You squeeze the canister; a choking white cloud erupts, swallowing the killer’s gaze."); them.apply(.tripped); sprayCharges -= 1; makeButtons() }
            else { post("The nozzle sputters uselessly—you’re out of propellant.") }
        default: break
        }
        playerActor = me; killerActor = them; refreshHP(); endPlayerTurn()
    }
    func endPlayerTurn() { phase = .killerTurn; buttons.alpha = 0.3; run(.sequence([.wait(forDuration: 0.4)])) { [weak self] in self?.killerAI() } }
    func killerAI() {
        if playerActor.statuses.contains(.hidden) {
            post("The killer prowls the doorway, blade low, nostrils flaring—something tipped him off, but you’re a whisper in the dark."); playerActor.remove(.hidden)
        } else if killerActor.statuses.contains(.tripped) {
            post("He claws at the floorboards, cursing as he fights his footing. (Loses this turn)"); killerActor.remove(.tripped)
        } else {
            let choice = killerMoveIDs.randomElement() ?? "lunge"
            let move = MoveID(rawValue: choice) ?? .lunge
            switch move {
            case .taunt:
                post("From the dark, the killer’s voice crawls under your skin—mocking, patient, like a knife tapping glass.")
                if Int.random(in: 0...99) < 30 { post("Cold terror spikes your spine—your hands tremble as instinct drowns out reason. (Panicked)"); playerActor.apply(.panicked) }
            case .lunge:
                let hitChance = 70 - playerActor.stats.agility * 3
                let roll = Int.random(in: 0...99)
                if roll < max(25, hitChance) {
                    let dmg = 1 + Int.random(in: 0...1)
                    playerActor.hp = max(0, playerActor.hp - dmg)
                    post("With a predator’s burst of speed, the killer closes the gap—steel flashes—and pain blooms. (−\(dmg))")
                } else { post("You twist aside in a desperate scramble; the strike carves air where you stood.") }
            default: break
            }
        }
        refreshHP(); checkOutcomeOrContinue()
    }
    func checkOutcomeOrContinue() {
        if !playerActor.alive { phase = .defeat; post("Your knees buckle, vision tunneling as the world tilts into silence…"); run(.sequence([.wait(forDuration: 0.8)])) { [weak self] in self?.exit() }; return }
        if killerActor.hp <= 0 { phase = .victory; post("You clip him hard and bolt—the corridor yawns open and you vanish into it, footsteps hammering freedom."); run(.sequence([.wait(forDuration: 0.8)])) { [weak self] in self?.exit() }; return }
        playerActor.remove(.hidden); playerActor.remove(.panicked); phase = .playerTurn; buttons.alpha = 1.0
    }
    func exit() { guard let view = view else { return }; let s = GameScene(size: size); s.scaleMode = .resizeFill; view.presentScene(s, transition: .doorsCloseVertical(withDuration: 0.4)) }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard phase == .playerTurn, let t = touches.first else { return }
        let loc = t.location(in: self)
        if let h = buttonHandler(at: loc) { h.action() }
    }
    private func buttonHandler(at p: CGPoint) -> ButtonHandler? {
        for node in nodes(at: p) {
            var n: SKNode? = node
            while let cur = n {
                if let h = cur as? ButtonHandler { return h }
                n = cur.parent
            }
        }
        return nil
    }
}

final class ButtonHandler: SKNode {
    let action: () -> Void
    init(node: SKNode, action: @escaping () -> Void) { self.action = action; super.init(); addChild(node); isUserInteractionEnabled = false }
    required init?(coder: NSCoder) { fatalError() }
}