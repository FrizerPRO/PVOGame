//
//  TowerPaletteManager.swift
//  PVOGame
//
//  Fixed PvZ-style tower palette with per-tower placement cooldowns
//  and affordability dimming.
//

import SpriteKit

class TowerPaletteManager {
    private(set) var slots: [TowerType] = []
    private(set) var cooldownRemaining: [TimeInterval] = []
    private var availableTowers: [TowerType] = TowerType.allCases
    private var selectedSlot: Int?
    var instantCooldowns = false

    private var slotNodes: [SKSpriteNode] = []
    private var cardNodes: [SKNode] = []
    private var cooldownOverlays: [SKSpriteNode] = []
    private var costLabels: [SKLabelNode] = []
    private weak var container: SKNode?
    private var slotSize: CGFloat = 56
    private var currentResources: Int = Int.max

    var selectedTowerType: TowerType? {
        guard let idx = selectedSlot, idx < slots.count else { return nil }
        return slots[idx]
    }

    func setAvailableTowers(_ towers: [TowerType]) {
        availableTowers = towers.isEmpty ? TowerType.allCases : towers
    }

    // MARK: - Setup UI

    func setup(in scene: SKScene, safeBottom: CGFloat) {
        removeUI()

        let node = SKNode()
        node.zPosition = 95
        scene.addChild(node)
        container = node

        slots = availableTowers
        cooldownRemaining = Array(repeating: 0, count: slots.count)
        selectedSlot = nil

        let count = max(slots.count, 1)
        let spacing: CGFloat = count > 6 ? 4 : 8
        let horizontalPadding: CGFloat = 24
        let maxSlotWidth = (scene.frame.width - horizontalPadding - spacing * CGFloat(count - 1)) / CGFloat(count)
        slotSize = min(56, max(34, maxSlotWidth))

        let totalWidth = CGFloat(count) * slotSize + CGFloat(count - 1) * spacing
        let startX = (scene.frame.width - totalWidth) / 2 + slotSize / 2
        let yPos: CGFloat = safeBottom + 36

        slotNodes.removeAll()
        cardNodes.removeAll()
        cooldownOverlays.removeAll()
        costLabels.removeAll()

        for (i, type) in slots.enumerated() {
            let x = startX + CGFloat(i) * (slotSize + spacing)
            let bg = SKSpriteNode(
                color: UIColor.darkGray.withAlphaComponent(0.5),
                size: CGSize(width: slotSize, height: slotSize)
            )
            bg.position = CGPoint(x: x, y: yPos)
            bg.name = "paletteSlot_\(i)"
            node.addChild(bg)
            slotNodes.append(bg)

            let card = SKNode()
            card.name = "paletteCard_\(i)"

            let iconSize = max(18, slotSize - 16)
            let icon = SKSpriteNode(color: type.color, size: CGSize(width: iconSize, height: iconSize))
            icon.name = "paletteCard_\(i)"
            card.addChild(icon)

            let nameLabel = SKLabelNode(fontNamed: Constants.GameBalance.hudFontName)
            nameLabel.text = type.displayName
            nameLabel.fontSize = slotSize < 44 ? 7 : 8
            nameLabel.fontColor = .white
            nameLabel.position = CGPoint(x: 0, y: iconSize / 2 + 2)
            nameLabel.verticalAlignmentMode = .bottom
            nameLabel.name = "paletteCard_\(i)"
            card.addChild(nameLabel)

            let costLabel = SKLabelNode(fontNamed: Constants.GameBalance.hudFontName)
            costLabel.text = "\(type.cost)"
            costLabel.fontSize = slotSize < 44 ? 8 : 10
            costLabel.fontColor = .systemYellow
            costLabel.position = CGPoint(x: 0, y: -iconSize / 2 - 2)
            costLabel.verticalAlignmentMode = .top
            costLabel.name = "paletteCard_\(i)"
            card.addChild(costLabel)
            costLabels.append(costLabel)

            // Dark curtain shrinking downward as cooldown finishes (PvZ-style)
            let overlay = SKSpriteNode(
                color: UIColor.black.withAlphaComponent(0.68),
                size: CGSize(width: slotSize, height: slotSize)
            )
            overlay.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            overlay.position = CGPoint(x: 0, y: -slotSize / 2)
            overlay.yScale = 0
            overlay.zPosition = 5
            overlay.isHidden = true
            bg.addChild(overlay)
            cooldownOverlays.append(overlay)

            bg.addChild(card)
            cardNodes.append(card)
        }

        updateAffordability(resources: currentResources)
    }

    func removeUI() {
        for card in cardNodes {
            card.removeAllActions()
            card.removeFromParent()
        }
        cardNodes.removeAll()
        cooldownOverlays.removeAll()
        costLabels.removeAll()
        slotNodes.removeAll()

        container?.removeAllActions()
        container?.removeAllChildren()
        container?.removeFromParent()
        container = nil
        selectedSlot = nil
    }

    // MARK: - Update & Affordability

    func update(deltaTime: TimeInterval) {
        for i in 0..<cooldownRemaining.count where cooldownRemaining[i] > 0 {
            cooldownRemaining[i] = max(0, cooldownRemaining[i] - deltaTime)
            updateCooldownVisual(at: i)
        }
    }

    func updateAffordability(resources: Int) {
        currentResources = resources
        for i in 0..<slots.count {
            updateSlotAppearance(at: i)
        }
    }

    func isOnCooldown(at index: Int) -> Bool {
        guard index >= 0, index < cooldownRemaining.count else { return false }
        return cooldownRemaining[index] > 0
    }

    func isReady(at index: Int, resources: Int) -> Bool {
        guard index >= 0, index < slots.count else { return false }
        return !isOnCooldown(at: index) && resources >= slots[index].cost
    }

    private func updateCooldownVisual(at index: Int) {
        guard index < cooldownOverlays.count, index < slots.count else { return }
        let remaining = cooldownRemaining[index]
        let total = slots[index].placementCooldown
        let overlay = cooldownOverlays[index]

        if remaining > 0, total > 0 {
            overlay.isHidden = false
            overlay.yScale = CGFloat(min(1.0, remaining / total))
        } else {
            overlay.yScale = 0
            overlay.isHidden = true
        }
        updateSlotAppearance(at: index)
    }

    private func updateSlotAppearance(at index: Int) {
        guard index < cardNodes.count, index < costLabels.count, index < slots.count else { return }
        let onCooldown = isOnCooldown(at: index)
        let affordable = currentResources >= slots[index].cost
        cardNodes[index].alpha = (onCooldown || !affordable) ? 0.45 : 1.0
        costLabels[index].fontColor = affordable ? .systemYellow : UIColor(white: 0.65, alpha: 1)
    }

    // MARK: - Selection & Placement Cooldown

    func handleTap(nodeName: String?) -> Bool {
        guard let name = nodeName,
              name.hasPrefix("paletteCard_") || name.hasPrefix("paletteSlot_") else {
            return false
        }

        let prefix = name.hasPrefix("paletteCard_") ? "paletteCard_" : "paletteSlot_"
        guard let idx = Int(name.replacingOccurrences(of: prefix, with: "")),
              idx >= 0, idx < slots.count else {
            return false
        }

        if isOnCooldown(at: idx) {
            shakeCard(at: idx)
            return true
        }

        if selectedSlot == idx {
            deselect()
        } else {
            deselect()
            selectedSlot = idx
            if idx < cardNodes.count {
                cardNodes[idx].run(SKAction.moveTo(y: 8, duration: 0.1))
            }
            if idx < slotNodes.count {
                slotNodes[idx].color = UIColor.white.withAlphaComponent(0.3)
            }
        }
        return true
    }

    func deselect() {
        if let prev = selectedSlot {
            if prev < cardNodes.count {
                cardNodes[prev].run(SKAction.moveTo(y: 0, duration: 0.1))
            }
            if prev < slotNodes.count {
                slotNodes[prev].color = UIColor.darkGray.withAlphaComponent(0.5)
            }
        }
        selectedSlot = nil
    }

    @discardableResult
    func consumeSelected() -> TowerType? {
        guard let idx = selectedSlot else { return nil }
        deselect()
        return consumeCard(at: idx)
    }

    @discardableResult
    func consumeCard(at idx: Int) -> TowerType? {
        guard idx >= 0, idx < slots.count else { return nil }
        if selectedSlot == idx { deselect() }

        let type = slots[idx]
        if !instantCooldowns {
            cooldownRemaining[idx] = type.placementCooldown
            updateCooldownVisual(at: idx)
        }
        return type
    }

    // MARK: - Drag-and-Drop Helpers

    func slotIndex(at scenePoint: CGPoint, in scene: SKScene) -> Int? {
        guard let container else { return nil }
        for (i, slot) in slotNodes.enumerated() {
            let slotPos = container.convert(slot.position, to: scene)
            let half = slotSize / 2
            let rect = CGRect(x: slotPos.x - half, y: slotPos.y - half, width: slotSize, height: slotSize)
            if rect.contains(scenePoint) { return i }
        }
        return nil
    }

    func towerType(at index: Int) -> TowerType? {
        guard index >= 0, index < slots.count else { return nil }
        return slots[index]
    }

    func grayOutCard(at index: Int) {
        guard index >= 0, index < cardNodes.count else { return }
        cardNodes[index].alpha = 0.3
    }

    func restoreCard(at index: Int) {
        guard index >= 0, index < cardNodes.count else { return }
        updateSlotAppearance(at: index)
    }

    func shakeCard(at index: Int) {
        guard index >= 0, index < cardNodes.count else { return }
        let card = cardNodes[index]
        card.removeAction(forKey: "shake")
        let shakeSeq = SKAction.sequence([
            SKAction.moveBy(x: -4, y: 0, duration: 0.03),
            SKAction.moveBy(x: 8, y: 0, duration: 0.04),
            SKAction.moveBy(x: -8, y: 0, duration: 0.04),
            SKAction.moveBy(x: 4, y: 0, duration: 0.03),
        ])
        card.run(shakeSeq, withKey: "shake")
    }

    // MARK: - Night Mode

    func setNightMode(_ night: Bool) {
        container?.alpha = night ? 0.3 : 1.0
        if night { deselect() }
    }

    func reset() {
        cooldownRemaining = Array(repeating: 0, count: slots.count)
        selectedSlot = nil
        for i in 0..<slots.count {
            updateCooldownVisual(at: i)
        }
    }
}
