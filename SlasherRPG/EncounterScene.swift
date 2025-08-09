//
//  EncounterScene.swift
//  SlasherRPG
//
//  Created by Michael Testut on 8/9/25.
//


import SpriteKit

final class EncounterScene: SKScene {
    var playerActor: Actor
    var killerActor: Actor
    
    // UI
    let log = SKLabelNode(fontNamed: "Menlo")
    let playerHP = SKLabelNode(fontNamed: "Menlo")
    let killerHP = SKLabelNode(fontNamed: "Menlo")
    let buttons = SKNode()
    
    // Turn
    enum Phase { case playerTurn, killerTurn, victory, defeat }
    var phase: Phase = .playerTurn
    
    // Moves
    lazy var holdBreath: Move = Move(
        id: .holdBreath,
        name: "Hold Breath",
        description: "Hide for 1 turn. Clear Breathing Hard.",
        execute: { user, _, scene in
            user.remove(.breathingHard)
            user.apply(.hidden)
            (scene as? EncounterScene)?.post("You hold your breath. (+Hidden)")
            return "hidden"
        }
    )
    
    lazy var throwBottle: Move = Move(
        id: .throwBottle,
        name: "Throw Bottle",
        description: "Redirect the killer next turn. Chance to stagger.",
        execute: { user, target, scene in
            let redirect = Int.random(in: 0...99) < 100 // guaranteed redirect next turn
            let stagger = Int.random(in: 0...99) < 35
            (scene as? EncounterScene)?.post("Bottle shatters. The killer looks away!")
            if stagger {
                (scene as? EncounterScene)?.post("…and slips on glass! (*Tripped*)")
                target.apply(.tripped)
            }
            user.apply(.breathingHard)
            return "bottle"
        }
    )
    
    lazy var hallPass: Move = Move(
        id: .hallPass,
        name: "Hall Pass",
        description: "Dash to cover (next scene). Gain Breathing Hard.",
        execute: { user, _, scene in
            (scene as? EncounterScene)?.post("You dash to cover.")
            user.apply(.breathingHard)
            return "dash"
        }
    )
    
    init(size: CGSize, playerActor: Actor, killerActor: Actor) {
        self.playerActor = playerActor
        self.killerActor = killerActor
        super.init(size: size)
    }
    required init?(coder: NSCoder) { fatalError() }
    
    override func didMove(to view: SKView) {
        backgroundColor = .black
        
        // Layout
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
        addChild(playerHP); addChild(killerHP)
        refreshHP()
        
        log.fontSize = 12
        log.horizontalAlignmentMode = .left
        log.position = CGPoint(x: 20, y: size.height - 40)
        log.numberOfLines = 0
        log.preferredMaxLayoutWidth = size.width - 40
        addChild(log)
        
        buttons.position = CGPoint(x: size.width/2, y: 80)
        addChild(buttons)
        makeButtons()
        
        post("The killer advances. Choose your move…")
        phase = .playerTurn
    }
    
    func refreshHP() {
        playerHP.text = "You: \(playerActor.hp)/\(playerActor.maxHP)"
        killerHP.text  = "Killer: \(killerActor.hp)/\(killerActor.maxHP)"
    }
    
    func post(_ s: String) {
        let existing = log.text ?? ""
        log.text = existing.isEmpty ? s : existing + "\n" + s
    }
    
    func makeButtons() {
        buttons.removeAllChildren()
        let ms = [holdBreath, throwBottle, hallPass]
        let spacing: CGFloat = 140
        for (i, m) in ms.enumerated() {
            let b = button(title: m.name) { [weak self] in self?.perform(move: m) }
            b.position = CGPoint(x: CGFloat(i-1) * spacing, y: 0)
            buttons.addChild(b)
        }
    }
    
    func button(title: String, action: @escaping ()->Void) -> SKNode {
        let n = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: 120, height: 36), cornerRadius: 10)
        bg.fillColor = .darkGray; bg.strokeColor = .white
        bg.name = "btn"
        let label = SKLabelNode(fontNamed: "Menlo")
        label.text = title; label.fontSize = 12
        label.verticalAlignmentMode = .center
        label.name = "lbl"
        n.addChild(bg); n.addChild(label)
        n.isUserInteractionEnabled = false
        // touch handling via scene
        let wrapper = ButtonHandler(node: n, action: action)
        addChild(wrapper)
        return n
    }
    
    func perform(move: Move) {
        guard phase == .playerTurn else { return }
        var me = playerActor
        var them = killerActor
        _ = move.execute(&me, &them, self)
        playerActor = me; killerActor = them
        refreshHP()
        endPlayerTurn()
    }
    
    func endPlayerTurn() {
        phase = .killerTurn
        buttons.alpha = 0.3
        run(.sequence([.wait(forDuration: 0.4)])) { [weak self] in
            self?.killerAI()
        }
    }
    
    func killerAI() {
        // If player is hidden, killer "searches" (no damage), else lunge with chance to apply panic
        if playerActor.statuses.contains(.hidden) {
            post("Killer scans the room, confused.")
            playerActor.remove(.hidden)
        } else if killerActor.statuses.contains(.tripped) {
            post("Killer stumbles trying to get up. (Lost turn)")
            killerActor.remove(.tripped)
        } else {
            let hitChance = 70 - playerActor.stats.agility * 3
            let roll = Int.random(in: 0...99)
            if roll < max(25, hitChance) {
                let dmg = 1 + Int.random(in: 0...1)
                playerActor.hp = max(0, playerActor.hp - dmg)
                post("Killer lunges! You take \(dmg).")
                if Int.random(in: 0...99) < 30 {
                    post("You panic!")
                    playerActor.apply(.panicked)
                }
            } else {
                post("You dodge at the last second!")
            }
        }
        refreshHP()
        checkOutcomeOrContinue()
    }
    
    func checkOutcomeOrContinue() {
        if !playerActor.alive {
            phase = .defeat; post("You’re down…")
            run(.sequence([.wait(forDuration: 0.8)])) { [weak self] in self?.exitToOverworld(victory: false) }
            return
        }
        if killerActor.hp <= 0 {
            phase = .victory; post("You stagger the killer and escape!")
            run(.sequence([.wait(forDuration: 0.8)])) { [weak self] in self?.exitToOverworld(victory: true) }
            return
        }
        // Clear temporary statuses
        playerActor.remove(.hidden)
        playerActor.remove(.panicked) // brief panic; cleanses each round for the slice
        phase = .playerTurn
        buttons.alpha = 1.0
    }
    
    func exitToOverworld(victory: Bool) {
        guard let view = view else { return }
        let scene = GameScene(size: size)
        scene.scaleMode = .resizeFill
        view.presentScene(scene, transition: .doorsCloseVertical(withDuration: 0.4))
    }
    
    // Touch routing for buttons
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard phase == .playerTurn, let t = touches.first else { return }
        let loc = t.location(in: self)
        nodes(at: loc).compactMap { $0.parent as? ButtonHandler }.first?.action()
    }
}

// Helper to attach an action to a node (quick + dirty)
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
