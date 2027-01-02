//
//  TowerPlacementManager.swift
//  PVOGame
//

import SpriteKit

class TowerPlacementManager {
    private weak var scene: InPlaySKScene?
    private(set) var selectedTowerType: TowerType?
    private var previewNode: SKSpriteNode?
    private var previewRangeNode: SKShapeNode?
    private var padHighlightLayer: SKNode?
    private var padHighlightRings: [GridCoord: SKShapeNode] = [:]
    private var snappedPadCoord: GridCoord?
    var towers = [TowerEntity]()

    init(scene: InPlaySKScene) {
        self.scene = scene
    }

    func selectTowerType(_ type: TowerType?) {
        selectedTowerType = type
        clearPreview()
        if let type {
            showPadHighlights(for: type)
        } else {
            clearPadHighlights()
        }
    }

    // MARK: - Soft Watercolor Range & Pad Palette

    static var parchmentColor: UIColor { Constants.UIPalette.textPrimary }
    /// Warm sunlit parchment (R >= G > B) so ground range wash stays cohesive with the warm meadow.
    static var warmParchmentColor: UIColor {
        Constants.UIPalette.shaded(Constants.UIPalette.accentGold, factor: 1.55)
    }
    static var sageNeutralColor: UIColor { Constants.UIPalette.actionNeutral }
    static var inkColor: UIColor { Constants.UIPalette.borderInk }
    static var paleBrassColor: UIColor { Constants.UIPalette.shaded(Constants.UIPalette.accentGold, factor: 1.38) }
    static var midBrassColor: UIColor { Constants.UIPalette.shaded(Constants.UIPalette.accentGold, factor: 1.25) }
    static var mutedRustColor: UIColor { Constants.UIPalette.shaded(Constants.UIPalette.danger, factor: 0.85) }

    /// Soft feathered sunlit radial glow with a gentle luminous inner rim for organic pad affordance.
    private static let softPadGlowTexture: SKTexture = {
        let size = CGSize(width: 128, height: 128)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: 64, y: 64)
            let colors = [
                UIColor(white: 1.0, alpha: 0.36).cgColor,
                UIColor(white: 1.0, alpha: 0.44).cgColor,
                UIColor(white: 1.0, alpha: 0.72).cgColor,
                UIColor(white: 1.0, alpha: 0.24).cgColor,
                UIColor(white: 1.0, alpha: 0.0).cgColor,
            ] as CFArray
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0.0, 0.56, 0.78, 0.90, 1.0]
            ) {
                cg.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: 64, options: [])
            }
        }
        return SKTexture(image: img)
    }()

    static func makeRangeOverlayNode(
        path: CGPath,
        radius: CGFloat,
        onHighGround: Bool,
        isSelectedState: Bool
    ) -> SKShapeNode {
        let root = SKShapeNode(path: path)
        root.lineJoin = .round
        root.lineCap = .round
        root.zPosition = 22

        // Whisper-soft charcoal ink contour keeps LOS hill notches readable over bright sand
        let subtleInk = SKShapeNode(path: path)
        subtleInk.name = "rangeSubtleInk"
        subtleInk.fillColor = .clear
        subtleInk.lineJoin = .round
        subtleInk.lineCap = .round
        subtleInk.zPosition = -2
        root.addChild(subtleInk)

        let softFeather = SKShapeNode(path: path)
        softFeather.name = "rangeSoftFeather"
        softFeather.fillColor = .clear
        softFeather.lineJoin = .round
        softFeather.lineCap = .round
        softFeather.zPosition = -1
        root.addChild(softFeather)

        applyRangeOverlayStyle(
            to: root,
            path: path,
            radius: radius,
            valid: true,
            onHighGround: onHighGround,
            isSelectedState: isSelectedState
        )
        return root
    }

    static func applyRangeOverlayStyle(
        to rangeNode: SKShapeNode,
        path: CGPath?,
        radius: CGFloat,
        valid: Bool,
        onHighGround: Bool,
        isSelectedState: Bool
    ) {
        guard valid else {
            rangeNode.isHidden = true
            return
        }
        rangeNode.isHidden = false
        rangeNode.alpha = 1.0
        if let path {
            rangeNode.path = path
        }
        let activePath = path ?? rangeNode.path
        let subtleInk = rangeNode.childNode(withName: "rangeSubtleInk") as? SKShapeNode
        let softFeather = rangeNode.childNode(withName: "rangeSoftFeather") as? SKShapeNode
        if let activePath {
            subtleInk?.path = activePath
            softFeather?.path = activePath
        }

        let washTint = onHighGround ? paleBrassColor : warmParchmentColor
        subtleInk?.strokeColor = inkColor.withAlphaComponent(isSelectedState ? 0.14 : 0.20)
        subtleInk?.lineWidth = isSelectedState ? 2.8 : 3.4

        softFeather?.strokeColor = washTint.withAlphaComponent(isSelectedState ? 0.08 : 0.12)
        softFeather?.lineWidth = 6.5

        rangeNode.fillColor = washTint.withAlphaComponent(
            isSelectedState ? (onHighGround ? 0.10 : 0.08) : (onHighGround ? 0.16 : 0.13)
        )
        rangeNode.strokeColor = washTint.withAlphaComponent(
            isSelectedState ? (onHighGround ? 0.28 : 0.22) : (onHighGround ? 0.36 : 0.30)
        )
        rangeNode.lineWidth = 1.8
    }

    static func updateRangeOverlayPath(_ rangeNode: SKShapeNode, path: CGPath) {
        rangeNode.path = path
        (rangeNode.childNode(withName: "rangeSubtleInk") as? SKShapeNode)?.path = path
        (rangeNode.childNode(withName: "rangeSoftFeather") as? SKShapeNode)?.path = path
    }

    private func padPulseAction() -> SKAction {
        let fadeDown = SKAction.fadeAlpha(to: 0.72, duration: 1.2)
        fadeDown.timingMode = .easeInEaseOut
        let fadeUp = SKAction.fadeAlpha(to: 1.0, duration: 1.2)
        fadeUp.timingMode = .easeInEaseOut
        return SKAction.repeatForever(SKAction.sequence([fadeDown, fadeUp]))
    }

    func showPadHighlights(for type: TowerType) {
        clearPadHighlights()
        guard let scene, !scene.gridMap.fixedPads.isEmpty else { return }

        let layer = SKNode()
        layer.name = "padHighlightLayer"
        layer.zPosition = 18

        let footprint = type.footprint
        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        for coord in scene.gridMap.fixedPads {
            guard scene.gridMap.canPlaceTower(atRow: coord.row, col: coord.col, footprint: footprint) else {
                continue
            }
            let isHighGround = scene.gridMap.cell(atRow: coord.row, col: coord.col)?.terrain == .highGround
            let glowDiameter: CGFloat = isHighGround ? 54.0 : 62.0
            let worldPos = scene.gridMap.worldPosition(forRow: coord.row, col: coord.col)

            // Soft feathered warm sunlight wash on the sand clearing (readable without hard strokes)
            let highlight = SKShapeNode(circleOfRadius: glowDiameter / 2)
            highlight.position = worldPos
            highlight.fillColor = .clear
            highlight.strokeColor = .clear
            highlight.userData = NSMutableDictionary(dictionary: ["isHighGround": isHighGround])

            let glow = SKSpriteNode(texture: Self.softPadGlowTexture, size: CGSize(width: glowDiameter, height: glowDiameter))
            glow.name = "padGlowSprite"
            glow.color = isHighGround ? Self.midBrassColor : Self.warmParchmentColor
            glow.colorBlendFactor = 1.0
            glow.alpha = isHighGround ? 0.78 : 0.66
            highlight.addChild(glow)

            if !reduceMotion {
                highlight.alpha = 1.0
                highlight.run(padPulseAction(), withKey: "padPulse")
            }
            layer.addChild(highlight)
            padHighlightRings[coord] = highlight

            // Non-pulsing high-ground range bonus pill positioned clear of the rocky rim
            if isHighGround {
                let pillSize = CGSize(width: 48, height: 15)
                let pill = SKShapeNode(rectOf: pillSize, cornerRadius: 7.5)
                pill.fillColor = Constants.UIPalette.surfaceElevated.withAlphaComponent(0.94)
                pill.strokeColor = Self.inkColor
                pill.lineWidth = 1.4
                pill.position = CGPoint(x: worldPos.x, y: worldPos.y + 45)
                pill.zPosition = 2

                let innerRim = SKShapeNode(rectOf: CGSize(width: pillSize.width - 2.4, height: pillSize.height - 2.4), cornerRadius: 6.3)
                innerRim.fillColor = .clear
                innerRim.strokeColor = Self.midBrassColor.withAlphaComponent(0.65)
                innerRim.lineWidth = 0.9
                innerRim.zPosition = 1
                pill.addChild(innerRim)

                let badge = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
                badge.text = "+20% RNG"
                badge.fontSize = 8.5
                badge.fontColor = Self.paleBrassColor
                badge.verticalAlignmentMode = .center
                badge.horizontalAlignmentMode = .center
                badge.zPosition = 2
                pill.addChild(badge)
                layer.addChild(pill)
            }
        }

        scene.addChild(layer)
        padHighlightLayer = layer
    }

    func setSnappedPad(_ coord: GridCoord?) {
        guard coord != snappedPadCoord else { return }
        if let prev = snappedPadCoord, let prevRing = padHighlightRings[prev] {
            let isHG = prevRing.userData?["isHighGround"] as? Bool ?? false
            (prevRing.childNode(withName: "padGlowSprite") as? SKSpriteNode)?.alpha = isHG ? 0.78 : 0.66
            prevRing.setScale(1.0)
            if !UIAccessibility.isReduceMotionEnabled {
                prevRing.run(padPulseAction(), withKey: "padPulse")
            }
        }
        snappedPadCoord = coord
        if let coord, let ring = padHighlightRings[coord] {
            ring.removeAction(forKey: "padPulse")
            ring.alpha = 1.0
            (ring.childNode(withName: "padGlowSprite") as? SKSpriteNode)?.alpha = 0.95
            ring.setScale(UIAccessibility.isReduceMotionEnabled ? 1.0 : 1.08)
        }
    }

    func clearPadHighlights() {
        snappedPadCoord = nil
        padHighlightRings.removeAll()
        padHighlightLayer?.removeFromParent()
        padHighlightLayer = nil
    }

    func clearPreview() {
        previewNode?.removeFromParent()
        previewNode = nil
        previewRangeNode?.removeFromParent()
        previewRangeNode = nil
    }

    @discardableResult
    func placeTower(at gridPos: (row: Int, col: Int), economy: EconomyManager) -> TowerEntity? {
        guard let scene, let type = selectedTowerType else { return nil }
        let footprint = type.footprint
        let anchor = clampedAnchor(from: gridPos, footprint: footprint, in: scene.gridMap)
        guard scene.gridMap.canPlaceTower(atRow: anchor.row, col: anchor.col, footprint: footprint) else { return nil }
        guard economy.canAfford(type.cost) else { return nil }

        let worldPos = scene.gridMap.worldPosition(forRow: anchor.row, col: anchor.col, footprint: footprint)
        let tower = TowerEntity(towerType: type, at: (anchor.row, anchor.col), worldPosition: worldPos)

        // Terrain zone bonus: high ground gives +20% range
        if let cell = scene.gridMap.cell(atRow: anchor.row, col: anchor.col),
           cell.terrain == .highGround,
           let stats = tower.component(ofType: TowerStatsComponent.self) {
            stats.range *= Constants.TerrainZone.highGroundRangeMultiplier
        }

        scene.gridMap.placeTower(ObjectIdentifier(tower), atRow: anchor.row, col: anchor.col, footprint: footprint)
        economy.spend(type.cost)

        if let spriteNode = tower.component(ofType: SpriteComponent.self)?.spriteNode {
            spriteNode.removeFromParent()
            scene.addChild(spriteNode)
        }
        towers.append(tower)
        scene.entities.append(tower)
        clearPreview()

        // Trigger placement animation (bounce + radar spin / EW pulse start)
        tower.component(ofType: TowerAnimationComponent.self)?.onTowerPlaced()

        return tower
    }

    func sellTower(_ tower: TowerEntity, economy: EconomyManager) {
        guard let gridPos = tower.component(ofType: GridPositionComponent.self),
              let stats = tower.stats else { return }

        economy.earn(stats.sellValue)
        scene?.gridMap.removeTower(atRow: gridPos.row, col: gridPos.col,
                                   footprint: (rows: gridPos.rowSpan, cols: gridPos.colSpan))
        tower.component(ofType: RadarComponent.self)?.removeNightVisuals()
        tower.component(ofType: SpriteComponent.self)?.spriteNode.removeFromParent()
        tower.hideRangeIndicator()
        towers.removeAll { $0 === tower }
        if let idx = scene?.entities.firstIndex(of: tower) {
            scene?.entities.remove(at: idx)
        }
    }

    func removeAllTowers() {
        for tower in towers {
            if let gridPos = tower.component(ofType: GridPositionComponent.self) {
                scene?.gridMap.removeTower(atRow: gridPos.row, col: gridPos.col,
                                           footprint: (rows: gridPos.rowSpan, cols: gridPos.colSpan))
            }
            tower.component(ofType: RadarComponent.self)?.removeNightVisuals()
            tower.component(ofType: SpriteComponent.self)?.spriteNode.removeFromParent()
            tower.hideRangeIndicator()
        }
        towers.removeAll()
        clearPadHighlights()
    }

    // MARK: - Drag Preview

    private static let radiiSampleCount = 72

    /// Current polar radii of the drag range shape (for smooth interpolation).
    private var currentRadii: [CGFloat] = []
    /// Live finger target updated continuously during freeform detach catch-up glide.
    private var freeformTarget: CGPoint = .zero

    /// Builds a composite ghost sprite using the tower's actual base + turret artwork,
    /// soft contact shadow, footprint ring, and an invalid X badge (never a raw colored square).
    private func buildDragGhostSprite(type: TowerType) -> SKSpriteNode {
        let cellBase: CGFloat = Constants.SpriteSize.towerBase
        let visualScale: CGFloat = cellBase / 38.0
        let footprint = type.footprint
        let footprintSize = CGSize(
            width: cellBase * CGFloat(footprint.cols),
            height: cellBase * CGFloat(footprint.rows)
        )
        let towerTex = AnimationTextureCache.shared.towerTextures[type]
        let renderSize: CGSize
        if let overrideSize = towerTex?.baseRenderSize {
            renderSize = CGSize(width: overrideSize.width * visualScale, height: overrideSize.height * visualScale)
        } else {
            renderSize = footprintSize
        }

        let root = SKSpriteNode(color: .clear, size: renderSize)

        let ring: SKShapeNode
        let ringInk: SKShapeNode
        if footprint.rows == 1 && footprint.cols == 1 {
            let r = max(renderSize.width, renderSize.height) * 0.56
            ring = SKShapeNode(circleOfRadius: r)
            ringInk = SKShapeNode(circleOfRadius: r)
        } else {
            let rectSize = CGSize(width: footprintSize.width + 6, height: footprintSize.height + 6)
            ring = SKShapeNode(rectOf: rectSize, cornerRadius: 8)
            ringInk = SKShapeNode(rectOf: rectSize, cornerRadius: 8)
        }
        ringInk.name = "ghostFootprintInk"
        ringInk.fillColor = .clear
        ringInk.zPosition = -3
        root.addChild(ringInk)

        ring.name = "ghostFootprintRing"
        ring.zPosition = -2
        root.addChild(ring)

        let shadowSize = CGSize(width: renderSize.width * 1.15, height: renderSize.height * 1.15)
        let shadow = SKSpriteNode(texture: TowerEntity.softShadowTexture, size: shadowSize)
        shadow.position = CGPoint(x: 2.0, y: -3.0)
        shadow.zPosition = -1
        root.addChild(shadow)

        if let baseTex = towerTex?.base {
            let base = SKSpriteNode(texture: baseTex, size: renderSize)
            base.name = "ghostBaseSprite"
            base.zPosition = 0
            root.addChild(base)
        } else {
            let fallback = SKSpriteNode(color: Constants.UIPalette.surfaceControl, size: renderSize)
            fallback.name = "ghostBaseSprite"
            fallback.zPosition = 0
            root.addChild(fallback)
        }

        if let turretTex = towerTex?.turret {
            let turretSize = CGSize(
                width: towerTex!.turretSize.width * visualScale,
                height: towerTex!.turretSize.height * visualScale
            )
            let turret = SKSpriteNode(texture: turretTex, size: turretSize)
            turret.name = "ghostTurretSprite"
            turret.anchorPoint = towerTex!.turretAnchor
            turret.position = CGPoint(
                x: towerTex!.turretPosition.x * visualScale,
                y: towerTex!.turretPosition.y * visualScale
            )
            turret.zPosition = 2
            root.addChild(turret)
        }

        // Stenciled field-manual "no-go" X stamp (non-color cue, hidden when valid)
        let badge = SKShapeNode(circleOfRadius: 9.5)
        badge.name = "ghostInvalidBadge"
        badge.fillColor = Constants.UIPalette.surfacePrimary.withAlphaComponent(0.95)
        badge.strokeColor = Self.inkColor
        badge.lineWidth = 1.6
        badge.position = CGPoint(x: renderSize.width * 0.36, y: renderSize.height * 0.36)
        badge.zPosition = 4
        let xPath = CGMutablePath()
        xPath.move(to: CGPoint(x: -3.8, y: -3.8))
        xPath.addLine(to: CGPoint(x: 3.8, y: 3.8))
        xPath.move(to: CGPoint(x: 3.8, y: -3.8))
        xPath.addLine(to: CGPoint(x: -3.8, y: 3.8))
        let xMark = SKShapeNode(path: xPath)
        xMark.strokeColor = Constants.UIPalette.dangerBright
        xMark.lineWidth = 1.8
        xMark.lineCap = .round
        badge.addChild(xMark)
        badge.isHidden = true
        root.addChild(badge)

        return root
    }

    private func applyGhostStyle(to sprite: SKSpriteNode, valid: Bool, onHighGround: Bool) {
        let base = sprite.childNode(withName: "ghostBaseSprite") as? SKSpriteNode
        let turret = sprite.childNode(withName: "ghostTurretSprite") as? SKSpriteNode
        let ring = sprite.childNode(withName: "ghostFootprintRing") as? SKShapeNode
        let ringInk = sprite.childNode(withName: "ghostFootprintInk") as? SKShapeNode
        let invalidBadge = sprite.childNode(withName: "ghostInvalidBadge")

        if valid {
            sprite.alpha = onHighGround ? 0.95 : 0.92
            base?.colorBlendFactor = 0
            turret?.colorBlendFactor = 0
            // Keep footprint disc transparent so the painted sand texture shows cleanly under the turret
            let accent = onHighGround ? Self.paleBrassColor : Self.warmParchmentColor
            ring?.strokeColor = accent.withAlphaComponent(onHighGround ? 0.58 : 0.48)
            ring?.fillColor = .clear
            ring?.lineWidth = 1.4
            ringInk?.strokeColor = Self.inkColor.withAlphaComponent(0.20)
            ringInk?.lineWidth = 2.6
            invalidBadge?.isHidden = true
        } else {
            sprite.alpha = 0.78
            base?.color = Self.mutedRustColor
            base?.colorBlendFactor = 0.34
            turret?.color = Self.mutedRustColor
            turret?.colorBlendFactor = 0.34
            ring?.strokeColor = Self.mutedRustColor.withAlphaComponent(0.84)
            ring?.fillColor = Constants.UIPalette.dangerSurface.withAlphaComponent(0.20)
            ring?.lineWidth = 1.8
            ringInk?.strokeColor = Self.inkColor.withAlphaComponent(0.42)
            ringInk?.lineWidth = 3.4
            invalidBadge?.isHidden = false
        }
    }

    /// Create a persistent drag preview. Range overlay sits on the scene at zPosition 22
    /// (below towers, HUD, and dock so it never slices over UI).
    func createDragPreview(type: TowerType, at gridPos: (row: Int, col: Int)) -> (sprite: SKSpriteNode, range: SKShapeNode)? {
        guard let scene else { return nil }
        let footprint = type.footprint
        let anchor = clampedAnchor(from: gridPos, footprint: footprint, in: scene.gridMap)
        let worldPos = scene.gridMap.worldPosition(forRow: anchor.row, col: anchor.col, footprint: footprint)
        let canPlace = scene.gridMap.canPlaceTower(atRow: anchor.row, col: anchor.col, footprint: footprint)
        let affordable = scene.economyManager.canAfford(type.cost)
        let valid = canPlace && affordable
        let onHighGround = scene.gridMap.cell(atRow: anchor.row, col: anchor.col)?.terrain == .highGround

        let sprite = buildDragGhostSprite(type: type)
        sprite.position = worldPos
        sprite.zPosition = 88
        applyGhostStyle(to: sprite, valid: valid, onHighGround: onHighGround)
        scene.addChild(sprite)

        let range = effectiveRange(type: type, gridPos: anchor)
        currentRadii = scene.gridMap.occlusionRadii(
            from: worldPos, radius: range,
            towerOnHighGround: onHighGround,
            sampleCount: Self.radiiSampleCount)

        let path = GridMap.pathFromRadii(currentRadii)
        let rangeNode = Self.makeRangeOverlayNode(
            path: path,
            radius: range,
            onHighGround: onHighGround,
            isSelectedState: false
        )
        rangeNode.position = worldPos
        Self.applyRangeOverlayStyle(
            to: rangeNode,
            path: path,
            radius: range,
            valid: valid,
            onHighGround: onHighGround,
            isSelectedState: false
        )
        scene.addChild(rangeNode)

        setSnappedPad(valid ? GridCoord(row: anchor.row, col: anchor.col) : nil)
        return (sprite, rangeNode)
    }

    /// Create drag preview at an arbitrary world point (when outside any valid pad).
    func createDragPreviewFreeform(type: TowerType, at worldPos: CGPoint) -> (sprite: SKSpriteNode, range: SKShapeNode)? {
        guard let scene else { return nil }
        let sprite = buildDragGhostSprite(type: type)
        sprite.position = worldPos
        sprite.zPosition = 88
        applyGhostStyle(to: sprite, valid: false, onHighGround: false)
        scene.addChild(sprite)

        currentRadii = [CGFloat](repeating: type.baseRange, count: Self.radiiSampleCount)
        let path = GridMap.pathFromRadii(currentRadii)
        let rangeNode = Self.makeRangeOverlayNode(
            path: path,
            radius: type.baseRange,
            onHighGround: false,
            isSelectedState: false
        )
        rangeNode.position = worldPos
        Self.applyRangeOverlayStyle(
            to: rangeNode,
            path: path,
            radius: type.baseRange,
            valid: false,
            onHighGround: false,
            isSelectedState: false
        )
        scene.addChild(rangeNode)

        setSnappedPad(nil)
        return (sprite, rangeNode)
    }

    /// Animate drag preview to a new grid cell. Range morphs smoothly via polar interpolation.
    func updateDragPreview(sprite: SKSpriteNode, range: SKShapeNode,
                           type: TowerType, to gridPos: (row: Int, col: Int),
                           duration: TimeInterval) {
        guard let scene else { return }
        let footprint = type.footprint
        let anchor = clampedAnchor(from: gridPos, footprint: footprint, in: scene.gridMap)
        let worldPos = scene.gridMap.worldPosition(forRow: anchor.row, col: anchor.col, footprint: footprint)
        let canPlace = scene.gridMap.canPlaceTower(atRow: anchor.row, col: anchor.col, footprint: footprint)
        let affordable = scene.economyManager.canAfford(type.cost)
        let valid = canPlace && affordable
        let onHighGround = scene.gridMap.cell(atRow: anchor.row, col: anchor.col)?.terrain == .highGround
        let animDuration = UIAccessibility.isReduceMotionEnabled ? 0.0 : duration

        applyGhostStyle(to: sprite, valid: valid, onHighGround: onHighGround)
        setSnappedPad(valid ? GridCoord(row: anchor.row, col: anchor.col) : nil)

        sprite.removeAllActions()
        if animDuration > 0 {
            let moveAction = SKAction.move(to: worldPos, duration: animDuration)
            moveAction.timingMode = .easeOut
            sprite.run(moveAction)
        } else {
            sprite.position = worldPos
        }

        let newEffective = effectiveRange(type: type, gridPos: anchor)
        let targetRadii = scene.gridMap.occlusionRadii(
            from: worldPos, radius: newEffective,
            towerOnHighGround: onHighGround,
            sampleCount: Self.radiiSampleCount)

        let startRadii = currentRadii
        currentRadii = targetRadii

        Self.applyRangeOverlayStyle(
            to: range,
            path: nil,
            radius: newEffective,
            valid: valid,
            onHighGround: onHighGround,
            isSelectedState: false
        )
        range.removeAllActions()
        if animDuration > 0 {
            let moveRange = SKAction.move(to: worldPos, duration: animDuration)
            moveRange.timingMode = .easeOut
            let count = Self.radiiSampleCount
            let morphAction = SKAction.customAction(withDuration: animDuration) { node, elapsed in
                guard let shapeNode = node as? SKShapeNode else { return }
                let t = min(CGFloat(elapsed) / CGFloat(animDuration), 1.0)
                let eased = 1.0 - (1.0 - t) * (1.0 - t)
                var interpolated = [CGFloat](repeating: 0, count: count)
                for i in 0..<count {
                    interpolated[i] = startRadii[i] + (targetRadii[i] - startRadii[i]) * eased
                }
                let solid = GridMap.pathFromRadii(interpolated)
                Self.updateRangeOverlayPath(shapeNode, path: solid)
            }
            range.run(SKAction.group([moveRange, morphAction]))
        } else {
            range.position = worldPos
            let solid = GridMap.pathFromRadii(targetRadii)
            Self.updateRangeOverlayPath(range, path: solid)
        }
    }

    /// Move drag preview to follow finger when outside any valid pad.
    /// When detaching from a snapped pad (`fromSnapped == true`), smoothly glides from the pad
    /// to the live moving finger target over `duration` instead of teleporting.
    func moveDragPreviewFreeform(
        sprite: SKSpriteNode,
        range: SKShapeNode,
        type: TowerType,
        to worldPos: CGPoint,
        fromSnapped: Bool = false,
        duration: TimeInterval = 0.08
    ) {
        freeformTarget = worldPos
        applyGhostStyle(to: sprite, valid: false, onHighGround: false)
        setSnappedPad(nil)
        Self.applyRangeOverlayStyle(
            to: range,
            path: nil,
            radius: type.baseRange,
            valid: false,
            onHighGround: false,
            isSelectedState: false
        )

        let animDuration = UIAccessibility.isReduceMotionEnabled ? 0.0 : duration
        if fromSnapped && animDuration > 0 {
            let startOffset = CGPoint(x: sprite.position.x - worldPos.x, y: sprite.position.y - worldPos.y)
            currentRadii = [CGFloat](repeating: type.baseRange, count: Self.radiiSampleCount)

            sprite.removeAllActions()
            range.removeAllActions()

            let glideAction = SKAction.customAction(withDuration: animDuration) { [weak self, weak range] node, elapsed in
                guard let self else { return }
                let t = min(CGFloat(elapsed) / CGFloat(animDuration), 1.0)
                let eased = 1.0 - (1.0 - t) * (1.0 - t)
                let remaining = 1.0 - eased
                let pos = CGPoint(
                    x: self.freeformTarget.x + startOffset.x * remaining,
                    y: self.freeformTarget.y + startOffset.y * remaining
                )
                node.position = pos
                range?.position = pos
            }
            sprite.run(glideAction, withKey: "freeformCatchup")
            return
        }

        // If a detach catch-up glide is already running, let it smoothly track the updated `freeformTarget`
        if sprite.action(forKey: "freeformCatchup") != nil {
            return
        }

        sprite.removeAllActions()
        sprite.position = worldPos
        range.removeAllActions()
        range.position = worldPos
        if fromSnapped {
            currentRadii = [CGFloat](repeating: type.baseRange, count: Self.radiiSampleCount)
            let solid = GridMap.pathFromRadii(currentRadii)
            Self.updateRangeOverlayPath(range, path: solid)
        }
    }

    /// Compute the effective range for a tower type at a given grid position.
    private func effectiveRange(type: TowerType, gridPos: (row: Int, col: Int)) -> CGFloat {
        var range = type.baseRange
        if let cell = scene?.gridMap.cell(atRow: gridPos.row, col: gridPos.col),
           cell.terrain == .highGround {
            range *= Constants.TerrainZone.highGroundRangeMultiplier
        }
        return range
    }

    func towerAt(gridPos: (row: Int, col: Int)) -> TowerEntity? {
        towers.first { tower in
            guard let gp = tower.component(ofType: GridPositionComponent.self) else { return false }
            return gp.contains(row: gridPos.row, col: gridPos.col)
        }
    }

    /// Slide a multi-cell footprint inward so it never overflows the grid.
    /// The anchor is the top-left cell of the footprint.
    static func clampedAnchor(row: Int, col: Int,
                              footprint: (rows: Int, cols: Int),
                              in gridMap: GridMap) -> (row: Int, col: Int) {
        let clampedCol = max(0, min(col, gridMap.cols - footprint.cols))
        let clampedRow = max(0, min(row, gridMap.rows - footprint.rows))
        return (clampedRow, clampedCol)
    }

    private func clampedAnchor(from gridPos: (row: Int, col: Int),
                                footprint: (rows: Int, cols: Int),
                                in gridMap: GridMap) -> (row: Int, col: Int) {
        Self.clampedAnchor(row: gridPos.row, col: gridPos.col, footprint: footprint, in: gridMap)
    }
}
