//
//  InPlaySKScene+HUD.swift
//  PVOGame
//

import SpriteKit

extension InPlaySKScene {
    // MARK: - Illustrated Tactical Bevel & Icon Renderer (Kingdom Rush / Iron Marines style)

    static func renderBeveledPlate(
        size: CGSize,
        topColor: UIColor,
        bottomColor: UIColor,
        borderColor: UIColor,
        lipColor: UIColor,
        cornerRadius: CGFloat = 10,
        lipHeight: CGFloat = 3.0,
        withRivets: Bool = false
    ) -> UIImage {
        let shadowPad: CGFloat = 4
        let canvasSize = CGSize(width: size.width + shadowPad * 2, height: size.height + shadowPad * 2)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let outerRect = CGRect(x: shadowPad, y: shadowPad - 1, width: size.width, height: size.height)

            // 1. Soft drop shadow separating HUD from terrain
            cg.saveGState()
            cg.setShadow(
                offset: CGSize(width: 0, height: 2.0),
                blur: 3.5,
                color: Constants.UIPalette.shaded(Constants.UIPalette.backdrop, factor: 0.4, alpha: 0.50).cgColor
            )
            let shadowPath = UIBezierPath(roundedRect: outerRect, cornerRadius: cornerRadius)
            borderColor.setFill()
            shadowPath.fill()
            cg.restoreGState()

            // 2. Dark 3D bottom lip (extrusion)
            let lipPath = UIBezierPath(roundedRect: outerRect, cornerRadius: cornerRadius)
            lipColor.setFill()
            lipPath.fill()

            // 3. Main face slightly shifted up to expose bottom 3D bevel lip
            let faceRect = CGRect(
                x: outerRect.minX + 1.4,
                y: outerRect.minY + 1.4,
                width: outerRect.width - 2.8,
                height: outerRect.height - lipHeight - 1.4
            )
            let faceRadius = max(4, cornerRadius - 1.4)
            let facePath = UIBezierPath(roundedRect: faceRect, cornerRadius: faceRadius)
            cg.saveGState()
            facePath.addClip()
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [topColor.cgColor, bottomColor.cgColor] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: faceRect.minY),
                    end: CGPoint(x: 0, y: faceRect.maxY),
                    options: []
                )
            }
            // Smooth upper-cap specular rim (restricted to top corner arc to avoid side-edge notch)
            let capHeight = min(faceRadius + 2.0, faceRect.height * 0.26)
            let rimRect = CGRect(x: faceRect.minX, y: faceRect.minY, width: faceRect.width, height: capHeight)
            let rimClip = UIBezierPath(rect: rimRect)
            rimClip.addClip()
            let innerRim = UIBezierPath(roundedRect: faceRect.insetBy(dx: 0.7, dy: 0.7), cornerRadius: max(3, faceRadius - 0.7))
            Constants.UIPalette.textPrimary.withAlphaComponent(0.22).setStroke()
            innerRim.lineWidth = 1.4
            innerRim.stroke()
            cg.restoreGState()

            // 4. Crisp cel-shaded dark ink outline matching the 90-degree map art
            borderColor.setStroke()
            let strokePath = UIBezierPath(roundedRect: outerRect.insetBy(dx: 0.8, dy: 0.8), cornerRadius: cornerRadius)
            strokePath.lineWidth = 1.6
            strokePath.stroke()

            // 5. Optional corner steel rivets tying panels & dock to HQ steel roof plates
            if withRivets {
                let inset: CGFloat = 7.0
                let pts = [
                    CGPoint(x: faceRect.minX + inset, y: faceRect.minY + inset),
                    CGPoint(x: faceRect.maxX - inset, y: faceRect.minY + inset),
                    CGPoint(x: faceRect.minX + inset, y: faceRect.maxY - inset),
                    CGPoint(x: faceRect.maxX - inset, y: faceRect.maxY - inset),
                ]
                for p in pts {
                    Constants.UIPalette.borderInk.withAlphaComponent(0.55).setFill()
                    UIBezierPath(ovalIn: CGRect(x: p.x - 1.5, y: p.y - 1.1, width: 3.0, height: 3.0)).fill()
                    Constants.UIPalette.textPrimary.withAlphaComponent(0.28).setFill()
                    UIBezierPath(ovalIn: CGRect(x: p.x - 1.5, y: p.y - 1.7, width: 2.8, height: 2.8)).fill()
                }
            }
        }
    }

    static func renderHudIcon(_ kind: String, size: CGFloat = 20) -> SKTexture {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let outline = Constants.UIPalette.borderInk
            cg.setLineJoin(.round)
            cg.setLineCap(.round)

            switch kind {
            case "dp":
                // Shared golden tactical coin emblem (used in HUD, tower cards, and early-start bonus)
                let r = size * 0.43
                let c = CGPoint(x: size / 2, y: size / 2)
                let coin = UIBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                Constants.UIPalette.accentGold.setFill()
                coin.fill()
                outline.setStroke()
                coin.lineWidth = max(1.1, size * 0.085)
                coin.stroke()
                // Inner bright ring
                let inner = UIBezierPath(ovalIn: CGRect(x: c.x - r * 0.64, y: c.y - r * 0.64, width: r * 1.28, height: r * 1.28))
                Constants.UIPalette.shaded(Constants.UIPalette.accentGold, factor: 1.45, alpha: 0.80).setStroke()
                inner.lineWidth = max(0.8, size * 0.06)
                inner.stroke()
                // Center diamond emblem
                let d = UIBezierPath()
                let dr = r * 0.36
                d.move(to: CGPoint(x: c.x, y: c.y - dr))
                d.addLine(to: CGPoint(x: c.x + dr, y: c.y))
                d.addLine(to: CGPoint(x: c.x, y: c.y + dr))
                d.addLine(to: CGPoint(x: c.x - dr, y: c.y))
                d.close()
                Constants.UIPalette.shaded(Constants.UIPalette.actionAmber, factor: 0.50, alpha: 1.0).setFill()
                d.fill()

            case "hp":
                // Cel-shaded crimson heart (universally readable HP/lives icon)
                let p = UIBezierPath()
                p.move(to: CGPoint(x: size * 0.50, y: size * 0.86))
                p.addCurve(
                    to: CGPoint(x: size * 0.12, y: size * 0.40),
                    controlPoint1: CGPoint(x: size * 0.24, y: size * 0.70),
                    controlPoint2: CGPoint(x: size * 0.12, y: size * 0.56)
                )
                p.addCurve(
                    to: CGPoint(x: size * 0.50, y: size * 0.28),
                    controlPoint1: CGPoint(x: size * 0.12, y: size * 0.18),
                    controlPoint2: CGPoint(x: size * 0.36, y: size * 0.12)
                )
                p.addCurve(
                    to: CGPoint(x: size * 0.88, y: size * 0.40),
                    controlPoint1: CGPoint(x: size * 0.64, y: size * 0.12),
                    controlPoint2: CGPoint(x: size * 0.88, y: size * 0.18)
                )
                p.addCurve(
                    to: CGPoint(x: size * 0.50, y: size * 0.86),
                    controlPoint1: CGPoint(x: size * 0.88, y: size * 0.56),
                    controlPoint2: CGPoint(x: size * 0.76, y: size * 0.70)
                )
                p.close()
                Constants.UIPalette.dangerBright.setFill()
                p.fill()
                outline.setStroke()
                p.lineWidth = 1.5
                p.stroke()
                // Crisp cel-shaded specular highlight on the upper-left lobe
                let hi = UIBezierPath(ovalIn: CGRect(x: size * 0.24, y: size * 0.27, width: size * 0.15, height: size * 0.11))
                Constants.UIPalette.textPrimary.withAlphaComponent(0.55).setFill()
                hi.fill()

            case "wave":
                // Bold cel-shaded tactical wave pennant flag (high readability at small HUD sizes)
                let pole = UIBezierPath()
                pole.move(to: CGPoint(x: size * 0.24, y: size * 0.14))
                pole.addLine(to: CGPoint(x: size * 0.24, y: size * 0.88))

                let flag = UIBezierPath()
                flag.move(to: CGPoint(x: size * 0.26, y: size * 0.18))
                flag.addLine(to: CGPoint(x: size * 0.88, y: size * 0.36))
                flag.addLine(to: CGPoint(x: size * 0.26, y: size * 0.58))
                flag.close()

                Constants.UIPalette.actionAmber.setFill()
                flag.fill()
                outline.setStroke()
                flag.lineWidth = 1.6
                flag.stroke()

                // Crisp top highlight stripe inside the pennant
                let stripe = UIBezierPath()
                stripe.move(to: CGPoint(x: size * 0.34, y: size * 0.28))
                stripe.addLine(to: CGPoint(x: size * 0.68, y: size * 0.36))
                Constants.UIPalette.textPrimary.withAlphaComponent(0.55).setStroke()
                stripe.lineWidth = 1.3
                stripe.stroke()

                // Flagpole in light steel with dark ink backing
                outline.setStroke()
                pole.lineWidth = 3.2
                pole.stroke()
                Constants.UIPalette.textPrimary.setStroke()
                pole.lineWidth = 1.5
                pole.stroke()

            case "callWave":
                // Crisp dark double fast-forward chevrons (>>) matching amber button text
                let path = UIBezierPath()
                for offsetX in [size * 0.20, size * 0.50] {
                    path.move(to: CGPoint(x: offsetX, y: size * 0.22))
                    path.addLine(to: CGPoint(x: offsetX + size * 0.26, y: size * 0.50))
                    path.addLine(to: CGPoint(x: offsetX, y: size * 0.78))
                }
                Constants.UIPalette.actionAmberText.setStroke()
                path.lineWidth = 2.6
                path.stroke()

            default:
                break
            }
        }
        return SKTexture(image: img)
    }

    // MARK: - Unified Tactical UI Builders

    enum TacticalButtonRole {
        case primary
        case secondary
        case hudNeutral
        case destructive
        case amber
    }

    static func tacticalButtonColors(
        for role: TacticalButtonRole
    ) -> (top: UIColor, bottom: UIColor, lip: UIColor, text: UIColor) {
        switch role {
        case .primary:
            return (
                top: Constants.UIPalette.shaded(Constants.UIPalette.accentPrimary, factor: 0.94, alpha: 1.0),
                bottom: Constants.UIPalette.shaded(Constants.UIPalette.accentPrimary, factor: 0.68, alpha: 1.0),
                lip: Constants.UIPalette.shaded(Constants.UIPalette.accentPrimary, factor: 0.44, alpha: 1.0),
                text: Constants.UIPalette.textPrimary
            )
        case .amber:
            return (
                top: Constants.UIPalette.shaded(Constants.UIPalette.actionAmber, factor: 1.08, alpha: 1.0),
                bottom: Constants.UIPalette.shaded(Constants.UIPalette.actionAmber, factor: 0.84, alpha: 1.0),
                lip: Constants.UIPalette.shaded(Constants.UIPalette.actionAmber, factor: 0.55, alpha: 1.0),
                text: Constants.UIPalette.actionAmberText
            )
        case .hudNeutral:
            return (
                top: Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 1.06, alpha: 1.0),
                bottom: Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 0.86, alpha: 1.0),
                lip: Constants.UIPalette.shaded(Constants.UIPalette.actionNeutral, factor: 0.56, alpha: 1.0),
                text: Constants.UIPalette.borderInk
            )
        case .secondary:
            return (
                top: Constants.UIPalette.shaded(Constants.UIPalette.borderSubtle, factor: 1.05, alpha: 0.96),
                bottom: Constants.UIPalette.shaded(Constants.UIPalette.surfaceElevated, factor: 1.05, alpha: 0.97),
                lip: Constants.UIPalette.shaded(Constants.UIPalette.surfacePrimary, factor: 0.72, alpha: 1.0),
                text: Constants.UIPalette.textPrimary
            )
        case .destructive:
            return (
                top: Constants.UIPalette.shaded(Constants.UIPalette.danger, factor: 1.06, alpha: 1.0),
                bottom: Constants.UIPalette.shaded(Constants.UIPalette.danger, factor: 0.78, alpha: 1.0),
                lip: Constants.UIPalette.shaded(Constants.UIPalette.danger, factor: 0.50, alpha: 1.0),
                text: Constants.UIPalette.textPrimary
            )
        }
    }

    func makeTacticalButton(
        title: String,
        role: TacticalButtonRole,
        size: CGSize,
        name: String,
        fontSize: CGFloat = 15,
        cornerRadius: CGFloat = 10
    ) -> (button: SKSpriteNode, label: SKLabelNode) {
        let hitNode = SKSpriteNode(color: .clear, size: size)
        hitNode.name = name

        let colors = Self.tacticalButtonColors(for: role)
        let plateImg = Self.renderBeveledPlate(
            size: size,
            topColor: colors.top,
            bottomColor: colors.bottom,
            borderColor: Constants.UIPalette.borderInk,
            lipColor: colors.lip,
            cornerRadius: cornerRadius,
            lipHeight: 3.2,
            withRivets: false
        )
        let bg = SKSpriteNode(texture: SKTexture(image: plateImg), size: plateImg.size)
        bg.zPosition = 0
        bg.name = name
        hitNode.addChild(bg)

        let label = SKLabelNode(fontNamed: Constants.UIPalette.fontBold)
        label.text = title
        label.fontSize = fontSize
        label.fontColor = colors.text
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: 1.5)
        label.zPosition = 2
        label.name = name
        hitNode.addChild(label)

        return (hitNode, label)
    }

    func makeTacticalPanel(size: CGSize, cornerRadius: CGFloat = 14) -> SKSpriteNode {
        let img = Self.renderBeveledPlate(
            size: size,
            topColor: Constants.UIPalette.shaded(Constants.UIPalette.surfaceElevated, factor: 1.04, alpha: 0.97),
            bottomColor: Constants.UIPalette.shaded(Constants.UIPalette.surfacePrimary, factor: 0.96, alpha: 0.98),
            borderColor: Constants.UIPalette.borderSubtle,
            lipColor: Constants.UIPalette.shaded(Constants.UIPalette.backdrop, factor: 0.85, alpha: 1.0),
            cornerRadius: cornerRadius,
            lipHeight: 4.5,
            withRivets: true
        )
        return SKSpriteNode(texture: SKTexture(image: img), size: img.size)
    }

    // MARK: - HUD

    static func makeVerticalVignetteTexture(topAlpha: CGFloat, bottomAlpha: CGFloat) -> SKTexture {
        let size = CGSize(width: 8, height: 128)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let colors = [
                Constants.UIPalette.backdrop.withAlphaComponent(topAlpha).cgColor,
                Constants.UIPalette.backdrop.withAlphaComponent(bottomAlpha).cgColor,
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0]) {
                ctx.cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: size.height),
                    options: []
                )
            }
        }
        return SKTexture(image: image)
    }

    /// Flat matte translucent pill for read-only HUD status counters (distinct from raised 3D buttons).
    private func makeReadOnlyStatPill(size: CGSize) -> SKShapeNode {
        let pill = SKShapeNode(rectOf: size, cornerRadius: size.height / 2)
        pill.fillColor = Constants.UIPalette.surfacePrimary.withAlphaComponent(0.62)
        pill.strokeColor = Constants.UIPalette.textPrimary.withAlphaComponent(0.16)
        pill.lineWidth = 1.0
        return pill
    }

    func setupHUD() {
        let hud = SKNode()
        hud.zPosition = 95
        addChild(hud)
        hudNode = hud

        // Light atmospheric top gradient keeping the forest canopy bright while anchoring read-only pills
        let hudHeight: CGFloat = 78 + safeTop
        let topVignette = SKSpriteNode(
            texture: Self.makeVerticalVignetteTexture(topAlpha: 0.24, bottomAlpha: 0.0),
            size: CGSize(width: frame.width, height: hudHeight + 12)
        )
        topVignette.position = CGPoint(x: frame.midX, y: frame.height - (hudHeight + 12) / 2)
        topVignette.zPosition = -2
        hud.addChild(topVignette)

        let fontSize: CGFloat = 15
        let fontName = Constants.UIPalette.fontBold
        let yPos = frame.height - safeTop - 16

        // Read-only pill: Resources (shared gold coin icon + value)
        let dpBadge = makeReadOnlyStatPill(size: CGSize(width: 90, height: 28))
        dpBadge.position = CGPoint(x: 16 + 45, y: yPos)
        dpBadge.zPosition = 1
        hud.addChild(dpBadge)

        let dpIcon = SKSpriteNode(texture: Self.renderHudIcon("dp", size: 17), size: CGSize(width: 17, height: 17))
        dpIcon.position = CGPoint(x: -25, y: 0)
        dpIcon.zPosition = 2
        dpBadge.addChild(dpIcon)

        let rLabel = SKLabelNode(fontNamed: fontName)
        rLabel.fontSize = fontSize
        rLabel.fontColor = Constants.UIPalette.accentGold
        rLabel.horizontalAlignmentMode = .center
        rLabel.verticalAlignmentMode = .center
        rLabel.position = CGPoint(x: 10, y: 0)
        rLabel.zPosition = 2
        dpBadge.addChild(rLabel)
        resourceLabel = rLabel

        // Read-only pill: Wave progress (radar reticle + "WAVE X/Y")
        let waveBadge = makeReadOnlyStatPill(size: CGSize(width: 118, height: 28))
        waveBadge.position = CGPoint(x: frame.width / 2, y: yPos)
        waveBadge.zPosition = 1
        hud.addChild(waveBadge)

        let waveIcon = SKSpriteNode(texture: Self.renderHudIcon("wave", size: 18), size: CGSize(width: 18, height: 18))
        waveIcon.position = CGPoint(x: -41, y: 0)
        waveIcon.zPosition = 2
        waveBadge.addChild(waveIcon)

        let wLabel = SKLabelNode(fontNamed: fontName)
        wLabel.fontSize = 14
        wLabel.fontColor = Constants.UIPalette.textPrimary
        wLabel.horizontalAlignmentMode = .center
        wLabel.verticalAlignmentMode = .center
        wLabel.position = CGPoint(x: 9, y: 0)
        wLabel.zPosition = 2
        waveBadge.addChild(wLabel)
        waveLabel = wLabel

        // Read-only pill: HQ HP (crimson armored shield + value)
        let hpBadge = makeReadOnlyStatPill(size: CGSize(width: 74, height: 28))
        hpBadge.position = CGPoint(x: frame.width - 16 - 37, y: yPos)
        hpBadge.zPosition = 1
        hud.addChild(hpBadge)

        let hpIcon = SKSpriteNode(texture: Self.renderHudIcon("hp", size: 17), size: CGSize(width: 17, height: 17))
        hpIcon.position = CGPoint(x: -17, y: 0)
        hpIcon.zPosition = 2
        hpBadge.addChild(hpIcon)

        let lLabel = SKLabelNode(fontNamed: fontName)
        lLabel.fontSize = fontSize
        lLabel.fontColor = Constants.UIPalette.textPrimary
        lLabel.horizontalAlignmentMode = .center
        lLabel.verticalAlignmentMode = .center
        lLabel.position = CGPoint(x: 11, y: 0)
        lLabel.zPosition = 2
        hpBadge.addChild(lLabel)
        livesLabel = lLabel

        // Second row: Pause (UIKit, left), Start Wave + Bonus (center), Speed (right) on one vertical axis
        let controlsY = yPos - 36
        let startPair = makeTacticalButton(
            title: "START WAVE",
            role: .amber,
            size: CGSize(width: 196, height: 36),
            name: "startWaveButton",
            fontSize: 13,
            cornerRadius: 9
        )
        let callIcon = SKSpriteNode(texture: Self.renderHudIcon("callWave", size: 15), size: CGSize(width: 15, height: 15))
        callIcon.position = CGPoint(x: -80, y: 1.5)
        callIcon.zPosition = 2
        callIcon.name = "startWaveButton"
        startPair.button.addChild(callIcon)
        startPair.label.position = CGPoint(x: -24, y: 1.5)

        // Bonus group: recessed dark pill with shared gold coin icon + "+N"
        let bonusGroup = SKNode()
        bonusGroup.position = CGPoint(x: 56, y: 1.5)
        bonusGroup.zPosition = 2
        bonusGroup.name = "startWaveButton"

        let bonusPill = SKShapeNode(rectOf: CGSize(width: 54, height: 21), cornerRadius: 6)
        bonusPill.fillColor = Constants.UIPalette.actionAmberText.withAlphaComponent(0.18)
        bonusPill.strokeColor = Constants.UIPalette.actionAmberText.withAlphaComponent(0.28)
        bonusPill.lineWidth = 1.0
        bonusPill.zPosition = 0
        bonusPill.name = "startWaveButton"
        bonusGroup.addChild(bonusPill)

        let bonusCoin = SKSpriteNode(texture: Self.renderHudIcon("dp", size: 13), size: CGSize(width: 13, height: 13))
        bonusCoin.position = CGPoint(x: -14, y: 0)
        bonusCoin.zPosition = 1
        bonusCoin.name = "startWaveButton"
        bonusGroup.addChild(bonusCoin)

        let bonusLbl = SKLabelNode(fontNamed: fontName)
        bonusLbl.text = "+29"
        bonusLbl.fontSize = 12
        bonusLbl.fontColor = Constants.UIPalette.actionAmberText
        bonusLbl.horizontalAlignmentMode = .left
        bonusLbl.verticalAlignmentMode = .center
        bonusLbl.position = CGPoint(x: -4, y: 0)
        bonusLbl.zPosition = 1
        bonusLbl.name = "startWaveButton"
        bonusGroup.addChild(bonusLbl)

        startPair.button.addChild(bonusGroup)

        startPair.button.position = CGPoint(x: frame.width / 2, y: controlsY)
        startPair.button.zPosition = 96
        startPair.button.isHidden = true
        startPair.button.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.025, duration: 0.75),
            SKAction.scale(to: 1.00, duration: 0.75),
        ])))
        addChild(startPair.button)
        startWaveButton = startPair.button
        startWaveLabel = startPair.label
        startWaveBonusGroup = bonusGroup
        startWaveBonusLabel = bonusLbl

        // Speed toggle button (bright warm steel matching SettingsButton)
        let speedPair = makeTacticalButton(
            title: "1x",
            role: .hudNeutral,
            size: CGSize(width: 44, height: 36),
            name: "speedButton",
            fontSize: 14,
            cornerRadius: 9
        )
        speedPair.button.position = CGPoint(x: frame.width - 16 - 22, y: controlsY)
        speedPair.button.zPosition = 96
        speedPair.button.isHidden = true
        addChild(speedPair.button)
        speedButton = speedPair.button
        speedLabel = speedPair.label
    }

    func updateHUD() {
        let resources = economyManager?.resources ?? 0
        resourceLabel?.text = "\(resources)"
        let currentWave = waveManager?.currentWave ?? 0
        let totalWaves = selectedLevel.waves.count
        if selectedCampaignLevelId != nil, totalWaves > 0 {
            waveLabel?.text = "WAVE \(currentWave)/\(totalWaves)"
        } else {
            waveLabel?.text = "WAVE \(currentWave)"
        }
        livesLabel?.text = "\(lives)"
        towerPalette.updateAffordability(resources: resources)
    }

    // MARK: - Debug Wave Info

    func clearDebugOverlays() {
        debugWaveInfoLabel?.removeFromParent()
        debugWaveInfoLabel = nil
        debugKillLogLabel?.removeFromParent()
        debugKillLogLabel = nil
        debugKillLogLines.removeAll()
    }

    func showDebugWaveInfo() {
        // Hidden in production HUD to keep combat and end-game overlays uncluttered
        debugWaveInfoLabel?.removeFromParent()
        debugWaveInfoLabel = nil
    }

    // MARK: - Debug Kill Log

    func logKill(weapon: String, enemy: String) {
        debugKillLogLines.append("\(weapon) → \(enemy)")
        if debugKillLogLines.count > 12 { debugKillLogLines.removeFirst() }
    }

    func logEnemyReachedTarget(enemy: String, target: String) {
        debugKillLogLines.append("⚠ \(enemy) → \(target)")
        if debugKillLogLines.count > 12 { debugKillLogLines.removeFirst() }
    }

    func updateDebugKillLog() {
        // Hidden in production HUD to avoid overlapping overlays
        debugKillLogLabel?.removeFromParent()
        debugKillLogLabel = nil
    }

    static func droneTypeName(_ drone: AttackDroneEntity) -> String {
        switch drone {
        case is ShahedDroneEntity: return "Shahed"
        case is OrlanDroneEntity: return "Orlan"
        case is KamikazeDroneEntity: return "FPV"
        case is EWDroneEntity: return "EW"
        case is HeavyDroneEntity: return "Heavy"
        case is LancetDroneEntity: return "Lancet"
        case is SwarmDroneEntity: return "Swarm"
        case is CruiseMissileEntity: return "Cruise"
        case is EnemyMissileEntity: return "GRAD"
        case is HarmMissileEntity: return "HARM"
        case is MineLayerDroneEntity: return "Bomber"
        default: return "Drone"
        }
    }

    static func shellTypeName(_ shell: Shell) -> String {
        if let rocket = shell as? RocketEntity {
            switch rocket.imageName {
            case let name where name.contains("sam"): return "S-300"
            case let name where name.contains("interceptor"): return "Patriot"
            case let name where name.contains("pzrk"): return "PZRK"
            default: return "Rocket"
            }
        }
        return "Gun"
    }

    // MARK: - Tower Palette

    func setupTowerPalette() {
        towerPalette.setup(in: self, safeBottom: safeBottom)
    }
}
