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

    /// Builds a sharp 5-pointed military star path (10 vertices alternating outer tips and inner notches).
    private static func makeMilitaryStarPath(
        center: CGPoint,
        outerRadius: CGFloat,
        innerRatio: CGFloat = 0.39
    ) -> (path: UIBezierPath, vertices: [CGPoint]) {
        let innerRadius = outerRadius * innerRatio
        var vertices: [CGPoint] = []
        vertices.reserveCapacity(10)
        let path = UIBezierPath()
        for i in 0..<10 {
            let angle = -CGFloat.pi / 2 + CGFloat(i) * (.pi / 5)
            let r = (i % 2 == 0) ? outerRadius : innerRadius
            let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            vertices.append(pt)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.close()
        path.lineJoinStyle = .miter
        path.miterLimit = 6
        return (path, vertices)
    }

    /// Renders a sharp faceted military star icon: either an empty recessed armor socket ("cutout")
    /// or a 10-facet metallic gold star seated inside that socket (or standalone when `inSocket` is false).
    static func renderStarIcon(filled: Bool, size: CGFloat, inSocket: Bool = true) -> SKTexture {
        let pad: CGFloat = max(2.0, size * 0.12)
        let canvasSize = CGSize(width: size + pad * 2, height: size + pad * 2)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2 + size * 0.02)
            let socketOuterR = size * 0.50

            if inSocket {
                let (socketPath, _) = makeMilitaryStarPath(center: center, outerRadius: socketOuterR)
                let edgeWidth = max(0.65, size * 0.022)

                // Bottom-right outer rim catchlight where top-left light grazes the carved armor lip
                cg.saveGState()
                cg.translateBy(x: max(0.6, size * 0.022), y: max(0.8, size * 0.028))
                UIColor(red: 0.62, green: 0.69, blue: 0.61, alpha: 0.42).setStroke()
                socketPath.lineWidth = max(0.8, size * 0.028)
                socketPath.stroke()
                cg.restoreGState()

                // Deep recessed cavity gradient
                cg.saveGState()
                socketPath.addClip()
                if let cavityGrad = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [
                        UIColor(red: 0.06, green: 0.09, blue: 0.07, alpha: 0.96).cgColor,
                        UIColor(red: 0.13, green: 0.18, blue: 0.14, alpha: 0.92).cgColor,
                    ] as CFArray,
                    locations: [0.0, 1.0]
                ) {
                    cg.drawLinearGradient(
                        cavityGrad,
                        start: CGPoint(x: center.x - socketOuterR * 0.6, y: center.y - socketOuterR),
                        end: CGPoint(x: center.x + socketOuterR * 0.6, y: center.y + socketOuterR),
                        options: []
                    )
                }

                // Physical 3D top-left inner wall shadow cast into the cutout
                let depthX = max(1.0, size * 0.055)
                let depthY = max(1.3, size * 0.075)
                let shiftedShadow = socketPath.copy() as! UIBezierPath
                shiftedShadow.apply(CGAffineTransform(translationX: depthX, y: depthY))
                let innerWall = UIBezierPath()
                innerWall.append(socketPath)
                innerWall.append(shiftedShadow)
                innerWall.usesEvenOddFillRule = true
                UIColor(red: 0.03, green: 0.05, blue: 0.04, alpha: 0.85).setFill()
                innerWall.fill()

                // Subtle bottom-right inner wall catchlight inside the hole
                let shiftedLight = socketPath.copy() as! UIBezierPath
                shiftedLight.apply(CGAffineTransform(translationX: -depthX * 0.55, y: -depthY * 0.55))
                let lowerWall = UIBezierPath()
                lowerWall.append(socketPath)
                lowerWall.append(shiftedLight)
                lowerWall.usesEvenOddFillRule = true
                UIColor(red: 0.28, green: 0.36, blue: 0.29, alpha: 0.42).setFill()
                lowerWall.fill()
                cg.restoreGState()

                // Crisp thin machined edge around the cutout
                UIColor(red: 0.05, green: 0.08, blue: 0.06, alpha: 0.72).setStroke()
                socketPath.lineWidth = edgeWidth
                socketPath.stroke()
            }

            if filled {
                let starOuterR = inSocket ? socketOuterR * 0.80 : size * 0.48
                let (starPath, verts) = makeMilitaryStarPath(center: center, outerRadius: starOuterR)

                // Tight contact shadow seating the star inside the socket
                cg.saveGState()
                cg.setShadow(
                    offset: CGSize(width: max(0.5, size * 0.018), height: max(0.8, size * 0.032)),
                    blur: max(0.9, size * 0.035),
                    color: UIColor(red: 0.03, green: 0.05, blue: 0.04, alpha: 0.72).cgColor
                )
                Constants.UIPalette.accentGold.setFill()
                starPath.fill()
                cg.restoreGState()

                // 10-facet beveled metallic military star lit from top-left
                let lightDir = CGPoint(x: -0.64, y: -0.77)
                for i in 0..<10 {
                    let v1 = verts[i]
                    let v2 = verts[(i + 1) % 10]
                    let facet = UIBezierPath()
                    facet.move(to: center)
                    facet.addLine(to: v1)
                    facet.addLine(to: v2)
                    facet.close()

                    let mid = CGPoint(x: (v1.x + v2.x) * 0.5 - center.x, y: (v1.y + v2.y) * 0.5 - center.y)
                    let len = max(hypot(mid.x, mid.y), 0.001)
                    let dot = (mid.x / len) * lightDir.x + (mid.y / len) * lightDir.y
                    // Alternate facet parity so every arm has a crisp lit half and shaded half
                    let isLitSide = (i % 2 == 0)
                    let shadeT = max(0.0, min(1.0, (dot + 1.0) * 0.5 * 0.55 + (isLitSide ? 0.42 : 0.06)))

                    let r = 0.62 + (0.99 - 0.62) * shadeT
                    let g = 0.42 + (0.86 - 0.42) * shadeT
                    let b = 0.11 + (0.38 - 0.11) * shadeT
                    UIColor(red: r, green: g, blue: b, alpha: 1.0).setFill()
                    facet.fill()
                }

                // Thin bright specular ridge on top-facing arms
                let ridgePath = UIBezierPath()
                for tipIndex in [0, 8] {
                    ridgePath.move(to: center)
                    ridgePath.addLine(to: verts[tipIndex])
                }
                UIColor(red: 1.0, green: 0.96, blue: 0.78, alpha: 0.58).setStroke()
                ridgePath.lineWidth = max(0.55, size * 0.018)
                ridgePath.stroke()

                // Crisp thin dark-bronze etched edge (no heavy black cartoon outline)
                UIColor(red: 0.22, green: 0.15, blue: 0.05, alpha: 0.78).setStroke()
                starPath.lineWidth = max(0.65, size * 0.022)
                starPath.stroke()
            }
        }
        return SKTexture(image: img)
    }

    /// Builds a horizontal row of `total` star slots where the first `earned` are filled gold stars
    /// and the rest are visibly recessed empty sockets.
    static func makeStarRatingNode(
        earned: Int,
        total: Int = 3,
        starSize: CGFloat,
        spacing: CGFloat,
        name: String? = nil
    ) -> SKNode {
        let clampedEarned = max(0, min(earned, total))
        let container = SKNode()
        container.name = name

        let filledTex = renderStarIcon(filled: true, size: starSize)
        let emptyTex = renderStarIcon(filled: false, size: starSize)
        let pad: CGFloat = max(2.0, starSize * 0.12)
        let spriteSize = CGSize(width: starSize + pad * 2, height: starSize + pad * 2)
        let totalWidth = CGFloat(total) * starSize + CGFloat(max(0, total - 1)) * spacing
        let startX = -totalWidth / 2 + starSize / 2

        for i in 0..<total {
            let isFilled = i < clampedEarned
            let node = SKSpriteNode(texture: isFilled ? filledTex : emptyTex, size: spriteSize)
            node.position = CGPoint(x: startX + CGFloat(i) * (starSize + spacing), y: 0)
            node.name = name ?? (isFilled ? "starFilled_\(i)" : "starEmpty_\(i)")
            container.addChild(node)
        }
        return container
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
                top: Constants.UIPalette.shaded(Constants.UIPalette.surfaceControl, factor: 1.05, alpha: 1.0),
                bottom: Constants.UIPalette.shaded(Constants.UIPalette.surfaceControl, factor: 0.84, alpha: 1.0),
                lip: Constants.UIPalette.shaded(Constants.UIPalette.surfaceControl, factor: 0.52, alpha: 1.0),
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

    /// Renders a hand-painted cel-shaded 9-slice button plate for modal `.primary` and `.secondary` buttons.
    /// Compact `.hudNeutral` controls use clean procedural beveled plates so small 36pt icons stay uncluttered.
    static func renderPaintedButtonPlate(role: TacticalButtonRole, size: CGSize, pressed: Bool = false) -> UIImage {
        let assetName: String?
        switch role {
        case .primary:    assetName = "ui_button_primary"
        case .secondary:  assetName = "ui_button_secondary"
        case .hudNeutral, .amber, .destructive: assetName = nil
        }

        guard let name = assetName,
              let raw = UIImage(named: name),
              let srcCG = raw.cgImage else {
            let colors = tacticalButtonColors(for: role)
            return renderBeveledPlate(
                size: size,
                topColor: pressed ? Constants.UIPalette.shaded(colors.top, factor: 0.88) : colors.top,
                bottomColor: pressed ? Constants.UIPalette.shaded(colors.bottom, factor: 0.88) : colors.bottom,
                borderColor: Constants.UIPalette.borderInk,
                lipColor: colors.lip,
                cornerRadius: 9,
                lipHeight: pressed ? 1.4 : 3.0,
                withRivets: false
            )
        }

        let shadowPad: CGFloat = 4
        let canvasSize = CGSize(width: size.width + shadowPad * 2, height: size.height + shadowPad * 2)
        let imgW = CGFloat(srcCG.width)
        let imgH = CGFloat(srcCG.height)

        // Source pixel cap insets (480x184) covering the chamfered bezel + lip
        let srcL: CGFloat = 78
        let srcR: CGFloat = 78
        let srcT: CGFloat = 48
        let srcB: CGFloat = 54

        // Destination cap sizes scaled proportionally to button height so corners stay sharp & square-safe
        let scale = min(0.24, (size.height * 0.34) / srcT)
        let dstL = min(srcL * scale, size.width * 0.34)
        let dstR = min(srcR * scale, size.width * 0.34)
        let dstT = min(srcT * scale, size.height * 0.38)
        let dstB = min(srcB * scale, size.height * 0.42)

        let srcXs: [CGFloat] = [0, srcL, imgW - srcR, imgW]
        let srcYs: [CGFloat] = [0, srcT, imgH - srcB, imgH]
        let dstXs: [CGFloat] = [shadowPad, shadowPad + dstL, shadowPad + size.width - dstR, shadowPad + size.width]
        let dstYs: [CGFloat] = [shadowPad - 1, shadowPad - 1 + dstT, shadowPad - 1 + size.height - dstB, shadowPad - 1 + size.height]

        let plateOnly = UIGraphicsImageRenderer(size: canvasSize).image { _ in
            for row in 0..<3 {
                for col in 0..<3 {
                    let sRect = CGRect(
                        x: srcXs[col],
                        y: srcYs[row],
                        width: srcXs[col + 1] - srcXs[col],
                        height: srcYs[row + 1] - srcYs[row]
                    )
                    let dRect = CGRect(
                        x: dstXs[col],
                        y: dstYs[row],
                        width: dstXs[col + 1] - dstXs[col],
                        height: dstYs[row + 1] - dstYs[row]
                    )
                    if sRect.width > 0, sRect.height > 0, dRect.width > 0, dRect.height > 0,
                       let tile = srcCG.cropping(to: sRect) {
                        UIImage(cgImage: tile).draw(in: dRect)
                    }
                }
            }
        }

        return UIGraphicsImageRenderer(size: canvasSize).image { ctx in
            let cg = ctx.cgContext
            cg.saveGState()
            if !pressed {
                cg.setShadow(
                    offset: CGSize(width: 0, height: 2.0),
                    blur: 3.5,
                    color: Constants.UIPalette.shaded(Constants.UIPalette.backdrop, factor: 0.4, alpha: 0.48).cgColor
                )
            }
            plateOnly.draw(at: .zero, blendMode: .normal, alpha: 1.0)
            if pressed {
                cg.setBlendMode(.sourceAtop)
                UIColor(white: 0.0, alpha: 0.22).setFill()
                cg.fill(CGRect(origin: .zero, size: canvasSize))
            }
            cg.restoreGState()
        }
    }

    /// Creates a cel-shaded attributed string with tight dark-ink shadow (and optional outline for large titles)
    /// so typography sits physically inside the hand-painted military armor aesthetic.
    static func makeCelShadedTitleAttributed(
        _ text: String,
        fontName: String = Constants.UIPalette.fontBold,
        fontSize: CGFloat,
        color: UIColor,
        kern: CGFloat = 0.8,
        withInkStroke: Bool = false
    ) -> NSAttributedString {
        let font = UIFont(name: fontName, size: fontSize) ?? .boldSystemFont(ofSize: fontSize)
        let shadow = NSShadow()
        shadow.shadowColor = Constants.UIPalette.borderInk.withAlphaComponent(0.65)
        shadow.shadowOffset = CGSize(width: 0, height: 1.2)
        shadow.shadowBlurRadius = 1.0

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .kern: kern,
            .shadow: shadow,
        ]
        return NSAttributedString(string: text, attributes: attrs)
    }

    /// Renders a cel-shaded title into an SKSpriteNode via UIKit drawing (avoids SpriteKit's
    /// SKLabelNode.attributedText glyph-atlas skew/clipping bug with strokeWidth + shadow).
    static func makeCelShadedTitleSprite(
        _ text: String,
        fontName: String = Constants.UIPalette.fontBold,
        fontSize: CGFloat,
        color: UIColor,
        kern: CGFloat = 1.6,
        withInkStroke: Bool = true
    ) -> SKSpriteNode {
        let attr = makeCelShadedTitleAttributed(
            text,
            fontName: fontName,
            fontSize: fontSize,
            color: color,
            kern: kern,
            withInkStroke: withInkStroke
        )
        let padX: CGFloat = 8
        let padY: CGFloat = 6
        let measured = attr.boundingRect(
            with: CGSize(width: 600, height: 120),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).integral.size
        let canvasSize = CGSize(width: measured.width + padX * 2, height: measured.height + padY * 2)
        let img = UIGraphicsImageRenderer(size: canvasSize).image { _ in
            attr.draw(in: CGRect(x: padX, y: padY, width: measured.width + 2, height: measured.height + 2))
        }
        return SKSpriteNode(texture: SKTexture(image: img), size: canvasSize)
    }

    static let tacticalButtonPressTravelY: CGFloat = 3.0

    func makeTacticalButton(
        title: String,
        role: TacticalButtonRole,
        size: CGSize,
        name: String,
        fontSize: CGFloat = 16,
        cornerRadius: CGFloat = 10
    ) -> (button: SKSpriteNode, label: SKLabelNode) {
        let hitSize = CGSize(width: max(size.width, 44), height: max(size.height, 44))
        let hitNode = SKSpriteNode(color: .clear, size: hitSize)
        hitNode.name = name

        let contentNode = SKNode()
        contentNode.name = "tacticalButtonContent"
        hitNode.addChild(contentNode)

        let colors = Self.tacticalButtonColors(for: role)
        let normalImg = Self.renderPaintedButtonPlate(role: role, size: size, pressed: false)
        let pressedImg = Self.renderPaintedButtonPlate(role: role, size: size, pressed: true)
        let normalTex = SKTexture(image: normalImg)
        let pressedTex = SKTexture(image: pressedImg)

        hitNode.userData = NSMutableDictionary(dictionary: [
            "tacticalButton": true,
            "normalTex": normalTex,
            "pressedTex": pressedTex,
            "isPressed": false,
        ])

        let bg = SKSpriteNode(texture: normalTex, size: normalImg.size)
        bg.zPosition = 0
        bg.name = "tacticalButtonBg"
        contentNode.addChild(bg)

        let useHUDFont = (role == .hudNeutral)
        let fontName = useHUDFont ? Constants.UIPalette.fontHUD : Constants.UIPalette.fontBold
        let label = SKLabelNode(fontNamed: fontName)
        if useHUDFont {
            label.text = title
            label.fontSize = fontSize
            label.fontColor = colors.text
        } else {
            label.attributedText = Self.makeCelShadedTitleAttributed(
                title,
                fontName: fontName,
                fontSize: fontSize,
                color: colors.text,
                kern: 0.9,
                withInkStroke: false
            )
        }
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: 1.5)
        label.zPosition = 2
        label.name = name
        contentNode.addChild(label)

        return (hitNode, label)
    }

    func tacticalButtonNode(from node: SKNode) -> SKSpriteNode? {
        var current: SKNode? = node
        while let checked = current {
            if let sprite = checked as? SKSpriteNode,
               sprite.userData?["tacticalButton"] as? Bool == true {
                return sprite
            }
            current = checked.parent
        }
        return nil
    }

    func setTacticalButtonPressed(_ button: SKSpriteNode, pressed: Bool, animated: Bool = true) {
        let wasPressed = button.userData?["isPressed"] as? Bool ?? false
        guard pressed != wasPressed || !animated else { return }
        button.userData?["isPressed"] = pressed

        if let content = button.childNode(withName: "tacticalButtonContent") {
            if let bg = content.childNode(withName: "tacticalButtonBg") as? SKSpriteNode {
                let texKey = pressed ? "pressedTex" : "normalTex"
                if let tex = button.userData?[texKey] as? SKTexture {
                    bg.texture = tex
                }
            }
            let targetY: CGFloat = (pressed && !UIAccessibility.isReduceMotionEnabled)
                ? -Self.tacticalButtonPressTravelY
                : 0.0
            content.removeAction(forKey: "tacticalButtonPress")
            if animated {
                if pressed || UIAccessibility.isReduceMotionEnabled {
                    let action = SKAction.moveTo(y: targetY, duration: pressed ? 0.055 : 0.11)
                    action.timingMode = .easeOut
                    content.run(action, withKey: "tacticalButtonPress")
                } else {
                    let overshoot = SKAction.moveTo(y: 0.5, duration: 0.08)
                    overshoot.timingMode = .easeOut
                    let settle = SKAction.moveTo(y: 0.0, duration: 0.06)
                    settle.timingMode = .easeInEaseOut
                    content.run(SKAction.sequence([overshoot, settle]), withKey: "tacticalButtonPress")
                }
            } else {
                content.position.y = targetY
            }
        }
    }

    func releasePressedTacticalButton() {
        guard let button = pressedTacticalButton else { return }
        setTacticalButtonPressed(button, pressed: false, animated: false)
        pressedTacticalButton = nil
        pressedTacticalButtonIsInside = false
    }

    func isPoint(_ scenePoint: CGPoint, insideTacticalButton button: SKSpriteNode, slop: CGFloat = 16) -> Bool {
        let local = button.convert(scenePoint, from: self)
        let hitRect = CGRect(
            x: -button.size.width / 2 - slop,
            y: -button.size.height / 2 - slop,
            width: button.size.width + slop * 2,
            height: button.size.height + slop * 2
        )
        return hitRect.contains(local)
    }

    /// Renders a structured procedural cel-shaded armored modal plate (outer bezel,
    /// subtle HQ-style steel plate seams, stamped header band, recessed button well, and rivets).
    static func renderArmoredModalPlate(
        size: CGSize,
        headerHeight: CGFloat = 68,
        cornerRadius: CGFloat = 16
    ) -> UIImage {
        let shadowPad: CGFloat = 5
        let canvasSize = CGSize(width: size.width + shadowPad * 2, height: size.height + shadowPad * 2)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let outerRect = CGRect(x: shadowPad, y: shadowPad - 1, width: size.width, height: size.height)
            let lipHeight: CGFloat = 4.5
            let ink = Constants.UIPalette.borderInk
            let panelBase = Constants.UIPalette.surfacePanel

            // 1. Soft drop shadow separating panel from dimmed battlefield
            cg.saveGState()
            cg.setShadow(
                offset: CGSize(width: 0, height: 3.0),
                blur: 6.0,
                color: Constants.UIPalette.shaded(Constants.UIPalette.backdrop, factor: 0.35, alpha: 0.58).cgColor
            )
            ink.setFill()
            UIBezierPath(roundedRect: outerRect, cornerRadius: cornerRadius).fill()
            cg.restoreGState()

            // 2. Bottom 3D armor lip extrusion
            Constants.UIPalette.shaded(panelBase, factor: 0.52, alpha: 1.0).setFill()
            UIBezierPath(roundedRect: outerRect, cornerRadius: cornerRadius).fill()

            // 3. Outer armored bezel frame
            let bezelRect = CGRect(
                x: outerRect.minX + 1.5,
                y: outerRect.minY + 1.5,
                width: outerRect.width - 3.0,
                height: outerRect.height - lipHeight - 1.5
            )
            let bezelRadius = max(6, cornerRadius - 1.5)
            let bezelPath = UIBezierPath(roundedRect: bezelRect, cornerRadius: bezelRadius)
            cg.saveGState()
            bezelPath.addClip()
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    Constants.UIPalette.shaded(panelBase, factor: 1.14, alpha: 1.0).cgColor,
                    Constants.UIPalette.shaded(panelBase, factor: 0.90, alpha: 1.0).cgColor,
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: bezelRect.minY),
                    end: CGPoint(x: 0, y: bezelRect.maxY),
                    options: []
                )
            }
            // Top-cap specular rim
            let capRect = CGRect(x: bezelRect.minX, y: bezelRect.minY, width: bezelRect.width, height: min(bezelRadius + 2, 18))
            UIBezierPath(rect: capRect).addClip()
            let rim = UIBezierPath(roundedRect: bezelRect.insetBy(dx: 0.8, dy: 0.8), cornerRadius: max(4, bezelRadius - 0.8))
            Constants.UIPalette.textPrimary.withAlphaComponent(0.24).setStroke()
            rim.lineWidth = 1.4
            rim.stroke()
            cg.restoreGState()

            // 4. Recessed inner plate (inset 7pt inside the armored bezel)
            let innerInset: CGFloat = 7.5
            let innerRect = bezelRect.insetBy(dx: innerInset, dy: innerInset)
            let innerRadius = max(6, bezelRadius - 5.0)
            let innerPath = UIBezierPath(roundedRect: innerRect, cornerRadius: innerRadius)
            cg.saveGState()
            innerPath.addClip()
            if let innerGrad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    Constants.UIPalette.shaded(panelBase, factor: 0.96, alpha: 1.0).cgColor,
                    Constants.UIPalette.shaded(panelBase, factor: 0.78, alpha: 1.0).cgColor,
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(
                    innerGrad,
                    start: CGPoint(x: 0, y: innerRect.minY),
                    end: CGPoint(x: 0, y: innerRect.maxY),
                    options: []
                )
            }

            // 5. Stamped darker header plate across the top of the inner panel
            let clampedHeader = min(headerHeight, innerRect.height * 0.34)
            let headerRect = CGRect(x: innerRect.minX, y: innerRect.minY, width: innerRect.width, height: clampedHeader)
            Constants.UIPalette.shaded(panelBase, factor: 0.76, alpha: 0.95).setFill()
            UIBezierPath(rect: headerRect).fill()

            // Crisp seam line separating header band from body well
            let seamY = headerRect.maxY
            let seam = UIBezierPath()
            seam.move(to: CGPoint(x: innerRect.minX, y: seamY))
            seam.addLine(to: CGPoint(x: innerRect.maxX, y: seamY))
            ink.withAlphaComponent(0.70).setStroke()
            seam.lineWidth = 1.4
            seam.stroke()

            let seamHi = UIBezierPath()
            seamHi.move(to: CGPoint(x: innerRect.minX, y: seamY + 1.3))
            seamHi.addLine(to: CGPoint(x: innerRect.maxX, y: seamY + 1.3))
            Constants.UIPalette.textPrimary.withAlphaComponent(0.14).setStroke()
            seamHi.lineWidth = 1.0
            seamHi.stroke()

            // 6. Subtle HQ-roof-style armor panel seams & diagonal brushed-metal sheen
            let sheen = UIBezierPath()
            sheen.move(to: CGPoint(x: innerRect.minX + innerRect.width * 0.14, y: seamY))
            sheen.addLine(to: CGPoint(x: innerRect.minX + innerRect.width * 0.30, y: seamY))
            sheen.addLine(to: CGPoint(x: innerRect.minX + innerRect.width * 0.08, y: innerRect.maxY))
            sheen.addLine(to: CGPoint(x: innerRect.minX - innerRect.width * 0.08, y: innerRect.maxY))
            sheen.close()
            Constants.UIPalette.textPrimary.withAlphaComponent(0.045).setFill()
            sheen.fill()

            let lowerSeamY = innerRect.maxY - 14
            let lowerSeam = UIBezierPath()
            lowerSeam.move(to: CGPoint(x: innerRect.minX + 18, y: lowerSeamY))
            lowerSeam.addLine(to: CGPoint(x: innerRect.maxX - 18, y: lowerSeamY))
            ink.withAlphaComponent(0.24).setStroke()
            lowerSeam.lineWidth = 1.0
            lowerSeam.stroke()

            // Side vertical plate joints near left/right margins (echoing HQ roof joints)
            for frac in [0.08, 0.92] as [CGFloat] {
                let x = innerRect.minX + innerRect.width * frac
                let joint = UIBezierPath()
                joint.move(to: CGPoint(x: x, y: seamY + 6))
                joint.addLine(to: CGPoint(x: x, y: innerRect.maxY - 6))
                ink.withAlphaComponent(0.18).setStroke()
                joint.lineWidth = 1.0
                joint.stroke()
            }
            cg.restoreGState()

            // Inner recess stroke
            ink.withAlphaComponent(0.72).setStroke()
            innerPath.lineWidth = 1.3
            innerPath.stroke()

            // 7. Outer crisp cel-shaded dark ink outline
            ink.setStroke()
            let strokePath = UIBezierPath(roundedRect: outerRect.insetBy(dx: 0.9, dy: 0.9), cornerRadius: cornerRadius)
            strokePath.lineWidth = 1.8
            strokePath.stroke()

            // 8. Corner steel rivets mounted on the armored bezel
            let rivetOffset: CGFloat = 4.6
            let rivetPts = [
                CGPoint(x: bezelRect.minX + rivetOffset, y: bezelRect.minY + rivetOffset),
                CGPoint(x: bezelRect.maxX - rivetOffset, y: bezelRect.minY + rivetOffset),
                CGPoint(x: bezelRect.minX + rivetOffset, y: bezelRect.maxY - rivetOffset),
                CGPoint(x: bezelRect.maxX - rivetOffset, y: bezelRect.maxY - rivetOffset),
            ]
            for p in rivetPts {
                ink.withAlphaComponent(0.75).setFill()
                UIBezierPath(ovalIn: CGRect(x: p.x - 2.1, y: p.y - 1.7, width: 4.2, height: 4.2)).fill()
                Constants.UIPalette.actionNeutral.withAlphaComponent(0.72).setFill()
                UIBezierPath(ovalIn: CGRect(x: p.x - 1.5, y: p.y - 1.8, width: 3.0, height: 3.0)).fill()
            }
        }
    }

    /// Renders the hand-painted cel-shaded 9-slice modal panel sprite (`ui_modal_panel`)
    /// with explicit 9-tile drawing so corners, rivets, and header stay crisp at any @2x/@3x scale.
    static func renderPaintedModalPlate(size: CGSize) -> UIImage {
        guard let raw = UIImage(named: "ui_modal_panel"), let srcCG = raw.cgImage else {
            return renderArmoredModalPlate(size: size)
        }
        let shadowPad: CGFloat = 5
        let canvasSize = CGSize(width: size.width + shadowPad * 2, height: size.height + shadowPad * 2)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)

        let imgW = CGFloat(srcCG.width)
        let imgH = CGFloat(srcCG.height)
        // Pixel cap insets in source image coordinates (640x810)
        let srcL: CGFloat = 96
        let srcR: CGFloat = 96
        let srcT: CGFloat = 176
        let srcB: CGFloat = 96
        // Destination cap sizes in points (keeping crisp ~0.42x source-to-point ratio)
        let dstL: CGFloat = min(38, size.width * 0.25)
        let dstR: CGFloat = min(38, size.width * 0.25)
        let dstT: CGFloat = min(64, size.height * 0.26)
        let dstB: CGFloat = min(38, size.height * 0.22)

        let srcXs: [CGFloat] = [0, srcL, imgW - srcR, imgW]
        let srcYs: [CGFloat] = [0, srcT, imgH - srcB, imgH]
        let dstXs: [CGFloat] = [shadowPad, shadowPad + dstL, shadowPad + size.width - dstR, shadowPad + size.width]
        let dstYs: [CGFloat] = [shadowPad - 1, shadowPad - 1 + dstT, shadowPad - 1 + size.height - dstB, shadowPad - 1 + size.height]

        // Render the 9-sliced panel into an intermediate transparent image so drop shadow applies to the whole silhouette
        let panelOnly = UIGraphicsImageRenderer(size: canvasSize).image { _ in
            for row in 0..<3 {
                for col in 0..<3 {
                    let sRect = CGRect(
                        x: srcXs[col],
                        y: srcYs[row],
                        width: srcXs[col + 1] - srcXs[col],
                        height: srcYs[row + 1] - srcYs[row]
                    )
                    let dRect = CGRect(
                        x: dstXs[col],
                        y: dstYs[row],
                        width: dstXs[col + 1] - dstXs[col],
                        height: dstYs[row + 1] - dstYs[row]
                    )
                    if sRect.width > 0, sRect.height > 0, dRect.width > 0, dRect.height > 0,
                       let tile = srcCG.cropping(to: sRect) {
                        UIImage(cgImage: tile).draw(in: dRect)
                    }
                }
            }
        }

        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.saveGState()
            cg.setShadow(
                offset: CGSize(width: 0, height: 3.0),
                blur: 6.0,
                color: Constants.UIPalette.shaded(Constants.UIPalette.backdrop, factor: 0.35, alpha: 0.58).cgColor
            )
            panelOnly.draw(at: .zero)
            cg.restoreGState()
        }
    }

    func makeTacticalPanel(size: CGSize, cornerRadius: CGFloat = 14) -> SKSpriteNode {
        let img = Self.renderPaintedModalPlate(size: size)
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
        let fontName = Constants.UIPalette.fontHUD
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
            role: .hudNeutral,
            size: CGSize(width: 196, height: 36),
            name: "startWaveButton",
            fontSize: 13,
            cornerRadius: 9
        )
        let startContent = startPair.button.childNode(withName: "tacticalButtonContent") ?? startPair.button
        let callIcon = SKSpriteNode(texture: Self.renderHudIcon("callWave", size: 15), size: CGSize(width: 15, height: 15))
        callIcon.position = CGPoint(x: -80, y: 1.5)
        callIcon.zPosition = 2
        callIcon.name = "startWaveButton"
        startContent.addChild(callIcon)
        startPair.label.position = CGPoint(x: -24, y: 1.5)

        // Bonus group: recessed pill with shared gold coin icon + "+N"
        let bonusGroup = SKNode()
        bonusGroup.position = CGPoint(x: 56, y: 1.5)
        bonusGroup.zPosition = 2
        bonusGroup.name = "startWaveButton"

        let bonusPill = SKShapeNode(rectOf: CGSize(width: 54, height: 21), cornerRadius: 6)
        bonusPill.fillColor = Constants.UIPalette.borderInk.withAlphaComponent(0.13)
        bonusPill.strokeColor = .clear
        bonusPill.lineWidth = 0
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
        bonusLbl.fontColor = Constants.UIPalette.borderInk
        bonusLbl.horizontalAlignmentMode = .left
        bonusLbl.verticalAlignmentMode = .center
        bonusLbl.position = CGPoint(x: -4, y: 0)
        bonusLbl.zPosition = 1
        bonusLbl.name = "startWaveButton"
        bonusGroup.addChild(bonusLbl)

        startContent.addChild(bonusGroup)

        startPair.button.position = CGPoint(x: frame.width / 2, y: controlsY)
        startPair.button.zPosition = 96
        startPair.button.isHidden = true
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
