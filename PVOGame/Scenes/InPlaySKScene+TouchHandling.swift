//
//  InPlaySKScene+TouchHandling.swift
//  PVOGame
//

import SpriteKit

extension InPlaySKScene {

    // MARK: - Drag State

    struct DragState {
        let slotIndex: Int
        let towerType: TowerType
        let startLocation: CGPoint
        var isDragActive: Bool = false
        var currentGridPos: (row: Int, col: Int)?
        var previewNode: SKSpriteNode?
        var rangeNode: SKShapeNode?
    }

    // NOTE: stored properties dragState, dragThreshold, cellSnapDuration,
    //       selectedTower, selectedSettlement remain in InPlaySKScene.swift

    func cancelDrag() {
        guard let state = dragState else { return }
        towerPalette.setCardPressed(at: state.slotIndex, pressed: false)
        if state.isDragActive {
            towerPalette.restoreCard(at: state.slotIndex)
            state.previewNode?.removeAllActions()
            state.previewNode?.removeFromParent()
            state.rangeNode?.removeAllActions()
            state.rangeNode?.removeFromParent()
            towerPlacement.clearPadHighlights()
        }
        dragState = nil
    }

    /// Resolves a touch/drag world point to a placement grid coordinate.
    /// When the level uses fixed AA pads, uses asymmetric snap hysteresis (2.2x cell enter, 2.55x exit)
    /// so dragging between pads flows smoothly while leaving open meadow areas clear for silent cancel.
    func resolvedPlacementGridPos(
        for location: CGPoint,
        towerType: TowerType,
        currentSnapped: (row: Int, col: Int)? = nil
    ) -> (row: Int, col: Int)? {
        if !gridMap.fixedPads.isEmpty {
            let enterRadius = gridMap.cellSize.width * 2.2
            if let nearest = gridMap.nearestAvailablePad(
                to: location,
                maxDistance: enterRadius,
                footprint: towerType.footprint
            ) {
                return nearest
            }
            if let current = currentSnapped,
               gridMap.canPlaceTower(atRow: current.row, col: current.col, footprint: towerType.footprint) {
                let currentPos = gridMap.worldPosition(
                    forRow: current.row,
                    col: current.col,
                    footprint: towerType.footprint
                )
                let dist = hypot(location.x - currentPos.x, location.y - currentPos.y)
                if dist <= gridMap.cellSize.width * 2.55 {
                    return current
                }
            }
            return nil
        }
        return gridMap.gridPosition(for: location)
    }

    func beginLevelSelectTouch(at location: CGPoint) {
        levelSelectTouchStart = location
        levelSelectLastTouchY = location.y
        levelSelectDidScroll = false
    }

    func updateLevelSelectTouch(to location: CGPoint) {
        guard let start = levelSelectTouchStart else { return }

        let dy = location.y - levelSelectLastTouchY
        if abs(location.y - start.y) > 8 {
            levelSelectDidScroll = true
        }
        updateLevelSelectScroll(to: levelSelectScrollOffset + dy)
        levelSelectLastTouchY = location.y
    }

    func endLevelSelectTouch(at location: CGPoint) {
        guard levelSelectTouchStart != nil else { return }

        var wasScroll = levelSelectDidScroll
        if let start = levelSelectTouchStart {
            let dx = location.x - start.x
            let dy = location.y - start.y
            wasScroll = wasScroll || sqrt(dx * dx + dy * dy) > 10
        }

        levelSelectTouchStart = nil
        levelSelectDidScroll = false

        guard !wasScroll else { return }

        let touchedNode = atPoint(location)
        guard let actionName = levelSelectActionName(from: touchedNode) else { return }

        if actionName == "levelSelectBack" {
            enumerateChildNodes(withName: "//levelSelectOverlay") { node, _ in
                node.removeFromParent()
            }
            resetLevelSelectState()
            showMainMenu()
            return
        }

        guard isPointInsideLevelSelectViewport(location),
              actionName.hasPrefix("levelCard_"),
              let idx = Int(actionName.replacingOccurrences(of: "levelCard_", with: "")) else { return }

        let campaign = CampaignManager.shared
        guard campaign.levels.indices.contains(idx) else { return }

        let level = campaign.levels[idx]
        selectedLevel = level.definition
        selectedCampaignLevelId = level.id
        startGame()
    }

    func levelSelectActionName(from node: SKNode) -> String? {
        var current: SKNode? = node
        while let checkedNode = current {
            if let name = checkedNode.name,
               name == "levelSelectBack" || name.hasPrefix("levelCard_") {
                return name
            }
            if checkedNode.name == "levelSelectOverlay" {
                break
            }
            current = checkedNode.parent
        }
        return nil
    }

    // MARK: - Touch Handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        let location = touch.location(in: self)
        let touchedNode = atPoint(location)

        if let button = tacticalButtonNode(from: touchedNode) {
            let canPress: Bool
            switch currentPhase {
            case .gameOver:
                canPress = isEndOverlayInputEnabled()
            case .build:
                canPress = !hasMilitaryAidOverlay
            default:
                canPress = true
            }
            if canPress {
                pressedTacticalButton = button
                pressedTacticalButtonIsInside = true
                setTacticalButtonPressed(button, pressed: true)
                tacticalButtonHaptic.prepare()
                tacticalButtonHaptic.impactOccurred()
                return
            }
        }

        switch currentPhase {
        case .mainMenu:
            if childNode(withName: "//levelSelectOverlay") != nil {
                beginLevelSelectTouch(at: location)
                return
            }

        case .gameOver:
            return

        case .build:
            // Military Aid card selection
            if hasMilitaryAidOverlay, let name = touchedNode.name, name.hasPrefix("aidCard_") {
                if let idx = Int(name.replacingOccurrences(of: "aidCard_", with: "")) {
                    handleMilitaryAidSelection(cardIndex: idx)
                }
                return
            }
            // Block other interactions while aid overlay is shown
            if hasMilitaryAidOverlay { return }

            // Drag initiation: touch on tower palette card
            if !isNightWave, let slotIdx = towerPalette.slotIndex(at: location, in: self),
               let towerType = towerPalette.towerType(at: slotIdx) {
                if towerPalette.isOnCooldown(at: slotIdx) {
                    towerPalette.shakeCard(at: slotIdx)
                    triggerErrorHaptic()
                    return
                }
                cancelDrag()
                towerPalette.setCardPressed(at: slotIdx, pressed: true)
                dragState = DragState(slotIndex: slotIdx, towerType: towerType, startLocation: location)
                return
            }
            handleTowerInteraction(touchedNode: touchedNode, location: location)

        case .combat:
            if abilityManager.handleTap(at: location) { return }

            // Drag initiation: touch on tower palette card
            if !isNightWave, let slotIdx = towerPalette.slotIndex(at: location, in: self),
               let towerType = towerPalette.towerType(at: slotIdx) {
                if towerPalette.isOnCooldown(at: slotIdx) {
                    towerPalette.shakeCard(at: slotIdx)
                    triggerErrorHaptic()
                    return
                }
                cancelDrag()
                towerPalette.setCardPressed(at: slotIdx, pressed: true)
                dragState = DragState(slotIndex: slotIdx, towerType: towerType, startLocation: location)
                return
            }
            handleTowerInteraction(touchedNode: touchedNode, location: location)

        case .waveComplete:
            break
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let touch = touches.first else { return }
        let location = touch.location(in: self)

        if let button = pressedTacticalButton {
            let inside = isPoint(location, insideTacticalButton: button)
            if inside != pressedTacticalButtonIsInside {
                pressedTacticalButtonIsInside = inside
                setTacticalButtonPressed(button, pressed: inside)
            }
            return
        }

        if currentPhase == .mainMenu,
           levelSelectContentNode != nil,
           levelSelectTouchStart != nil {
            updateLevelSelectTouch(to: location)
            return
        }

        guard var state = dragState else { return }

        if !state.isDragActive {
            // Check if finger moved far enough to activate drag
            let dx = location.x - state.startLocation.x
            let dy = location.y - state.startLocation.y
            let distance = sqrt(dx * dx + dy * dy)
            guard distance >= dragThreshold else { return }

            // Activate drag
            state.isDragActive = true
            dismissTowerActionPanel(clearSelection: true)
            dismissSettlementActionPanel()
            towerPalette.deselect()
            towerPlacement.selectTowerType(nil)
            towerPlacement.clearPreview()
            towerPlacement.showPadHighlights(for: state.towerType)
            towerPalette.grayOutCard(at: state.slotIndex)
            snapSelectionHaptic.prepare()

            let targetPoint = dragTargetPoint(for: location)
            if let gridPos = resolvedPlacementGridPos(for: targetPoint, towerType: state.towerType) {
                if let preview = towerPlacement.createDragPreview(type: state.towerType, at: gridPos) {
                    state.previewNode = preview.sprite
                    state.rangeNode = preview.range
                    state.currentGridPos = gridPos
                }
            } else {
                if let preview = towerPlacement.createDragPreviewFreeform(type: state.towerType, at: targetPoint) {
                    state.previewNode = preview.sprite
                    state.rangeNode = preview.range
                    state.currentGridPos = nil
                }
            }
            dragState = state
            return
        }

        // Drag is active — update preview position using thumb-occlusion offset + snap hysteresis
        let targetPoint = dragTargetPoint(for: location)
        if let gridPos = resolvedPlacementGridPos(
            for: targetPoint,
            towerType: state.towerType,
            currentSnapped: state.currentGridPos
        ) {
            let sameCell = state.currentGridPos.map { $0.row == gridPos.row && $0.col == gridPos.col } ?? false
            if !sameCell, let sprite = state.previewNode, let range = state.rangeNode {
                towerPlacement.updateDragPreview(
                    sprite: sprite, range: range,
                    type: state.towerType, to: gridPos,
                    duration: cellSnapDuration)
                snapSelectionHaptic.selectionChanged()
                snapSelectionHaptic.prepare()
                state.currentGridPos = gridPos
                dragState = state
            }
        } else {
            if let sprite = state.previewNode, let range = state.rangeNode {
                let wasSnapped = (state.currentGridPos != nil)
                towerPlacement.moveDragPreviewFreeform(
                    sprite: sprite,
                    range: range,
                    type: state.towerType,
                    to: targetPoint,
                    fromSnapped: wasSnapped,
                    duration: cellSnapDuration
                )
                state.currentGridPos = nil
                dragState = state
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first else { return }
        let location = touch.location(in: self)

        if let button = pressedTacticalButton {
            let shouldFire = isPoint(location, insideTacticalButton: button)
            pressedTacticalButton = nil
            pressedTacticalButtonIsInside = false
            setTacticalButtonPressed(button, pressed: false)
            if shouldFire {
                triggerTacticalButtonAction(for: button)
            }
            return
        }

        if currentPhase == .mainMenu,
           childNode(withName: "//levelSelectOverlay") != nil {
            endLevelSelectTouch(at: location)
            return
        }

        guard let state = dragState else { return }

        if !state.isDragActive {
            // Was a tap, not a drag — forward to existing tap logic
            towerPalette.setCardPressed(at: state.slotIndex, pressed: false)
            dragState = nil
            let touchedNode = atPoint(location)
            if !economyManager.canAfford(state.towerType.cost) {
                towerPalette.shakeCard(at: state.slotIndex)
                triggerErrorHaptic()
                let cardPos = towerPalette.cardCenter(at: state.slotIndex, in: self) ?? location
                showInvalidPlacementFeedback(
                    reason: .insufficientFunds(needed: state.towerType.cost, have: economyManager.resources),
                    at: cardPos
                )
            } else if towerPalette.handleTap(nodeName: touchedNode.name) {
                dismissTowerActionPanel(clearSelection: true)
                dismissSettlementActionPanel()
                towerPlacement.selectTowerType(towerPalette.selectedTowerType)
                towerPlacement.clearPreview()
            } else {
                handleTowerInteraction(touchedNode: touchedNode, location: location)
            }
            return
        }

        // Silent drag-to-cancel when releasing back over the bottom dock
        if location.y <= towerPalette.dockTopY(in: self) + 14 {
            silentlyCancelDrag(state, fallbackPosition: location)
            return
        }

        // Drag was active — attempt placement or cancel
        let towerType = state.towerType
        let footprint = towerType.footprint

        if let gridPos = state.currentGridPos {
            let anchor = TowerPlacementManager.clampedAnchor(
                row: gridPos.row, col: gridPos.col, footprint: footprint, in: gridMap)
            let cellOk = gridMap.canPlaceTower(atRow: anchor.row, col: anchor.col, footprint: footprint)
            let affordable = economyManager.canAfford(towerType.cost)
            if cellOk && affordable {
                // Place the tower
                towerPlacement.selectTowerType(towerType)
                if towerPlacement.placeTower(at: gridPos, economy: economyManager) != nil {
                    towerPalette.consumeCard(at: state.slotIndex)
                    towerPlacement.selectTowerType(nil)
                    synergyManager.recalculate(towers: towerPlacement.towers, in: self)
                    updateHUD()
                } else {
                    towerPalette.restoreCard(at: state.slotIndex)
                    towerPlacement.selectTowerType(nil)
                }
                state.previewNode?.removeAllActions()
                state.previewNode?.removeFromParent()
                state.rangeNode?.removeAllActions()
                state.rangeNode?.removeFromParent()
                towerPlacement.clearPadHighlights()
                dragState = nil
                return
            }
        }

        do {
            // Only surface error pills for real mistakes (occupied pad / insufficient funds);
            // dropping on empty grass or off-grid cancels silently without scolding the player.
            let reason: InvalidPlacementReason
            let feedbackPos: CGPoint
            let targetPoint = dragTargetPoint(for: location)
            if let gridPos = state.currentGridPos {
                let anchor = TowerPlacementManager.clampedAnchor(
                    row: gridPos.row, col: gridPos.col, footprint: footprint, in: gridMap)
                feedbackPos = gridMap.worldPosition(forRow: anchor.row, col: anchor.col, footprint: footprint)
                if !gridMap.canPlaceTower(atRow: anchor.row, col: anchor.col, footprint: footprint) {
                    reason = .invalidCell
                } else {
                    reason = .insufficientFunds(needed: towerType.cost, have: economyManager.resources)
                }
            } else if let directGrid = gridMap.gridPosition(for: targetPoint),
                      gridMap.fixedPads.contains(GridCoord(row: directGrid.row, col: directGrid.col)) {
                feedbackPos = state.previewNode?.position ?? targetPoint
                reason = .invalidCell
            } else {
                silentlyCancelDrag(state, fallbackPosition: location)
                return
            }

            showInvalidPlacementFeedback(reason: reason, at: feedbackPos)
            shakeAndFadeOutPreview(sprite: state.previewNode, range: state.rangeNode)
            towerPalette.restoreCard(at: state.slotIndex)
            towerPalette.shakeCard(at: state.slotIndex)
            triggerErrorHaptic()
        }

        towerPlacement.clearPadHighlights()
        dragState = nil
    }

    private func silentlyCancelDrag(_ state: DragState, fallbackPosition: CGPoint) {
        let returnTarget = towerPalette.cardCenter(at: state.slotIndex, in: self) ?? fallbackPosition
        state.rangeNode?.removeAllActions()
        state.rangeNode?.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.12), SKAction.removeFromParent()]))
        if let sprite = state.previewNode {
            sprite.removeAllActions()
            let duration: TimeInterval = UIAccessibility.isReduceMotionEnabled ? 0.08 : 0.14
            sprite.run(SKAction.sequence([
                SKAction.group([
                    SKAction.move(to: returnTarget, duration: duration),
                    SKAction.scale(to: 0.45, duration: duration),
                    SKAction.fadeOut(withDuration: duration)
                ]),
                SKAction.removeFromParent()
            ]))
        }
        towerPalette.restoreCard(at: state.slotIndex)
        towerPlacement.clearPadHighlights()
        dragState = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        if let button = pressedTacticalButton {
            setTacticalButtonPressed(button, pressed: false)
            pressedTacticalButton = nil
            pressedTacticalButtonIsInside = false
        }
        levelSelectTouchStart = nil
        levelSelectDidScroll = false
        cancelDrag()
    }

    private func triggerTacticalButtonAction(for button: SKSpriteNode) {
        guard let name = button.name else { return }
        switch name {
        case "startGameButton":
            guard currentPhase == .mainMenu else { return }
            selectedLevel = LevelDefinition.level1
            selectedCampaignLevelId = nil
            startGame()
        case "campaignButton":
            guard currentPhase == .mainMenu else { return }
            showLevelSelect()
        case "levelSelectBack":
            guard currentPhase == .mainMenu else { return }
            enumerateChildNodes(withName: "//levelSelectOverlay") { node, _ in
                node.removeFromParent()
            }
            resetLevelSelectState()
            showMainMenu()
        case "playAgainButton":
            guard currentPhase == .gameOver, isEndOverlayInputEnabled() else { return }
            playAgain()
        case "menuButton_gameOver":
            guard currentPhase == .gameOver, isEndOverlayInputEnabled() else { return }
            enumerateChildNodes(withName: "//gameOverOverlay") { node, _ in
                node.removeFromParent()
            }
            stopGame()
            showMainMenu()
        case "victoryNextButton":
            guard currentPhase == .gameOver, isEndOverlayInputEnabled() else { return }
            enumerateChildNodes(withName: "//victoryOverlay") { node, _ in
                node.removeFromParent()
            }
            stopGame()
            if let currentId = selectedCampaignLevelId,
               let currentIdx = CampaignManager.shared.levels.firstIndex(where: { $0.id == currentId }),
               currentIdx + 1 < CampaignManager.shared.levels.count {
                let nextLevel = CampaignManager.shared.levels[currentIdx + 1]
                selectedLevel = nextLevel.definition
                selectedCampaignLevelId = nextLevel.id
                startGame()
            }
        case "victoryMenuButton":
            guard currentPhase == .gameOver, isEndOverlayInputEnabled() else { return }
            enumerateChildNodes(withName: "//victoryOverlay") { node, _ in
                node.removeFromParent()
            }
            stopGame()
            showMainMenu()
            showLevelSelect()
        case "startWaveButton":
            guard currentPhase == .build, !hasMilitaryAidOverlay else { return }
            let earlyBonus = Int(interWaveCountdown * 2)
            if earlyBonus > 0 {
                economyManager.earn(earlyBonus)
            }
            interWaveCountdown = 0
            startCombatPhase()
        case "speedButton":
            guard currentPhase == .build || currentPhase == .combat else { return }
            toggleGameSpeed()
        case "sellButton":
            guard currentPhase == .build || currentPhase == .combat else { return }
            if let tower = selectedTower {
                let wasRefinery = tower.towerType == .oilRefinery
                towerPlacement.sellTower(tower, economy: economyManager)
                if wasRefinery {
                    retargetDronesFromRefinery(tower)
                }
                selectedTower = nil
                dismissTowerActionPanel()
                synergyManager.recalculate(towers: towerPlacement.towers, in: self)
                updateHUD()
            }
        default:
            break
        }
    }

    func handleTowerInteraction(touchedNode: SKNode, location: CGPoint) {
        // Speed button
        if touchedNode.name == "speedButton" || touchedNode.parent?.name == "speedButton" {
            toggleGameSpeed()
            return
        }

        // Settlement upgrade button
        if touchedNode.name == "settlementUpgradeButton" || touchedNode.parent?.name == "settlementUpgradeButton" {
            if let settlement = selectedSettlement {
                let cost = settlement.upgradeCost
                if economyManager.canAfford(cost) {
                    economyManager.spend(cost)
                    settlementManager?.upgradeSettlement(settlement)
                    dismissSettlementActionPanel()
                    updateHUD()
                }
            }
            return
        }

        // Sell button
        if touchedNode.name == "sellButton" || touchedNode.parent?.name == "sellButton" {
            if let tower = selectedTower {
                let wasRefinery = tower.towerType == .oilRefinery
                towerPlacement.sellTower(tower, economy: economyManager)
                if wasRefinery {
                    retargetDronesFromRefinery(tower)
                }
                selectedTower = nil
                dismissTowerActionPanel()
                synergyManager.recalculate(towers: towerPlacement.towers, in: self)
                updateHUD()
            }
            return
        }

        // Tower palette card selection
        if towerPalette.handleTap(nodeName: touchedNode.name) {
            towerPlacement.selectTowerType(towerPalette.selectedTowerType)
            towerPlacement.clearPreview()
            return
        }

        // Grid tap for tower placement or tower info
        dismissSettlementActionPanel()
        if let selectedType = towerPlacement.selectedTowerType, !isNightWave {
            // If player tapped directly on an already-placed tower, switch selection to it
            if let directPos = gridMap.gridPosition(for: location),
               let existingTower = towerPlacement.towerAt(gridPos: directPos) {
                towerPalette.deselect()
                towerPlacement.selectTowerType(nil)
                handleTowerTap(existingTower)
                return
            }

            if let gridPos = resolvedPlacementGridPos(for: location, towerType: selectedType) {
                let footprint = selectedType.footprint
                let anchor = TowerPlacementManager.clampedAnchor(
                    row: gridPos.row, col: gridPos.col, footprint: footprint, in: gridMap)
                let worldPos = gridMap.worldPosition(forRow: anchor.row, col: anchor.col, footprint: footprint)
                if !economyManager.canAfford(selectedType.cost) {
                    showInvalidPlacementFeedback(
                        reason: .insufficientFunds(needed: selectedType.cost, have: economyManager.resources),
                        at: worldPos
                    )
                    triggerErrorHaptic()
                } else if gridMap.canPlaceTower(atRow: anchor.row, col: anchor.col, footprint: footprint) {
                    if towerPlacement.placeTower(at: gridPos, economy: economyManager) != nil {
                        towerPalette.consumeSelected()
                        towerPlacement.selectTowerType(nil)
                        synergyManager.recalculate(towers: towerPlacement.towers, in: self)
                    }
                    updateHUD()
                } else {
                    showInvalidPlacementFeedback(reason: .invalidCell, at: worldPos)
                    triggerErrorHaptic()
                }
            } else {
                // Tapping empty grass away from pads cleanly cancels tap-to-place mode
                towerPalette.deselect()
                towerPlacement.selectTowerType(nil)
            }
        } else if let gridPos = gridMap.gridPosition(for: location) {
            if let tower = towerPlacement.towerAt(gridPos: gridPos) {
                handleTowerTap(tower)
            } else if let settlement = settlementManager?.settlement(atRow: gridPos.row, col: gridPos.col) {
                handleSettlementTap(settlement)
            } else {
                dismissTowerActionPanel(clearSelection: true)
            }
        } else {
            dismissTowerActionPanel(clearSelection: true)
        }
    }

    /// Lifts the drag preview above the player's thumb so the target pad stays visible,
    /// tapering smoothly near the top HUD so upper pads remain reachable.
    func dragTargetPoint(for location: CGPoint) -> CGPoint {
        let maxLift: CGFloat = 52
        let topLimit = frame.height - safeTop - 96
        let clampedY = min(location.y + maxLift, topLimit)
        let clampedX = min(max(location.x, 24), frame.width - 24)
        return CGPoint(x: clampedX, y: clampedY)
    }

    func handleSettlementTap(_ settlement: SettlementEntity) {
        guard currentPhase == .build else { return }

        // Dismiss any tower/settlement panel
        selectedTower?.hideRangeIndicator()
        selectedTower = nil
        dismissTowerActionPanel()
        dismissSettlementActionPanel()

        if selectedSettlement === settlement {
            selectedSettlement = nil
            return
        }

        selectedSettlement = settlement
        showSettlementActions(settlement)
    }

    func showSettlementActions(_ settlement: SettlementEntity) {
        dismissSettlementActionPanel()

        let pos = settlement.worldPosition

        let panel = SKNode()
        panel.name = "settlementActionPanel"
        panel.zPosition = 97
        panel.position = CGPoint(x: pos.x, y: pos.y + 45)

        // Info label
        let infoLabel = SKLabelNode(fontNamed: Constants.GameBalance.hudFontName)
        infoLabel.text = "\(settlement.settlementType.displayName) Lv\(settlement.level) +\(settlement.incomePerWave)/wave"
        infoLabel.fontSize = 9
        infoLabel.fontColor = .white
        infoLabel.verticalAlignmentMode = .center
        infoLabel.position = CGPoint(x: 0, y: 16)
        panel.addChild(infoLabel)

        // Upgrade button (if can upgrade)
        if settlement.canUpgrade {
            let cost = settlement.upgradeCost
            let canAfford = economyManager.canAfford(cost)
            let upgradeBtn = SKSpriteNode(
                color: canAfford ? .systemGreen : .gray,
                size: CGSize(width: 80, height: 24)
            )
            upgradeBtn.name = "settlementUpgradeButton"
            upgradeBtn.position = .zero
            let upgradeLabel = SKLabelNode(fontNamed: Constants.GameBalance.hudFontName)
            upgradeLabel.text = "UP Lv\(settlement.level + 1): \(cost)"
            upgradeLabel.fontSize = 10
            upgradeLabel.fontColor = .white
            upgradeLabel.verticalAlignmentMode = .center
            upgradeLabel.name = "settlementUpgradeButton"
            upgradeBtn.addChild(upgradeLabel)
            panel.addChild(upgradeBtn)
        } else if settlement.isDestroyed {
            let destroyedLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            destroyedLabel.text = "DESTROYED"
            destroyedLabel.fontSize = 10
            destroyedLabel.fontColor = Constants.UIPalette.dangerBright
            destroyedLabel.verticalAlignmentMode = .center
            panel.addChild(destroyedLabel)
        } else {
            let maxLabel = SKLabelNode(fontNamed: Constants.GameBalance.hudFontName)
            maxLabel.text = "MAX"
            maxLabel.fontSize = 10
            maxLabel.fontColor = .yellow
            maxLabel.verticalAlignmentMode = .center
            panel.addChild(maxLabel)
        }

        addChild(panel)

        panel.run(SKAction.sequence([
            SKAction.wait(forDuration: 5),
            SKAction.removeFromParent()
        ]))
    }

    func dismissSettlementActionPanel() {
        selectedSettlement = nil
        enumerateChildNodes(withName: "//settlementActionPanel") { node, _ in
            node.removeFromParent()
        }
    }

    func handleTowerTap(_ tower: TowerEntity) {
        // Deselect previous
        selectedTower?.hideRangeIndicator()
        dismissTowerActionPanel()

        if selectedTower === tower {
            selectedTower = nil
            return
        }

        selectedTower = tower
        tower.showRangeIndicator()
        showTowerActions(tower)
    }

    func showTowerActions(_ tower: TowerEntity) {
        // Remove existing action panel without clearing selection
        dismissTowerActionPanel(clearSelection: false)

        guard let stats = tower.stats else { return }
        let pos = tower.worldPosition
        let buttonWidth: CGFloat = 112
        let buttonHeight: CGFloat = 34

        let clampedX = min(max(pos.x, buttonWidth / 2 + 12), frame.width - buttonWidth / 2 - 12)
        let topLimit = frame.height - safeTop - 100
        let panelY = (pos.y + 48 > topLimit) ? (pos.y - 48) : (pos.y + 48)

        let panel = SKNode()
        panel.name = "towerActionPanel"
        panel.zPosition = 97
        panel.position = CGPoint(x: clampedX, y: panelY)

        let sellPair = makeTacticalButton(
            title: "SELL +\(stats.sellValue)",
            role: .destructive,
            size: CGSize(width: buttonWidth, height: buttonHeight),
            name: "sellButton",
            fontSize: 11,
            cornerRadius: 8
        )
        // Add shared currency coin icon inside tacticalButtonContent so it moves with the button press
        let sellContent = sellPair.button.childNode(withName: "tacticalButtonContent") ?? sellPair.button
        let coinSize: CGFloat = 12
        let coinSprite = SKSpriteNode(
            texture: Self.renderHudIcon("dp", size: coinSize),
            size: CGSize(width: coinSize, height: coinSize)
        )
        coinSprite.position = CGPoint(x: -buttonWidth / 2 + 16, y: 1.5)
        coinSprite.zPosition = 2
        coinSprite.name = "sellButton"
        sellContent.addChild(coinSprite)
        sellPair.label.position = CGPoint(x: 7, y: 1.5)

        sellPair.button.position = .zero
        panel.addChild(sellPair.button)

        addChild(panel)

        // Auto-dismiss after a delay AND clear selected tower + range ring cleanly
        panel.run(SKAction.sequence([
            SKAction.wait(forDuration: 5),
            SKAction.run { [weak self] in
                self?.dismissTowerActionPanel(clearSelection: true)
            }
        ]))
    }

    func dismissTowerActionPanel(clearSelection: Bool = false) {
        enumerateChildNodes(withName: "//towerActionPanel") { node, _ in
            node.removeAllActions()
            node.removeFromParent()
        }
        if clearSelection {
            selectedTower?.hideRangeIndicator()
            selectedTower = nil
        }
    }
}
