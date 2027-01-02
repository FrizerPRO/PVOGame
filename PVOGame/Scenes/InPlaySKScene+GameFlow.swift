//
//  InPlaySKScene+GameFlow.swift
//  PVOGame
//

import SpriteKit
import simd

/// A transient bright circle on the night overlay. The overlay's fragment
/// shader reads up to `maxHoles` of these and knocks alpha to zero inside
/// each one, so the scene under the blast becomes visible for a moment.
struct NightHole {
    static let maxHoles = 8

    let position: CGPoint      // scene-space pixel position of the blast
    let radius: CGFloat        // falloff radius in scene-space pixels
    let spawnTime: TimeInterval
    let lifetime: TimeInterval

    /// Returns 0…1 strength at the given time: quick ramp-up, short hold,
    /// then fade-out over the rest of the lifetime.
    func strength(at now: TimeInterval) -> Float {
        let age = now - spawnTime
        if age < 0 { return 0 }
        if age >= lifetime { return 0 }
        let fadeIn: TimeInterval = 0.025
        let holdEnd: TimeInterval = fadeIn + Constants.Explosion.nightHoleHold
        if age < fadeIn { return Float(age / fadeIn) }
        if age < holdEnd { return 1.0 }
        let t = (age - holdEnd) / max(lifetime - holdEnd, 0.001)
        return Float(max(0.0, 1.0 - t))
    }
}

extension InPlaySKScene {
    // MARK: - Night Wave

    func transitionToNight() {
        guard !isNightWave else { return }
        isNightWave = true

        // Plain black overlay covering the whole scene. A fragment shader
        // discards pixels inside active "hole" circles so explosions can
        // reveal the ground, wreckage, towers and drones for a moment.
        let overlay = SKSpriteNode(color: .black, size: frame.size)
        overlay.position = CGPoint(x: frame.midX, y: frame.midY)
        overlay.alpha = 0
        overlay.zPosition = 90  // under HUD
        overlay.name = "nightOverlay"
        let shader = makeNightOverlayShader()
        overlay.shader = shader
        addChild(overlay)
        nightOverlay = overlay
        nightOverlayShader = shader
        nightHoles.removeAll()

        overlay.run(SKAction.fadeAlpha(to: Constants.NightWave.overlayAlpha, duration: Constants.NightWave.transitionDuration))

        // Block tower placement
        towerPlacement?.selectTowerType(nil)
        towerPalette.deselect()
        towerPalette.setNightMode(true)
    }

    func transitionToDay() {
        guard isNightWave else { return }
        isNightWave = false
        removeRadarNightVisuals()

        let overlay = nightOverlay
        nightOverlay = nil
        nightOverlayShader = nil
        nightHoles.removeAll()

        if let overlay = overlay {
            overlay.removeAllActions()
            overlay.run(SKAction.sequence([
                SKAction.fadeOut(withDuration: Constants.NightWave.transitionDuration),
                SKAction.removeFromParent()
            ]))
        }

        // Restore tower placement
        towerPalette.setNightMode(false)

        // Day = no radar blips. Clear so guns don't keep firing at last-known
        // night positions.
        nightBlips.removeAll()
    }

    func removeRadarNightVisuals() {
        towerPlacement?.towers.forEach {
            $0.component(ofType: RadarComponent.self)?.removeNightVisuals()
        }
        nightBlips.removeAll()
    }

    // MARK: - Night Reveal Shader

    /// Builds the SKShader attached to the night overlay. The shader reads
    /// up to `NightHole.maxHoles` vec4 uniforms (`u_hole_0`…`u_hole_7`)
    /// encoded as `(uv_x, uv_y, uv_radius, strength)` in UV space 0…1
    /// across the sprite, and fades overlay alpha inside each hole. We
    /// avoid `u_sprite_size` (its units differ by backend/device) and
    /// avoid `SKDefaultShading()` (inconsistent for color-only sprites)
    /// in favor of explicit output and `v_color_mix` to honour the
    /// sprite's own alpha fade animation.
    func makeNightOverlayShader() -> SKShader {
        var body = """
        void main() {
            float maxHole = 0.0;
            vec4 h;
            vec2 delta;
            float d;
            float fall;
        """
        for i in 0..<NightHole.maxHoles {
            body += """

                h = u_hole_\(i);
                if (h.w > 0.0) {
                    delta = v_tex_coord - h.xy;
                    // Correct for sprite aspect ratio so the hole stays
                    // roughly circular on a portrait screen.
                    delta.y *= u_aspect;
                    d = length(delta);
                    fall = 1.0 - smoothstep(h.z * 0.35, h.z, d);
                    maxHole = max(maxHole, h.w * fall);
                }
            """
        }
        body += """

            float a = v_color_mix.a * (1.0 - clamp(maxHole, 0.0, 1.0));
            gl_FragColor = vec4(0.0, 0.0, 0.0, a);
        }
        """
        let shader = SKShader(source: body)
        var uniforms: [SKUniform] = (0..<NightHole.maxHoles).map { i in
            SKUniform(name: "u_hole_\(i)", vectorFloat4: SIMD4<Float>(0, 0, 0, 0))
        }
        let aspect: Float = Float(frame.height / max(frame.width, 1))
        uniforms.append(SKUniform(name: "u_aspect", float: aspect))
        shader.uniforms = uniforms
        return shader
    }

    /// Called every frame from the scene update loop. Drops expired holes
    /// and copies the currently active ones into the shader uniforms in
    /// UV space.
    func updateNightHoles(currentTime: TimeInterval) {
        guard isNightWave, let shader = nightOverlayShader else { return }

        // Drop expired holes.
        nightHoles.removeAll { currentTime - $0.spawnTime >= $0.lifetime }

        let width = max(frame.width, 1)
        let height = max(frame.height, 1)

        // Push up to maxHoles into the shader; zero out the rest.
        let active = nightHoles.suffix(NightHole.maxHoles)
        var idx = 0
        for hole in active {
            let strength = hole.strength(at: currentTime)
            shader.uniforms[idx].vectorFloat4Value = SIMD4<Float>(
                Float(hole.position.x / width),
                Float(hole.position.y / height),
                Float(hole.radius / width),
                strength
            )
            idx += 1
        }
        while idx < NightHole.maxHoles {
            shader.uniforms[idx].vectorFloat4Value = SIMD4<Float>(repeating: 0)
            idx += 1
        }
    }

    /// Returns whether the given world-space point is within any active radar's coverage zone.
    /// Only meaningful during night waves; returns true during day.
    func isPositionInRadarCoverage(_ point: CGPoint) -> Bool {
        guard isNightWave else { return true }
        for (radarPos, rangeSq) in activeRadars {
            let dx = point.x - radarPos.x
            let dy = point.y - radarPos.y
            if dx * dx + dy * dy <= rangeSq {
                return true
            }
        }
        return false
    }

    // MARK: - Game Flow

    func showMainMenu() {
        currentPhase = .mainMenu
        hudNode?.isHidden = true
        towerPalette.removeUI()
        startWaveButton?.isHidden = true
        speedButton?.isHidden = true
        settingsButton?.isHidden = true

        let overlay = SKNode()
        overlay.name = "mainMenuOverlay"
        overlay.zPosition = 100
        addChild(overlay)

        // Illustrated edge-to-edge battlefield backdrop behind the sunlit steel menu card
        let baseBg = SKSpriteNode(
            color: Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 0.78, alpha: 1.0),
            size: frame.size
        )
        baseBg.position = CGPoint(x: frame.midX, y: frame.midY)
        baseBg.zPosition = -2
        overlay.addChild(baseBg)

        if UIImage(named: "level1_map") != nil {
            let mapTex = SKTexture(imageNamed: "level1_map")
            let aspect = mapTex.size().height / max(mapTex.size().width, 1)
            let mapHeight = frame.width * aspect
            let mapSprite = SKSpriteNode(texture: mapTex, size: CGSize(width: frame.width, height: mapHeight))
            mapSprite.position = CGPoint(x: frame.midX, y: frame.midY)
            mapSprite.zPosition = -1
            overlay.addChild(mapSprite)

            let mapTop = frame.midY + mapHeight / 2
            let mapBottom = frame.midY - mapHeight / 2
            if UIImage(named: "level1_top_forest") != nil {
                let topTex = SKTexture(imageNamed: "level1_top_forest")
                let topAspect = topTex.size().height / max(topTex.size().width, 1)
                let topHeight = max(frame.height - mapTop + 8, frame.width * topAspect)
                let topSprite = SKSpriteNode(texture: topTex, size: CGSize(width: frame.width, height: topHeight))
                topSprite.anchorPoint = CGPoint(x: 0.5, y: 0.0)
                topSprite.position = CGPoint(x: frame.midX, y: mapTop - 4)
                topSprite.zPosition = -0.8
                overlay.addChild(topSprite)
            }
            if UIImage(named: "level1_bottom_hq") != nil {
                let botTex = SKTexture(imageNamed: "level1_bottom_hq")
                let botAspect = botTex.size().height / max(botTex.size().width, 1)
                let botHeight = max(mapBottom + 8, frame.width * botAspect)
                let botSprite = SKSpriteNode(texture: botTex, size: CGSize(width: frame.width, height: botHeight))
                botSprite.anchorPoint = CGPoint(x: 0.5, y: 1.0)
                botSprite.position = CGPoint(x: frame.midX, y: mapBottom + 4)
                botSprite.zPosition = -0.8
                overlay.addChild(botSprite)
            }
        }

        let bg = SKSpriteNode(color: Constants.UIPalette.backdrop.withAlphaComponent(0.32), size: frame.size)
        bg.position = CGPoint(x: frame.midX, y: frame.midY)
        bg.zPosition = 0
        overlay.addChild(bg)

        let cardPanel = makeTacticalPanel(size: CGSize(width: min(frame.width - 48, 320), height: 288), cornerRadius: 16)
        cardPanel.position = CGPoint(x: frame.midX, y: frame.midY)
        cardPanel.zPosition = 1
        overlay.addChild(cardPanel)

        let title = Self.makeCelShadedTitleSprite(
            "PVO DEFENSE",
            fontSize: 24,
            color: Constants.UIPalette.textPrimary,
            kern: 1.2,
            withInkStroke: false
        )
        title.position = CGPoint(x: frame.midX, y: frame.midY + 108)
        title.zPosition = 2
        overlay.addChild(title)

        let subtitle = SKLabelNode(fontNamed: Constants.UIPalette.fontRegular)
        subtitle.text = "AIR DEFENSE COMMAND"
        subtitle.fontSize = 11
        subtitle.fontColor = Constants.UIPalette.shaded(Constants.UIPalette.textPrimary, factor: 0.86, alpha: 1.0)
        subtitle.position = CGPoint(x: frame.midX, y: frame.midY + 64)
        subtitle.zPosition = 2
        overlay.addChild(subtitle)

        // Stars counter (dedicated cel-shaded star sprite + count)
        let stars = CampaignManager.shared.totalStars()
        if stars > 0 {
            let starsRow = SKNode()
            starsRow.position = CGPoint(x: frame.midX, y: frame.midY + 34)
            starsRow.zPosition = 2

            let starSize: CGFloat = 17
            let starPad: CGFloat = max(2.0, starSize * 0.12)
            let starSprite = SKSpriteNode(
                texture: Self.renderStarIcon(filled: true, size: starSize, inSocket: false),
                size: CGSize(width: starSize + starPad * 2, height: starSize + starPad * 2)
            )
            let starsLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            starsLabel.text = "\(stars) EARNED"
            starsLabel.fontSize = 12
            starsLabel.fontColor = Constants.UIPalette.accentGold
            starsLabel.horizontalAlignmentMode = .left
            starsLabel.verticalAlignmentMode = .center

            let gap: CGFloat = 5
            let rowWidth = starSize + gap + starsLabel.frame.width
            starSprite.position = CGPoint(x: -rowWidth / 2 + starSize / 2, y: 0)
            starsLabel.position = CGPoint(x: -rowWidth / 2 + starSize + gap, y: 0)
            starsRow.addChild(starSprite)
            starsRow.addChild(starsLabel)
            overlay.addChild(starsRow)
        }

        // Campaign button (Primary CTA)
        let campaignPair = makeTacticalButton(
            title: "CAMPAIGN",
            role: .primary,
            size: CGSize(width: 224, height: 48),
            name: "campaignButton",
            fontSize: 16,
            cornerRadius: 10
        )
        campaignPair.button.position = CGPoint(x: frame.midX, y: frame.midY - 22)
        campaignPair.button.zPosition = 3
        overlay.addChild(campaignPair.button)

        // Endless button (Secondary olive-slate CTA)
        let endlessPair = makeTacticalButton(
            title: "ENDLESS MODE",
            role: .secondary,
            size: CGSize(width: 224, height: 48),
            name: "startGameButton",
            fontSize: 15,
            cornerRadius: 10
        )
        endlessPair.button.position = CGPoint(x: frame.midX, y: frame.midY - 84)
        endlessPair.button.zPosition = 3
        overlay.addChild(endlessPair.button)

    }

    // MARK: - Pre-placed Towers

    func placePrePlacedTowers() {
        guard let towerPlacement else { return }
        for def in selectedLevel.prePlacedTowers {
            let footprint = def.type.footprint
            guard gridMap.canPlaceTower(atRow: def.row, col: def.col, footprint: footprint) else { continue }
            let worldPos = gridMap.worldPosition(forRow: def.row, col: def.col, footprint: footprint)
            let tower = TowerEntity(towerType: def.type, at: (def.row, def.col), worldPosition: worldPos)
            if let cell = gridMap.cell(atRow: def.row, col: def.col),
               cell.terrain == .highGround,
               let stats = tower.component(ofType: TowerStatsComponent.self) {
                stats.range *= Constants.TerrainZone.highGroundRangeMultiplier
            }
            gridMap.placeTower(ObjectIdentifier(tower), atRow: def.row, col: def.col, footprint: footprint)
            if let spriteNode = tower.component(ofType: SpriteComponent.self)?.spriteNode {
                spriteNode.removeFromParent()
                addChild(spriteNode)
            }
            towerPlacement.towers.append(tower)
            entities.append(tower)
        }
    }

    // MARK: - Level Selection

    func showLevelSelect() {
        enumerateChildNodes(withName: "//mainMenuOverlay") { node, _ in
            node.removeFromParent()
        }
        resetLevelSelectState()

        let overlay = SKNode()
        overlay.name = "levelSelectOverlay"
        overlay.zPosition = 100
        addChild(overlay)

        let bg = SKSpriteNode(
            color: Constants.UIPalette.shaded(Constants.UIPalette.surfacePanel, factor: 0.82, alpha: 1.0),
            size: frame.size
        )
        bg.position = CGPoint(x: frame.midX, y: frame.midY)
        bg.zPosition = 0
        overlay.addChild(bg)

        let title = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
        title.text = "CAMPAIGN"
        title.fontSize = 24
        title.fontColor = Constants.UIPalette.textPrimary
        title.position = CGPoint(x: frame.midX, y: frame.height - 46 - safeTop)
        title.zPosition = 3
        overlay.addChild(title)

        let campaign = CampaignManager.shared
        let levels = campaign.levels
        let cardHeight: CGFloat = 48
        let spacing: CGFloat = 8
        let topY = frame.height - 86 - safeTop
        let bottomY = max(safeBottom + 84, 84)
        let viewportHeight = max(120, topY - bottomY)
        let startY = topY - cardHeight / 2
        let contentHeight = CGFloat(levels.count) * cardHeight + CGFloat(max(0, levels.count - 1)) * spacing

        levelSelectViewportTop = topY
        levelSelectViewportBottom = bottomY
        levelSelectMaxScrollOffset = max(0, contentHeight - viewportHeight)

        let cropNode = SKCropNode()
        cropNode.zPosition = 1
        overlay.addChild(cropNode)

        let maskRect = CGRect(x: 20, y: bottomY, width: frame.width - 40, height: viewportHeight)
        let mask = SKShapeNode(rect: maskRect)
        mask.fillColor = .white
        mask.strokeColor = .clear
        cropNode.maskNode = mask

        let content = SKNode()
        content.name = "levelSelectContent"
        cropNode.addChild(content)
        levelSelectContentNode = content

        for (i, level) in levels.enumerated() {
            let y = startY - CGFloat(i) * (cardHeight + spacing)
            let unlocked = campaign.isUnlocked(level.id)
            let completed = campaign.isCompleted(level.id)
            let stars = campaign.stars(for: level.id)

            let cardSize = CGSize(width: frame.width - 40, height: cardHeight)
            let card = SKSpriteNode(color: .clear, size: cardSize)
            card.position = CGPoint(x: frame.midX, y: y)
            card.name = unlocked ? "levelCard_\(i)" : nil
            content.addChild(card)

            let cardBg = SKShapeNode(rectOf: cardSize, cornerRadius: 9)
            cardBg.fillColor = unlocked
                ? Constants.UIPalette.surfaceControl
                : Constants.UIPalette.shaded(Constants.UIPalette.surfacePanel, factor: 0.68, alpha: 0.85)
            cardBg.strokeColor = unlocked
                ? Constants.UIPalette.borderInk.withAlphaComponent(0.75)
                : Constants.UIPalette.borderInk.withAlphaComponent(0.32)
            cardBg.lineWidth = 1.3
            cardBg.zPosition = 0
            cardBg.name = card.name
            card.addChild(cardBg)

            // Level number
            let numLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            numLabel.text = "\(i + 1)."
            numLabel.fontSize = 14
            numLabel.fontColor = unlocked
                ? Constants.UIPalette.accentPrimaryBright
                : Constants.UIPalette.shaded(Constants.UIPalette.textPrimary, factor: 0.72, alpha: 1.0)
            numLabel.position = CGPoint(x: -card.size.width / 2 + 16, y: unlocked ? 7 : 0)
            numLabel.horizontalAlignmentMode = .left
            numLabel.verticalAlignmentMode = .center
            numLabel.zPosition = 2
            numLabel.name = card.name
            card.addChild(numLabel)

            // Level name
            let nameLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            nameLabel.text = unlocked ? level.name : "LOCKED SECTOR"
            nameLabel.fontSize = 12
            nameLabel.fontColor = unlocked
                ? Constants.UIPalette.textPrimary
                : Constants.UIPalette.shaded(Constants.UIPalette.textPrimary, factor: 0.72, alpha: 1.0)
            nameLabel.position = CGPoint(x: -card.size.width / 2 + 54, y: unlocked ? 7 : 0)
            nameLabel.horizontalAlignmentMode = .left
            nameLabel.verticalAlignmentMode = .center
            nameLabel.zPosition = 2
            nameLabel.name = card.name
            card.addChild(nameLabel)

            // Subtitle
            let subLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontRegular)
            subLabel.text = unlocked ? level.subtitle : ""
            subLabel.fontSize = 9
            subLabel.fontColor = Constants.UIPalette.shaded(Constants.UIPalette.textPrimary, factor: 0.88, alpha: 1.0)
            subLabel.position = CGPoint(x: -card.size.width / 2 + 54, y: -9)
            subLabel.horizontalAlignmentMode = .left
            subLabel.verticalAlignmentMode = .center
            subLabel.zPosition = 2
            subLabel.name = card.name
            card.addChild(subLabel)

            // Stars (3 dedicated star slots for every unlocked level so 0/3, 1/3, 2/3, 3/3 are explicit)
            if unlocked {
                let starRow = Self.makeStarRatingNode(
                    earned: completed ? stars : 0,
                    total: 3,
                    starSize: 22,
                    spacing: 5,
                    name: card.name
                )
                starRow.position = CGPoint(x: card.size.width / 2 - 52, y: 0)
                starRow.zPosition = 2
                card.addChild(starRow)
            } else {
                let lockLabel = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
                lockLabel.text = "LOCKED"
                lockLabel.fontSize = 10
                lockLabel.fontColor = Constants.UIPalette.shaded(Constants.UIPalette.textPrimary, factor: 0.72, alpha: 1.0)
                lockLabel.position = CGPoint(x: card.size.width / 2 - 36, y: 0)
                lockLabel.verticalAlignmentMode = .center
                lockLabel.zPosition = 2
                lockLabel.name = card.name
                card.addChild(lockLabel)
            }
        }

        if levelSelectMaxScrollOffset > 0 {
            let track = SKSpriteNode(
                color: Constants.UIPalette.textPrimary.withAlphaComponent(0.18),
                size: CGSize(width: 3, height: viewportHeight)
            )
            track.position = CGPoint(x: frame.width - 10, y: bottomY + viewportHeight / 2)
            track.zPosition = 2
            overlay.addChild(track)

            let visibleRatio = min(1, viewportHeight / max(viewportHeight, contentHeight))
            let thumbHeight = max(28, viewportHeight * visibleRatio)
            let thumb = SKSpriteNode(
                color: Constants.UIPalette.textPrimary.withAlphaComponent(0.48),
                size: CGSize(width: 4, height: thumbHeight)
            )
            thumb.position = CGPoint(x: track.position.x, y: topY - thumbHeight / 2)
            thumb.zPosition = 3
            overlay.addChild(thumb)
            levelSelectScrollThumb = thumb
        }

        let footerDivider = SKSpriteNode(
            color: Constants.UIPalette.textPrimary.withAlphaComponent(0.18),
            size: CGSize(width: frame.width - 40, height: 1)
        )
        footerDivider.position = CGPoint(x: frame.midX, y: bottomY - 4)
        footerDivider.zPosition = 3
        overlay.addChild(footerDivider)

        // Back button (Secondary olive-slate CTA)
        let backPair = makeTacticalButton(
            title: "BACK",
            role: .secondary,
            size: CGSize(width: 150, height: 44),
            name: "levelSelectBack",
            fontSize: 15,
            cornerRadius: 10
        )
        backPair.button.position = CGPoint(x: frame.midX, y: max(safeBottom + 42, 42))
        backPair.button.zPosition = 3
        overlay.addChild(backPair.button)

        updateLevelSelectScroll(to: 0)
    }

    func resetLevelSelectState() {
        levelSelectContentNode = nil
        levelSelectScrollThumb = nil
        levelSelectScrollOffset = 0
        levelSelectMaxScrollOffset = 0
        levelSelectViewportTop = 0
        levelSelectViewportBottom = 0
        levelSelectTouchStart = nil
        levelSelectLastTouchY = 0
        levelSelectDidScroll = false
    }

    func updateLevelSelectScroll(to offset: CGFloat) {
        let clampedOffset = min(max(offset, 0), levelSelectMaxScrollOffset)
        levelSelectScrollOffset = clampedOffset
        levelSelectContentNode?.position.y = clampedOffset

        guard let thumb = levelSelectScrollThumb else { return }
        let viewportHeight = levelSelectViewportTop - levelSelectViewportBottom
        let travel = max(0, viewportHeight - thumb.size.height)
        let progress = levelSelectMaxScrollOffset > 0 ? clampedOffset / levelSelectMaxScrollOffset : 0
        thumb.position.y = levelSelectViewportTop - thumb.size.height / 2 - travel * progress
    }

    func isPointInsideLevelSelectViewport(_ point: CGPoint) -> Bool {
        point.x >= 20 &&
        point.x <= frame.width - 20 &&
        point.y >= levelSelectViewportBottom &&
        point.y <= levelSelectViewportTop
    }

    func startGame() {
        releasePressedTacticalButton()
        enumerateChildNodes(withName: "//mainMenuOverlay") { node, _ in
            node.removeFromParent()
        }
        enumerateChildNodes(withName: "//levelSelectOverlay") { node, _ in
            node.removeFromParent()
        }
        resetLevelSelectState()

        currentPhase = .build
        endOverlayInputUnlockTime = 0
        clearDebugOverlays()
        score = 0
        dronesDestroyed = 0
        elapsedGameplayTime = 0
        fireControl.reset()

        // Reset game stats for recap
        gameWaveResults.removeAll()
        gameTotalKillsByType.removeAll()
        gameTotalLeakedByType.removeAll()

        // Force-remove night overlay (may still be fading from previous game)
        isNightWave = false
        nightOverlay?.removeAllActions()
        nightOverlay?.removeFromParent()
        nightOverlay = nil
        nightOverlayShader = nil
        nightHoles.removeAll()
        nightBlips.removeAll()

        lives = Constants.TowerDefense.hqLives

        // Reload grid with selected level and refresh terrain tiles
        gridMap.loadLevel(selectedLevel)
        setupGridVisuals()

        // Generate and place settlements
        settlementManager?.removeAll()
        settlementManager = SettlementManager(scene: self)
        if let gridLayer {
            settlementManager?.generateAndPlace(
                on: gridMap,
                gridLayer: gridLayer,
                count: selectedLevel.settlementCount
            )
        }

        economyManager.reset(to: selectedLevel.startingResources)
        waveManager = WaveManager(scene: self, level: selectedLevel)
        towerPlacement.removeAllTowers()
        militaryAidManager.reset()
        synergyManager.reset()

        // Remove any lingering aid overlay
        enumerateChildNodes(withName: "//militaryAidOverlay") { node, _ in
            node.removeFromParent()
        }

        // Clear any existing drones
        for drone in activeDrones {
            removeEntity(drone)
        }
        activeDrones.removeAll()
        activeRockets.removeAll()

        hudNode?.isHidden = false
        towerPalette.setAvailableTowers(selectedLevel.availableTowers)
        towerPalette.instantCooldowns = selectedLevel.instantConveyor
        towerPalette.setup(in: self, safeBottom: safeBottom)
        towerPalette.updateAffordability(resources: economyManager.resources)
        placePrePlacedTowers()
        startWaveButton?.isHidden = false
        speedButton?.isHidden = false
        settingsButton?.isHidden = false

        // Setup ability buttons only for levels that enable them
        abilityManager.removeButtons()
        if selectedLevel.abilitiesEnabled {
            let hasRocketTowers = selectedLevel.availableTowers.contains { $0.magazineCapacity != nil }
            abilityManager.setup(in: self, includeReload: hasRocketTowers)
        }

        gameSpeed = 1.0
        speedLabel?.text = "1x"
        self.speed = gameSpeed
        physicsWorld.speed = gameSpeed

        interWaveCountdown = firstWaveCountdown
        updateStartWaveButton()

        // Show level name for campaign levels, then wave announcement
        if let levelId = selectedCampaignLevelId,
           let campaignLevel = CampaignManager.shared.levels.first(where: { $0.id == levelId }) {
            showLevelNameAnnouncement(name: campaignLevel.name) {
                self.showWaveAnnouncement(wave: self.waveManager.nextWaveNumber())
            }
        } else {
            showWaveAnnouncement(wave: waveManager.nextWaveNumber())
        }
        updateHUD()
    }

    func stopGame() {
        releasePressedTacticalButton()
        currentPhase = .mainMenu
        endOverlayInputUnlockTime = 0
        cancelDrag()
        clearDebugOverlays()
        cleanupOffscreenIndicator()
        transitionToDay()

        for drone in activeDrones {
            removeEntity(drone)
        }
        activeDrones.removeAll()
        activeSwarmClouds.removeAll()

        let transientEntities = entities.filter { $0 is BulletEntity || $0 is MineBombEntity }
        for entity in transientEntities {
            removeEntity(entity)
        }
        activeRockets.removeAll()
        entityIdentifiers.removeAll()
        for entity in entities {
            entityIdentifiers.insert(ObjectIdentifier(entity))
        }

        towerPlacement.removeAllTowers()
        settlementManager?.removeAll()
        fireControl.reset()

        hudNode?.isHidden = true
        towerPalette.removeUI()
        startWaveButton?.isHidden = true
        speedButton?.isHidden = true
        settingsButton?.isHidden = true
        abilityManager.removeButtons()

        gameSpeed = 1.0
        speedLabel?.text = "1x"
        self.speed = 1.0
        physicsWorld.speed = 1.0
    }

    func startCombatPhase() {
        currentPhase = .combat
        startWaveButton?.isHidden = true
        fireControl.reset()
        pendingMissileSpawns = 0
        pendingHarmSpawns = 0
        pendingShahedSpawns = 0

        // Reset wave stats
        let livesAtStart = lives
        waveKills = 0
        waveLeaked = 0
        waveKillsByType.removeAll()
        waveLeakedByType.removeAll()
        waveSettlementHits = 0
        waveTowerKills.removeAll()
        waveTotalSpawned = 0
        // Store lives at wave start to compute loss
        waveLivesAtStart = livesAtStart

        // Repair all towers and replenish magazines at wave start
        towerPlacement.towers.forEach {
            $0.fullRepair()
            $0.stats?.replenishMagazine()
        }

        waveManager.startNextWave()

        // Night wave transition
        if waveManager.isCurrentWaveNight {
            transitionToNight()
        } else {
            transitionToDay()
        }

        updateHUD()
        clearDebugOverlays()
        showDebugWaveInfo()
    }

    func onWaveComplete() {
        currentPhase = .build
        cleanupOffscreenIndicator()
        transitionToDay()
        activeSwarmClouds.removeAll()
        let waveBonus = selectedLevel.waveCompletionBonus
        let settlementIncome = settlementManager?.totalWaveIncome() ?? 0
        economyManager.earn(waveBonus + settlementIncome)

        // Record wave results for game over recap
        let livesLost = waveLivesAtStart - lives
        gameWaveResults.append((wave: waveManager.currentWave, kills: waveKills, leaked: waveLeaked, livesLost: livesLost))
        for (type, count) in waveKillsByType {
            gameTotalKillsByType[type, default: 0] += count
        }
        for (type, count) in waveLeakedByType {
            gameTotalLeakedByType[type, default: 0] += count
        }

        // Deactivate shield if it was active
        if militaryAidManager.isShieldActive {
            militaryAidManager.deactivateShield()
            enumerateChildNodes(withName: "//hqShield") { node, _ in
                node.run(SKAction.sequence([
                    SKAction.fadeOut(withDuration: 0.5),
                    SKAction.removeFromParent()
                ]))
            }
        }

        // Check campaign victory
        if waveManager.isCampaignComplete && selectedCampaignLevelId != nil {
            showCampaignVictory()
            return
        }

        interWaveCountdown = normalWaveCountdown
        startWaveButton?.isHidden = false
        updateStartWaveButton()

        showWaveAnnouncement(wave: waveManager.nextWaveNumber())
        updateHUD()
    }

    func lockEndOverlayInput(now: TimeInterval = CACurrentMediaTime()) {
        endOverlayInputUnlockTime = now + Constants.TowerDefense.endOverlayInputDelay
    }

    func isEndOverlayInputEnabled(at now: TimeInterval = CACurrentMediaTime()) -> Bool {
        now >= endOverlayInputUnlockTime
    }

    func showCampaignVictory() {
        currentPhase = .gameOver  // reuse gameOver phase for blocking input
        cancelDrag()
        lockEndOverlayInput()
        settingsButton?.isHidden = true
        startWaveButton?.isHidden = true
        speedButton?.isHidden = true

        // Award stars
        if let levelId = selectedCampaignLevelId {
            CampaignManager.shared.completeLevel(levelId, remainingHP: lives, maxHP: Constants.TowerDefense.hqLives)
        }
        let stars = CampaignManager.shared.stars(for: selectedCampaignLevelId ?? "")

        let overlay = SKNode()
        overlay.name = "victoryOverlay"
        overlay.zPosition = 100
        addChild(overlay)

        let bg = SKSpriteNode(color: Constants.UIPalette.backdrop.withAlphaComponent(0.56), size: frame.size)
        bg.position = CGPoint(x: frame.midX, y: frame.midY)
        bg.zPosition = 0
        overlay.addChild(bg)

        let hasNextLevel: Bool = {
            guard let currentId = selectedCampaignLevelId,
                  let currentIdx = CampaignManager.shared.levels.firstIndex(where: { $0.id == currentId }) else {
                return false
            }
            return currentIdx + 1 < CampaignManager.shared.levels.count
        }()

        let panelHeight: CGFloat = hasNextLevel ? 372 : 314
        let panel = makeTacticalPanel(size: CGSize(width: min(frame.width - 44, 330), height: panelHeight), cornerRadius: 16)
        panel.position = CGPoint(x: frame.midX, y: frame.midY)
        panel.zPosition = 1
        overlay.addChild(panel)

        let topAnchor = frame.midY + panelHeight / 2

        let title = Self.makeCelShadedTitleSprite(
            "VICTORY",
            fontSize: 28,
            color: Constants.UIPalette.accentPrimaryBright,
            kern: 1.4,
            withInkStroke: false
        )
        title.position = CGPoint(x: frame.midX, y: topAnchor - 38)
        title.zPosition = 2
        overlay.addChild(title)

        let starsNode = Self.makeStarRatingNode(earned: stars, total: 3, starSize: 44, spacing: 12)
        starsNode.position = CGPoint(x: frame.midX, y: topAnchor - 100)
        starsNode.zPosition = 2
        overlay.addChild(starsNode)

        let stats = [
            "SCORE: \(score)",
            "HQ HP: \(lives)/\(Constants.TowerDefense.hqLives)",
            "INTERCEPTED: \(dronesDestroyed)"
        ]
        for (i, text) in stats.enumerated() {
            let label = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
            label.text = text
            label.fontSize = 15
            label.fontColor = Constants.UIPalette.textPrimary
            label.position = CGPoint(x: frame.midX, y: topAnchor - 150 - CGFloat(i * 26))
            label.zPosition = 2
            overlay.addChild(label)
        }

        if hasNextLevel {
            let nextPair = makeTacticalButton(
                title: "NEXT LEVEL",
                role: .primary,
                size: CGSize(width: 216, height: 46),
                name: "victoryNextButton",
                fontSize: 16,
                cornerRadius: 10
            )
            nextPair.button.position = CGPoint(x: frame.midX, y: frame.midY - panelHeight / 2 + 104)
            nextPair.button.zPosition = 3
            overlay.addChild(nextPair.button)

            let menuPair = makeTacticalButton(
                title: "CAMPAIGN",
                role: .secondary,
                size: CGSize(width: 216, height: 46),
                name: "victoryMenuButton",
                fontSize: 15,
                cornerRadius: 10
            )
            menuPair.button.position = CGPoint(x: frame.midX, y: frame.midY - panelHeight / 2 + 46)
            menuPair.button.zPosition = 3
            overlay.addChild(menuPair.button)
        } else {
            let menuPair = makeTacticalButton(
                title: "CAMPAIGN",
                role: .primary,
                size: CGSize(width: 216, height: 46),
                name: "victoryMenuButton",
                fontSize: 16,
                cornerRadius: 10
            )
            menuPair.button.position = CGPoint(x: frame.midX, y: frame.midY - panelHeight / 2 + 52)
            menuPair.button.zPosition = 3
            overlay.addChild(menuPair.button)
        }
    }

    func updateStartWaveButton() {
        let bonus = Int(interWaveCountdown * 2)
        startWaveLabel?.text = "START WAVE"
        if bonus > 0 {
            startWaveBonusGroup?.isHidden = false
            startWaveBonusLabel?.text = "+\(bonus)"
            startWaveLabel?.position = CGPoint(x: -24, y: 1.5)
        } else {
            startWaveBonusGroup?.isHidden = true
            startWaveLabel?.position = CGPoint(x: 8, y: 1.5)
        }
    }

    func showLevelNameAnnouncement(name: String, completion: @escaping () -> Void) {
        let banner = SKNode()
        banner.position = CGPoint(x: frame.width / 2, y: frame.height / 2)
        banner.zPosition = 96
        banner.alpha = 0

        let label = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
        label.text = name.uppercased()
        label.fontSize = 22
        label.fontColor = Constants.UIPalette.accentGold
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center

        let pillWidth = max(210, min(frame.width - 48, label.frame.width + 44))
        let pill = SKShapeNode(rectOf: CGSize(width: pillWidth, height: 48), cornerRadius: 12)
        pill.fillColor = Constants.UIPalette.surfacePrimary.withAlphaComponent(0.90)
        pill.strokeColor = Constants.UIPalette.accentGold.withAlphaComponent(0.70)
        pill.lineWidth = 1.5
        banner.addChild(pill)
        banner.addChild(label)

        addChild(banner)

        let fadeIn = SKAction.fadeIn(withDuration: 0.3)
        let wait = SKAction.wait(forDuration: 1.4)
        let fadeOut = SKAction.fadeOut(withDuration: 0.3)
        let remove = SKAction.removeFromParent()
        banner.run(SKAction.sequence([fadeIn, wait, fadeOut, remove])) {
            completion()
        }
    }

    func showWaveAnnouncement(wave: Int) {
        let banner = SKNode()
        banner.position = CGPoint(x: frame.width / 2, y: frame.height / 2)
        banner.zPosition = 96
        banner.alpha = 0

        let pill = SKShapeNode(rectOf: CGSize(width: 190, height: 46), cornerRadius: 12)
        pill.fillColor = Constants.UIPalette.surfacePrimary.withAlphaComponent(0.86)
        pill.strokeColor = Constants.UIPalette.accentGold.withAlphaComponent(0.65)
        pill.lineWidth = 1.5
        banner.addChild(pill)

        let label = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
        label.text = "WAVE \(wave)"
        label.fontSize = 24
        label.fontColor = Constants.UIPalette.accentGold
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        banner.addChild(label)

        addChild(banner)

        let fadeIn = SKAction.fadeIn(withDuration: 0.25)
        let wait = SKAction.wait(forDuration: 1.0)
        let fadeOut = SKAction.fadeOut(withDuration: 0.25)
        let remove = SKAction.removeFromParent()
        banner.run(SKAction.sequence([fadeIn, wait, fadeOut, remove]))
    }

    func toggleGameSpeed() {
        switch gameSpeed {
        case 1.0:  gameSpeed = 2.0
        case 2.0:  gameSpeed = 4.0
        default:   gameSpeed = 1.0
        }
        switch gameSpeed {
        case 2.0:  speedLabel?.text = "2x"
        case 4.0:  speedLabel?.text = "4x"
        default:   speedLabel?.text = "1x"
        }
        self.speed = gameSpeed
        physicsWorld.speed = gameSpeed
    }
}
