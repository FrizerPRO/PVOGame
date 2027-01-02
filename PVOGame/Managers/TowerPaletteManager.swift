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
    private var slotBorders: [SKShapeNode] = []
    private var cardNodes: [SKNode] = []
    private var cooldownOverlays: [SKSpriteNode] = []
    private var costLabels: [SKLabelNode] = []
    private weak var container: SKNode?
    private var slotSize: CGFloat = 60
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
        let spacing: CGFloat = count > 6 ? 5 : 10
        let horizontalPadding: CGFloat = 24
        let maxSlotWidth = (scene.frame.width - horizontalPadding - spacing * CGFloat(count - 1)) / CGFloat(count)
        slotSize = min(64, max(38, maxSlotWidth))
        let slotHeight: CGFloat = 64

        let totalWidth = CGFloat(count) * slotSize + CGFloat(count - 1) * spacing
        let startX = (scene.frame.width - totalWidth) / 2 + slotSize / 2
        let yPos: CGFloat = safeBottom + 44

        // Sunlit warm-steel tactical dock matching the HQ hangar roofs
        let dockSize = CGSize(width: min(scene.frame.width - 16, totalWidth + 24), height: slotHeight + 16)
        let dockImg = InPlaySKScene.renderBeveledPlate(
            size: dockSize,
            topColor: Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 0.72, alpha: 0.94),
            bottomColor: Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 0.54, alpha: 0.96),
            borderColor: Constants.UIPalette.borderInk,
            lipColor: Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 0.36, alpha: 1.0),
            cornerRadius: 12,
            lipHeight: 3.5,
            withRivets: true
        )
        let dock = SKSpriteNode(texture: SKTexture(image: dockImg), size: dockImg.size)
        dock.position = CGPoint(x: scene.frame.midX, y: yPos)
        dock.zPosition = -1
        node.addChild(dock)

        slotNodes.removeAll()
        slotBorders.removeAll()
        cardNodes.removeAll()
        cooldownOverlays.removeAll()
        costLabels.removeAll()

        let texCache = AnimationTextureCache.shared

        for (i, type) in slots.enumerated() {
            let x = startX + CGFloat(i) * (slotSize + spacing)
            let bg = SKSpriteNode(
                color: .clear,
                size: CGSize(width: slotSize, height: slotHeight)
            )
            bg.position = CGPoint(x: x, y: yPos)
            bg.name = "paletteSlot_\(i)"
            node.addChild(bg)
            slotNodes.append(bg)

            let cardBg = SKShapeNode(rectOf: CGSize(width: slotSize, height: slotHeight), cornerRadius: 9)
            cardBg.fillColor = Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 0.44, alpha: 0.96)
            cardBg.strokeColor = Constants.UIPalette.borderInk.withAlphaComponent(0.75)
            cardBg.lineWidth = 1.5
            cardBg.zPosition = 0
            cardBg.name = "paletteCard_\(i)"
            bg.addChild(cardBg)
            slotBorders.append(cardBg)

            let card = SKNode()
            card.zPosition = 2
            card.name = "paletteCard_\(i)"

            let iconBox = min(slotSize - 34, 24)
            let iconContainer = SKNode()
            iconContainer.position = CGPoint(x: 0, y: -1)
            iconContainer.name = "paletteCard_\(i)"
            if let towerTex = texCache.towerTextures[type], let baseTex = towerTex.base {
                let baseSprite = SKSpriteNode(texture: baseTex, size: CGSize(width: iconBox, height: iconBox))
                baseSprite.name = "paletteCard_\(i)"
                iconContainer.addChild(baseSprite)
                if let turretTex = towerTex.turret {
                    let scale = iconBox / 42.0
                    let turretSprite = SKSpriteNode(
                        texture: turretTex,
                        size: CGSize(width: towerTex.turretSize.width * scale, height: towerTex.turretSize.height * scale)
                    )
                    turretSprite.anchorPoint = towerTex.turretAnchor
                    turretSprite.position = CGPoint(x: towerTex.turretPosition.x * scale, y: towerTex.turretPosition.y * scale - 1.5)
                    turretSprite.zPosition = 1
                    turretSprite.name = "paletteCard_\(i)"
                    iconContainer.addChild(turretSprite)
                }
            } else {
                let fallback = SKShapeNode(rectOf: CGSize(width: iconBox - 2, height: iconBox - 2), cornerRadius: 5)
                fallback.fillColor = type.color
                fallback.strokeColor = .clear
                fallback.name = "paletteCard_\(i)"
                iconContainer.addChild(fallback)
            }
            card.addChild(iconContainer)

            let nameLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            nameLabel.text = type.displayName
            nameLabel.fontSize = slotSize < 44 ? 7 : 8
            nameLabel.fontColor = Constants.UIPalette.textPrimary
            nameLabel.position = CGPoint(x: 0, y: slotHeight / 2 - 9)
            nameLabel.verticalAlignmentMode = .center
            nameLabel.zPosition = 3
            nameLabel.name = "paletteCard_\(i)"
            card.addChild(nameLabel)

            // Shared currency coin icon + cost value aligned below the tower sprite
            let coinSize: CGFloat = slotSize < 44 ? 9 : 11
            let costRow = SKNode()
            costRow.position = CGPoint(x: 0, y: -slotHeight / 2 + 10)
            costRow.zPosition = 3
            costRow.name = "paletteCard_\(i)"

            let coinSprite = SKSpriteNode(
                texture: InPlaySKScene.renderHudIcon("dp", size: coinSize),
                size: CGSize(width: coinSize, height: coinSize)
            )
            coinSprite.name = "paletteCard_\(i)"

            let costLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            costLabel.text = "\(type.cost)"
            costLabel.fontSize = slotSize < 44 ? 8 : 10
            costLabel.fontColor = Constants.UIPalette.accentGold
            costLabel.horizontalAlignmentMode = .left
            costLabel.verticalAlignmentMode = .center
            costLabel.name = "paletteCard_\(i)"

            let gap: CGFloat = 2.5
            let textWidth = costLabel.frame.width
            let rowWidth = coinSize + gap + textWidth
            coinSprite.position = CGPoint(x: -rowWidth / 2 + coinSize / 2, y: 0)
            costLabel.position = CGPoint(x: -rowWidth / 2 + coinSize + gap, y: 0)
            costRow.addChild(coinSprite)
            costRow.addChild(costLabel)
            card.addChild(costRow)
            costLabels.append(costLabel)

            // Dark curtain shrinking downward as cooldown finishes (PvZ-style)
            let overlay = SKSpriteNode(
                color: UIColor.black.withAlphaComponent(0.68),
                size: CGSize(width: slotSize - 2, height: slotHeight - 2)
            )
            overlay.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            overlay.position = CGPoint(x: 0, y: -(slotHeight - 2) / 2)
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
        slotBorders.removeAll()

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
        costLabels[index].fontColor = affordable ? Constants.UIPalette.accentGold : Constants.UIPalette.textSecondary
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
                cardNodes[idx].run(SKAction.moveTo(y: 5, duration: 0.1))
            }
            if idx < slotBorders.count {
                slotBorders[idx].strokeColor = Constants.UIPalette.borderActive
                slotBorders[idx].lineWidth = 2.2
            }
        }
        return true
    }

    func deselect() {
        if let prev = selectedSlot {
            if prev < cardNodes.count {
                cardNodes[prev].run(SKAction.moveTo(y: 0, duration: 0.1))
            }
            if prev < slotBorders.count {
                slotBorders[prev].strokeColor = Constants.UIPalette.borderInk.withAlphaComponent(0.75)
                slotBorders[prev].lineWidth = 1.5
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
