//
//  TowerTargetingComponent.swift
//  PVOGame
//

import GameplayKit
import SpriteKit

class TowerTargetingComponent: GKComponent {
    private(set) weak var currentTarget: AttackDroneEntity?
    private var fireCooldown: TimeInterval = 0

    static let poolTracerTexture: SKTexture = {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1))
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.cgContext.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return SKTexture(image: image)
    }()


    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override init() {
        super.init()
    }

    override func update(deltaTime seconds: TimeInterval) {
        guard let tower = entity as? TowerEntity,
              let stats = tower.component(ofType: TowerStatsComponent.self),
              let towerPos = tower.component(ofType: SpriteComponent.self)?.spriteNode.position,
              let scene = tower.component(ofType: SpriteComponent.self)?.spriteNode.scene as? InPlaySKScene,
              stats.fireRate > 0
        else { return }

        // Always tick timers regardless of tower state
        fireCooldown = max(0, fireCooldown - seconds)
        stats.updateMagazineReload(deltaTime: seconds)

        if stats.isDisabled {
            currentTarget = nil; return
        }
        if !stats.hasLoadedMagazineRound {
            currentTarget = nil; return
        }
        if scene.currentPhase != .combat { return }

        // Validate current target
        if let target = currentTarget {
            if target.isHit || !isInRange(target, towerPos: towerPos, stats: stats) {
                let wasKill = target.isHit
                currentTarget = nil
                // Quick re-engagement after kill: cut remaining cooldown
                if wasKill {
                    fireCooldown = min(fireCooldown, 0.1)
                }
                // Notify animation component that target is lost
                (entity as? TowerEntity)?.component(ofType: TowerAnimationComponent.self)?.onTargetLost()
            }
        }

        // Acquire new target if needed
        if currentTarget == nil {
            currentTarget = findBestTarget(in: scene, towerPos: towerPos, stats: stats)
        }

        // Fire at target
        guard let target = currentTarget, fireCooldown <= 0 else { return }
        guard var targetPos = target.component(ofType: SpriteComponent.self)?.spriteNode.position else { return }

        // Night-gated gun towers fire at the LAST RADAR BLIP position, not the
        // drone's live position. The drone may have moved since the sweep
        // crossed it — the gun is "blind" between sweeps and can only act on
        // stale data. If the blip has expired between target selection and
        // firing, drop the target so we re-evaluate next frame.
        if scene.isNightWave, Self.isNightGatedGun(stats.towerType) {
            guard let blipPos = Self.nightBlipPosition(for: target, scene: scene) else {
                currentTarget = nil
                fireCooldown = 0.15
                return
            }
            targetPos = blipPos
        }

        let didFire = fire(from: towerPos, toward: targetPos, in: scene, stats: stats)
        if didFire {
            fireCooldown = 1.0 / stats.fireRate
        } else {
            // Fire control rejected the shot — drop target so we re-evaluate next frame
            currentTarget = nil
            fireCooldown = 0.15
        }
    }

    /// True for tower types whose night targeting depends on radar blips —
    /// the same set that previously required radar coverage at night.
    static func isNightGatedGun(_ type: TowerType) -> Bool {
        type == .autocannon || type == .ciws || type == .gepard || type == .pzrk
    }

    /// Look up the radar blip position registered for this drone, returning
    /// nil if no blip exists or the entry has expired.
    static func nightBlipPosition(for drone: AttackDroneEntity, scene: InPlaySKScene) -> CGPoint? {
        let id = ObjectIdentifier(drone)
        guard let blip = scene.nightBlips[id], blip.expiry > CACurrentMediaTime() else {
            return nil
        }
        return blip.position
    }

    private func isInRange(_ drone: AttackDroneEntity, towerPos: CGPoint, stats: TowerStatsComponent) -> Bool {
        guard let dronePos = drone.component(ofType: SpriteComponent.self)?.spriteNode.position else { return false }
        let dx = dronePos.x - towerPos.x
        let dy = dronePos.y - towerPos.y
        let distSq = dx * dx + dy * dy

        // Range check: always use full range
        guard distSq <= stats.range * stats.range else { return false }

        // HighGround LOS: towers below highGround can't see drones behind it
        if let tower = entity as? TowerEntity,
           let gridPos = tower.component(ofType: GridPositionComponent.self),
           let scene = tower.component(ofType: SpriteComponent.self)?.spriteNode.scene as? InPlaySKScene,
           let gridMap = scene.gridMap {
            let onHigh = gridMap.cell(atRow: gridPos.row, col: gridPos.col)?.terrain == .highGround
            if gridMap.isLineOfSightBlocked(from: towerPos, to: dronePos, towerOnHighGround: onHigh) {
                return false
            }
        }

        // Night radar gate: gun-based AA and IR-guided ПЗРК can only acquire
        // a target at night if the radar's sweep has placed a fresh blip on
        // it. Without a blip the target is "invisible" to the gun (no live
        // tracking — only stale radar snapshots). The gun will then fire at
        // the BLIP'S position, not the drone's live position (handled in
        // update() above).
        if Self.isNightGatedGun(stats.towerType) {
            if let tower = entity as? TowerEntity,
               let scene = tower.component(ofType: SpriteComponent.self)?.spriteNode.scene as? InPlaySKScene,
               scene.isNightWave {
                guard Self.nightBlipPosition(for: drone, scene: scene) != nil else { return false }
            }
        }

        // Check altitude compatibility
        if let altComp = drone.component(ofType: AltitudeComponent.self) {
            if stats.reachableAltitudes.contains(altComp.altitude) {
                return true
            }
            return false
        }
        return stats.reachableAltitudes.contains(.low)
    }

    private func findBestTarget(in scene: InPlaySKScene, towerPos: CGPoint, stats: TowerStatsComponent) -> AttackDroneEntity? {
        let isRocketTower = stats.towerType == .samLauncher || stats.towerType == .interceptor
        var bestDrone: AttackDroneEntity?
        var bestScore: CGFloat = -.greatestFiniteMagnitude

        for drone in scene.activeDronesForTowers where !drone.isHit {
            guard isInRange(drone, towerPos: towerPos, stats: stats) else { continue }
            guard let dronePos = drone.component(ofType: SpriteComponent.self)?.spriteNode.position else { continue }

            // Missile alert: rocket towers hold fire for missiles, skip non-missile targets
            if isRocketTower && scene.isMissileAlertActive && !(drone is EnemyMissileEntity) && !(drone is HarmMissileEntity) {
                continue
            }

            // Ammo reservation: rocket towers save rounds for incoming missiles
            if isRocketTower && scene.isMissileAlertActive && !(drone is EnemyMissileEntity) && !(drone is HarmMissileEntity) {
                if let ammo = stats.magazineAmmo {
                    let reserved = stats.towerType == .samLauncher ? 2 : 1
                    if ammo <= reserved { continue }
                }
            }

            // Score: prefer drones closer to base (lower Y = closer to HQ at bottom)
            var score = -dronePos.y

            // Rocket towers: strongly prioritize enemy missiles (including HARMs)
            if isRocketTower && (drone is EnemyMissileEntity || drone is HarmMissileEntity) {
                score += 5000
            }

            // CIWS: prioritize HARM missiles targeting towers
            if stats.towerType == .ciws && drone is HarmMissileEntity {
                score += 3000
            }

            // Rocket towers: spread fire across targets
            if isRocketTower {
                let isMissileTarget = drone is EnemyMissileEntity || drone is HarmMissileEntity
                if scene.isDroneOverkilled(drone) {
                    if isMissileTarget {
                        // Missiles are fast — rocket may miss, so only deprioritize
                        score -= 10000
                    } else {
                        continue  // Slow drone: enough rockets already en route
                    }
                } else if scene.isDroneReservedByRocket(drone) {
                    score -= 10000
                }
            }

            if score > bestScore {
                bestScore = score
                bestDrone = drone
            }
        }
        return bestDrone
    }

    @discardableResult
    private func fire(from towerPos: CGPoint, toward targetPos: CGPoint, in scene: InPlaySKScene, stats: TowerStatsComponent) -> Bool {
        let tower = entity as? TowerEntity
        let animComp = tower?.component(ofType: TowerAnimationComponent.self)

        switch stats.towerType {
        case .autocannon, .ciws:
            fireBullet(from: towerPos, toward: targetPos, in: scene, stats: stats)
            animComp?.onBulletFired()
            return true
        case .samLauncher:
            let fired = fireRocketFromMagazine(tower: tower, fallbackOrigin: towerPos, toward: targetPos, in: scene, stats: stats, spec: Constants.GameBalance.standardRocketSpec)
            if fired { animComp?.onRocketFired() }
            return fired
        case .interceptor:
            let fired = fireRocketFromMagazine(tower: tower, fallbackOrigin: towerPos, toward: targetPos, in: scene, stats: stats, spec: Constants.GameBalance.interceptorRocketBaseSpec)
            if fired { animComp?.onRocketFired() }
            return fired
        case .radar:
            return false
        case .ewTower:
            return false  // EW tower doesn't fire; effects handled by EWTowerComponent
        case .pzrk:
            let fired = fireRocketFromMagazine(tower: tower, fallbackOrigin: towerPos, toward: targetPos, in: scene, stats: stats, spec: Constants.GameBalance.pzrkRocketBaseSpec)
            if fired { animComp?.onRocketFired() }
            return fired
        case .gepard:
            fireBullet(from: towerPos, toward: targetPos, in: scene, stats: stats)
            animComp?.onBulletFired()
            return true
        case .oilRefinery:
            return false
        }
    }

    @discardableResult
    private func fireRocketFromMagazine(
        tower: TowerEntity?,
        fallbackOrigin: CGPoint,
        toward target: CGPoint,
        in scene: InPlaySKScene,
        stats: TowerStatsComponent,
        spec: Constants.GameBalance.RocketSpec
    ) -> Bool {
        guard let slotIndex = stats.nextLoadedMagazineSlotIndex() else { return false }
        let origin = tower?.rocketLaunchPoint(forMagazineSlot: slotIndex) ?? fallbackOrigin
        let fired = fireRocket(from: origin, toward: target, in: scene, spec: spec)
        guard fired else { return false }
        guard stats.consumeAmmo(slotIndex: slotIndex) else { return false }
        tower?.refreshMagazineVisuals()
        return true
    }

    private func fireBullet(from origin: CGPoint, toward target: CGPoint, in scene: InPlaySKScene, stats: TowerStatsComponent) {
        // Determine accuracy based on target altitude
        let targetAltitude: DroneAltitude
        if let altComp = currentTarget?.component(ofType: AltitudeComponent.self) {
            targetAltitude = altComp.altitude
        } else {
            targetAltitude = .low
        }
        let accuracy = stats.towerType.accuracy(against: targetAltitude)
        let isHit = CGFloat.random(in: 0...1) < min(accuracy, 1.0)

        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let angle = atan2(dy, dx) - .pi / 2

        if isHit {
            spawnGunTracer(from: origin, toward: target, in: scene, towerType: stats.towerType, isHit: true)

            let bullet = BulletEntity(
                damage: stats.damage,
                startImpact: Constants.GameBalance.defaultBulletStartImpact,
                imageName: "Bullet"
            )
            guard let bulletSprite = bullet.component(ofType: SpriteComponent.self) else { return }
            bulletSprite.spriteNode.size = CGSize(width: 4, height: 4)
            bulletSprite.setPosition(position: origin)
            bulletSprite.spriteNode.zRotation = angle
            bulletSprite.spriteNode.zPosition = 45
            bulletSprite.spriteNode.alpha = 0.01

            scene.addEntity(bullet)
            if let shootComp = bullet.component(ofType: ShootComponent.self) {
                let direction = CGVector(dx: cos(angle + .pi / 2), dy: sin(angle + .pi / 2))
                shootComp.shoot(vector: direction)
            }
        } else {
            let missPoint = bulletMissPoint(from: origin, toward: target, towerType: stats.towerType)
            spawnGunTracer(from: origin, toward: missPoint, in: scene, towerType: stats.towerType, isHit: false)
            scene.spawnBulletMissFeedback(at: missPoint, towerType: stats.towerType)
        }
    }

    private func bulletMissPoint(from origin: CGPoint, toward target: CGPoint, towerType: TowerType) -> CGPoint {
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let distance = max(sqrt(dx * dx + dy * dy), 1)
        let forward = CGPoint(x: dx / distance, y: dy / distance)
        let perpendicular = CGPoint(x: -forward.y, y: forward.x)

        let lateralSpread: ClosedRange<CGFloat>
        let forwardSpread: ClosedRange<CGFloat>
        switch towerType {
        case .ciws:
            lateralSpread = 12...24
            forwardSpread = -8...18
        case .gepard:
            lateralSpread = 14...28
            forwardSpread = -10...22
        default:
            lateralSpread = 16...34
            forwardSpread = -12...26
        }

        let side: CGFloat = Bool.random() ? 1 : -1
        let lateral = CGFloat.random(in: lateralSpread) * side
        let forwardOffset = CGFloat.random(in: forwardSpread)
        return CGPoint(
            x: target.x + perpendicular.x * lateral + forward.x * forwardOffset,
            y: target.y + perpendicular.y * lateral + forward.y * forwardOffset
        )
    }

    private func spawnGunTracer(
        from origin: CGPoint,
        toward endPoint: CGPoint,
        in scene: InPlaySKScene,
        towerType: TowerType,
        isHit: Bool
    ) {
        let dx = endPoint.x - origin.x
        let dy = endPoint.y - origin.y
        let distance = sqrt(dx * dx + dy * dy)
        guard distance > 8 else { return }

        let direction = CGPoint(x: dx / distance, y: dy / distance)
        let segmentLength: CGFloat
        switch towerType {
        case .ciws:
            segmentLength = CGFloat.random(in: 16...26)
        case .gepard:
            segmentLength = CGFloat.random(in: 24...38)
        default:
            segmentLength = CGFloat.random(in: 22...42)
        }

        let travelEnd = min(
            distance,
            max(18, distance * CGFloat.random(in: isHit ? 0.42...0.92 : 0.32...0.82))
        )
        let travelStart = max(6, travelEnd - min(segmentLength, distance * 0.72))
        let centerDistance = (travelStart + travelEnd) * 0.5
        let actualLength = max(8, travelEnd - travelStart)
        let center = CGPoint(
            x: origin.x + direction.x * centerDistance,
            y: origin.y + direction.y * centerDistance
        )
        let rotation = atan2(dy, dx) - .pi / 2
        let color = tracerColor(for: towerType, nightMode: scene.isNightWave)
        let zPosition = scene.isNightWave ? Constants.NightWave.nightEffectZPosition : 42
        let coreWidth: CGFloat = scene.isNightWave ? 1.6 : 1.1
        let glowWidth: CGFloat = scene.isNightWave ? 5.5 : 3.8

        spawnTracerSegment(
            in: scene,
            center: center,
            rotation: rotation,
            color: color,
            width: glowWidth,
            length: actualLength + 8,
            alpha: scene.isNightWave ? 0.30 : 0.20,
            zPosition: zPosition,
            fadeDuration: scene.isNightWave ? 0.14 : 0.10
        )
        spawnTracerSegment(
            in: scene,
            center: center,
            rotation: rotation,
            color: color,
            width: coreWidth,
            length: actualLength,
            alpha: scene.isNightWave ? 0.95 : 0.72,
            zPosition: zPosition + 0.1,
            fadeDuration: scene.isNightWave ? 0.11 : 0.085
        )
    }

    private func spawnTracerSegment(
        in scene: InPlaySKScene,
        center: CGPoint,
        rotation: CGFloat,
        color: UIColor,
        width: CGFloat,
        length: CGFloat,
        alpha: CGFloat,
        zPosition: CGFloat,
        fadeDuration: TimeInterval
    ) {
        let tracer = scene.acquireTracer()
        tracer.size = CGSize(width: width, height: length)
        tracer.color = color
        tracer.colorBlendFactor = 1.0
        tracer.alpha = alpha
        tracer.zPosition = zPosition
        tracer.position = center
        tracer.zRotation = rotation
        tracer.blendMode = .add
        scene.addChild(tracer)
        tracer.run(SKAction.sequence([
            SKAction.group([
                SKAction.fadeOut(withDuration: fadeDuration),
                SKAction.scaleY(to: 0.72, duration: fadeDuration)
            ]),
            SKAction.run { [weak scene, weak tracer] in
                guard let scene, let tracer else { return }
                tracer.setScale(1)
                scene.releaseTracer(tracer)
            }
        ]))
    }

    private func tracerColor(for towerType: TowerType, nightMode: Bool) -> UIColor {
        if nightMode {
            return UIColor(red: 1.0, green: 0.22, blue: 0.10, alpha: 1.0)
        }
        switch towerType {
        case .ciws:
            return UIColor(red: 1.0, green: 0.47, blue: 0.10, alpha: 1.0)
        case .gepard:
            return UIColor(red: 1.0, green: 0.74, blue: 0.22, alpha: 1.0)
        default:
            return UIColor(red: 1.0, green: 0.88, blue: 0.34, alpha: 1.0)
        }
    }

    @discardableResult
    private func fireRocket(from origin: CGPoint, toward target: CGPoint, in scene: InPlaySKScene, spec: Constants.GameBalance.RocketSpec) -> Bool {
        // Ask fire control for a deconflicted target point
        var finalTarget = scene.bestRocketTargetPoint(
            preferredPoint: target,
            origin: origin,
            radius: spec.maxFlightDistance,
            influenceRadius: spec.blastRadius,
            reservingActiveRocketImpacts: true,
            excludingRocket: nil,
            projectileSpeed: spec.initialSpeed,
            projectileAcceleration: spec.acceleration,
            projectileMaxSpeed: spec.maxSpeed
        )

        // Fallback: retry without reservations if the target isn't already overkilled
        if finalTarget == nil,
           let currentDrone = currentTarget,
           !scene.isDroneOverkilled(currentDrone) {
            finalTarget = scene.bestRocketTargetPoint(
                preferredPoint: target,
                origin: origin,
                radius: spec.maxFlightDistance,
                influenceRadius: spec.blastRadius,
                reservingActiveRocketImpacts: false,
                excludingRocket: nil,
                projectileSpeed: spec.initialSpeed,
                projectileAcceleration: spec.acceleration,
                projectileMaxSpeed: spec.maxSpeed
            )
        }

        guard let finalTarget else { return false }

        let rocket = RocketEntity(spec: spec)
        if spec.blastRadius <= 0.01, let target = currentTarget {
            // Accuracy roll: only grant tracking lock if hit succeeds
            let targetAltitude = target.component(ofType: AltitudeComponent.self)?.altitude ?? .low
            let stats = (entity as? TowerEntity)?.component(ofType: TowerStatsComponent.self)
            let accuracy = stats?.towerType.accuracy(against: targetAltitude) ?? 1.0
            if CGFloat.random(in: 0...1) < accuracy {
                rocket.trackedTarget = target
                rocket.trackingLockGranted = true
            }
        }
        guard let rocketSprite = rocket.component(ofType: SpriteComponent.self)?.spriteNode else { return false }
        rocketSprite.position = origin
        rocketSprite.zPosition = 45
        let dx = finalTarget.x - origin.x
        let dy = finalTarget.y - origin.y
        rocketSprite.zRotation = atan2(dy, dx) - .pi / 2

        // Add rocket to scene stationary (no configureFlight yet)
        scene.addEntity(rocket)

        // Ignition flame at launcher
        let flame: SKSpriteNode
        if let flameTex = AnimationTextureCache.shared.flameGlow {
            flame = SKSpriteNode(texture: flameTex, size: CGSize(width: 14, height: 14))
        } else {
            flame = SKSpriteNode(color: .orange, size: CGSize(width: 14, height: 14))
        }
        flame.position = origin
        flame.zPosition = scene.isNightWave
            ? Constants.NightWave.nightEffectZPosition : 44
        flame.alpha = 0.9
        scene.addChild(flame)
        flame.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 2.2, duration: 0.08),
                SKAction.colorize(with: .white, colorBlendFactor: 0.6, duration: 0.04)
            ]),
            SKAction.group([
                SKAction.scale(to: 1.8, duration: 0.07),
                SKAction.fadeOut(withDuration: 0.10)
            ]),
            SKAction.removeFromParent()
        ]))

        // Dwell on launcher, then launch
        let launchDelay: TimeInterval = 0.12
        rocketSprite.run(SKAction.sequence([
            SKAction.wait(forDuration: launchDelay),
            SKAction.run { [weak rocket] in
                rocket?.configureFlight(
                    targetPoint: finalTarget,
                    initialSpeed: spec.initialSpeed,
                    climbsWhenNoTargets: false
                )
            }
        ]))

        // Launch smoke VFX
        spawnLaunchSmoke(at: origin, in: scene)

        // Register with fire control immediately so other towers see this reservation
        scene.updateRocketReservation(for: rocket, targetPoint: finalTarget)
        return true
    }

    private func spawnLaunchSmoke(at position: CGPoint, in scene: SKScene) {
        let smokeTex = AnimationTextureCache.shared.smokePuffGray ?? AnimationTextureCache.shared.smokePuff
        for i in 0..<3 {
            let puff: SKSpriteNode
            if let tex = smokeTex {
                puff = SKSpriteNode(texture: tex, size: CGSize(width: 10, height: 10))
                puff.alpha = 0.6
            } else {
                puff = SKSpriteNode(color: UIColor.gray.withAlphaComponent(0.6), size: CGSize(width: 10, height: 10))
            }
            puff.position = position
            puff.zPosition = 24
            scene.addChild(puff)

            let delay = TimeInterval(i) * 0.06
            let dx = CGFloat.random(in: -8...8)
            let fall = SKAction.moveBy(x: dx, y: -25, duration: 0.5)
            fall.timingMode = .easeOut
            let fade = SKAction.fadeOut(withDuration: 0.5)
            let grow = SKAction.scale(to: 2.0, duration: 0.5)
            puff.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([fall, fade, grow]),
                SKAction.removeFromParent()
            ]))
        }
    }
}
