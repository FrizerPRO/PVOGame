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
    private var cardContentNodes: [SKNode] = []
    private var cooldownOverlays: [SKSpriteNode] = []
    private var cooldownEdgeLines: [SKSpriteNode] = []
    private var cooldownLabels: [SKLabelNode] = []
    private var costLabels: [SKLabelNode] = []
    private weak var container: SKNode?
    private var slotSize: CGFloat = 60
    private let slotHeight: CGFloat = 64
    private var dockCenterY: CGFloat = 44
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

        let totalWidth = CGFloat(count) * slotSize + CGFloat(count - 1) * spacing
        let startX = (scene.frame.width - totalWidth) / 2 + slotSize / 2
        let yPos: CGFloat = safeBottom + 44
        dockCenterY = yPos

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
        cardContentNodes.removeAll()
        cooldownOverlays.removeAll()
        cooldownEdgeLines.removeAll()
        cooldownLabels.removeAll()
        costLabels.removeAll()

        let texCache = AnimationTextureCache.shared

        for (i, type) in slots.enumerated() {
            let x = startX + CGFloat(i) * (slotSize + spacing)
            let slotAnchor = SKSpriteNode(
                color: .clear,
                size: CGSize(width: max(slotSize, 44), height: slotHeight)
            )
            slotAnchor.position = CGPoint(x: x, y: yPos)
            slotAnchor.name = "paletteSlot_\(i)"
            node.addChild(slotAnchor)
            slotNodes.append(slotAnchor)

            // Whole elevated card node (border + content + masked cooldown curtain lift together)
            let card = SKNode()
            card.zPosition = 2
            card.name = "paletteCard_\(i)"
            slotAnchor.addChild(card)
            cardNodes.append(card)

            let cardBg = SKShapeNode(rectOf: CGSize(width: slotSize, height: slotHeight), cornerRadius: 9)
            cardBg.fillColor = Constants.UIPalette.shaded(Constants.UIPalette.surfacePanel, factor: 0.90, alpha: 0.96)
            cardBg.strokeColor = Constants.UIPalette.borderInk.withAlphaComponent(0.75)
            cardBg.lineWidth = 1.5
            cardBg.zPosition = 0
            cardBg.name = "paletteCard_\(i)"
            card.addChild(cardBg)
            slotBorders.append(cardBg)

            let cardContent = SKNode()
            cardContent.zPosition = 2
            cardContent.name = "paletteCard_\(i)"
            card.addChild(cardContent)
            cardContentNodes.append(cardContent)

            let iconBox = min(slotSize - 30, 28)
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
            cardContent.addChild(iconContainer)

            let nameLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            nameLabel.text = type.displayName
            nameLabel.fontSize = slotSize < 44 ? 7 : 8
            nameLabel.fontColor = Constants.UIPalette.textPrimary
            nameLabel.position = CGPoint(x: 0, y: slotHeight / 2 - 9)
            nameLabel.verticalAlignmentMode = .center
            nameLabel.zPosition = 3
            nameLabel.name = "paletteCard_\(i)"
            cardContent.addChild(nameLabel)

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
            cardContent.addChild(costRow)
            costLabels.append(costLabel)

            // Rounded-masked cooldown curtain shrinking downward as cooldown finishes
            let innerW = slotSize - 2
            let innerH = slotHeight - 2
            let cropNode = SKCropNode()
            let maskShape = SKShapeNode(rectOf: CGSize(width: innerW, height: innerH), cornerRadius: 8)
            maskShape.fillColor = .white
            maskShape.strokeColor = .clear
            cropNode.maskNode = maskShape
            cropNode.zPosition = 5
            card.addChild(cropNode)

            let overlay = SKSpriteNode(
                color: Constants.UIPalette.backdrop.withAlphaComponent(0.62),
                size: CGSize(width: innerW, height: innerH)
            )
            overlay.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            overlay.position = CGPoint(x: 0, y: -innerH / 2)
            overlay.yScale = 0
            overlay.isHidden = true
            cropNode.addChild(overlay)
            cooldownOverlays.append(overlay)

            let edgeLine = SKSpriteNode(
                color: Constants.UIPalette.actionAmber.withAlphaComponent(0.85),
                size: CGSize(width: innerW, height: 1.5)
            )
            edgeLine.position = CGPoint(x: 0, y: -innerH / 2)
            edgeLine.zPosition = 1
            edgeLine.isHidden = true
            cropNode.addChild(edgeLine)
            cooldownEdgeLines.append(edgeLine)

            let cdLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            cdLabel.fontSize = 12
            cdLabel.fontColor = Constants.UIPalette.textPrimary
            cdLabel.verticalAlignmentMode = .center
            cdLabel.horizontalAlignmentMode = .center
            cdLabel.position = CGPoint(x: 0, y: 0)
            cdLabel.zPosition = 6
            cdLabel.isHidden = true
            card.addChild(cdLabel)
            cooldownLabels.append(cdLabel)
        }

        updateAffordability(resources: currentResources)
    }

    func removeUI() {
        for card in cardNodes {
            card.removeAllActions()
            card.removeFromParent()
        }
        cardNodes.removeAll()
        cardContentNodes.removeAll()
        cooldownOverlays.removeAll()
        cooldownEdgeLines.removeAll()
        cooldownLabels.removeAll()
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
            let previous = cooldownRemaining[i]
            cooldownRemaining[i] = max(0, previous - deltaTime)
            updateCooldownVisual(at: i)
            if previous > 0 && cooldownRemaining[i] == 0 {
                playReadyPulse(at: i)
            }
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
        guard index < cooldownOverlays.count,
              index < cooldownEdgeLines.count,
              index < cooldownLabels.count,
              index < slots.count else { return }
        let remaining = cooldownRemaining[index]
        let total = slots[index].placementCooldown
        let overlay = cooldownOverlays[index]
        let edgeLine = cooldownEdgeLines[index]
        let cdLabel = cooldownLabels[index]
        let innerH = slotHeight - 2

        if remaining > 0, total > 0 {
            let ratio = CGFloat(min(1.0, remaining / total))
            overlay.isHidden = false
            overlay.yScale = ratio
            edgeLine.isHidden = false
            edgeLine.position.y = -innerH / 2 + innerH * ratio
            cdLabel.isHidden = false
            cdLabel.text = remaining >= 10 ? "\(Int(ceil(remaining)))s" : String(format: "%.1f", remaining)
        } else {
            overlay.yScale = 0
            overlay.isHidden = true
            edgeLine.isHidden = true
            cdLabel.isHidden = true
        }
        updateSlotAppearance(at: index)
    }

    private func playReadyPulse(at index: Int) {
        guard index < cardNodes.count, index < slotBorders.count else { return }
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let card = cardNodes[index]
        card.run(SKAction.sequence([
            SKAction.scale(to: 1.07, duration: 0.09),
            SKAction.scale(to: 1.0, duration: 0.12),
        ]))
        let border = slotBorders[index]
        if selectedSlot != index {
            border.strokeColor = Constants.UIPalette.borderActive
            border.run(SKAction.sequence([
                SKAction.wait(forDuration: 0.22),
                SKAction.run { [weak self] in
                    guard let self, self.selectedSlot != index, index < self.slotBorders.count else { return }
                    self.slotBorders[index].strokeColor = Constants.UIPalette.borderInk.withAlphaComponent(0.75)
                }
            ]))
        }
    }

    private func updateSlotAppearance(at index: Int) {
        guard index < cardContentNodes.count, index < costLabels.count, index < slots.count else { return }
        let onCooldown = isOnCooldown(at: index)
        let affordable = currentResources >= slots[index].cost
        if onCooldown {
            cardContentNodes[index].alpha = 0.72
        } else if !affordable {
            cardContentNodes[index].alpha = 0.48
        } else {
            cardContentNodes[index].alpha = 1.0
        }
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

        if currentResources < slots[idx].cost {
            shakeCard(at: idx)
            return true
        }

        if selectedSlot == idx {
            deselect()
        } else {
            deselect()
            selectedSlot = idx
            if idx < cardNodes.count {
                let targetY: CGFloat = UIAccessibility.isReduceMotionEnabled ? 0 : 6
                let targetScale: CGFloat = UIAccessibility.isReduceMotionEnabled ? 1.0 : 1.04
                let move = SKAction.moveTo(y: targetY, duration: 0.12)
                move.timingMode = .easeOut
                let scale = SKAction.scale(to: targetScale, duration: 0.12)
                scale.timingMode = .easeOut
                cardNodes[idx].run(SKAction.group([move, scale]), withKey: "selectLift")
            }
            if idx < slotBorders.count {
                slotBorders[idx].strokeColor = Constants.UIPalette.borderActive
                slotBorders[idx].lineWidth = 2.4
            }
        }
        return true
    }

    func deselect() {
        if let prev = selectedSlot {
            if prev < cardNodes.count {
                let move = SKAction.moveTo(y: 0, duration: 0.10)
                move.timingMode = .easeOut
                let scale = SKAction.scale(to: 1.0, duration: 0.10)
                scale.timingMode = .easeOut
                cardNodes[prev].run(SKAction.group([move, scale]), withKey: "selectLift")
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
        let hitW = max(slotSize, 44)
        let hitH = max(slotHeight, 44)
        var bestIdx: Int?
        var bestDist = CGFloat.greatestFiniteMagnitude
        for (i, slot) in slotNodes.enumerated() {
            let slotPos = container.convert(slot.position, to: scene)
            let rect = CGRect(x: slotPos.x - hitW / 2, y: slotPos.y - hitH / 2, width: hitW, height: hitH)
            if rect.contains(scenePoint) {
                let dist = abs(scenePoint.x - slotPos.x)
                if dist < bestDist {
                    bestDist = dist
                    bestIdx = i
                }
            }
        }
        return bestIdx
    }

    func cardCenter(at index: Int, in scene: SKScene) -> CGPoint? {
        guard let container, index >= 0, index < slotNodes.count else { return nil }
        return container.convert(slotNodes[index].position, to: scene)
    }

    func dockTopY(in scene: SKScene) -> CGFloat {
        dockCenterY + (slotHeight + 16) / 2
    }

    func setCardPressed(at index: Int, pressed: Bool) {
        guard index >= 0, index < cardNodes.count, selectedSlot != index else { return }
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let scale = SKAction.scale(to: pressed ? 0.95 : 1.0, duration: 0.055)
        scale.timingMode = .easeOut
        cardNodes[index].run(scale, withKey: "cardPress")
    }

    func towerType(at index: Int) -> TowerType? {
        guard index >= 0, index < slots.count else { return nil }
        return slots[index]
    }

    func grayOutCard(at index: Int) {
        guard index >= 0, index < cardContentNodes.count else { return }
        setCardPressed(at: index, pressed: false)
        cardContentNodes[index].alpha = 0.28
        if index < slotBorders.count {
            slotBorders[index].strokeColor = Constants.UIPalette.borderSubtle
            slotBorders[index].lineWidth = 1.5
        }
    }

    func restoreCard(at index: Int) {
        guard index >= 0, index < cardContentNodes.count else { return }
        setCardPressed(at: index, pressed: false)
        updateSlotAppearance(at: index)
        if index < slotBorders.count, selectedSlot != index {
            slotBorders[index].strokeColor = Constants.UIPalette.borderInk.withAlphaComponent(0.75)
            slotBorders[index].lineWidth = 1.5
        }
    }

    func shakeCard(at index: Int) {
        guard index >= 0, index < cardNodes.count else { return }
        guard !UIAccessibility.isReduceMotionEnabled else { return }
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
