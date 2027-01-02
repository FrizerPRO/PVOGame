//
//  PVOGameTests.swift
//  PVOGameTests
//
//  Created by Frizer on 01.12.2022.
//

import XCTest
import UIKit
import SpriteKit
@testable import PVOGame

final class PVOGameTests: XCTestCase {

    // MARK: - Helpers

    private func makeScene() -> (scene: InPlaySKScene, view: SKView) {
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let scene = InPlaySKScene(size: view.frame.size)
        view.presentScene(scene)
        var attempts = 0
        while scene.view == nil && attempts < 12 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            attempts += 1
        }
        return (scene, view)
    }

    private func makeDetachedDrone() -> AttackDroneEntity {
        let path = FlyingPath(
            topLevel: 844,
            bottomLevel: 0,
            leadingLevel: 0,
            trailingLevel: 390,
            startLevel: 844,
            endLevel: 0,
            pathGenerator: { _ in
                [vector_float2(x: 195, y: 844), vector_float2(x: 195, y: 0)]
            }
        )
        return AttackDroneEntity(damage: 1, speed: 500, imageName: "Drone", flyingPath: path)
    }

    private func advanceScene(
        _ scene: InPlaySKScene,
        seconds: TimeInterval,
        currentTime: inout TimeInterval,
        step: TimeInterval = 0.016
    ) {
        let targetTime = currentTime + seconds
        while currentTime < targetTime {
            currentTime += step
            scene.update(currentTime)
        }
    }

    // MARK: - Grid Tests

    func testGridMapCreation() {
        let grid = GridMap(
            rows: 16, cols: 10,
            cellSize: CGSize(width: 30, height: 30),
            origin: CGPoint(x: 10, y: 50)
        )
        XCTAssertEqual(grid.rows, 16)
        XCTAssertEqual(grid.cols, 10)
        XCTAssertNotNil(grid.cell(atRow: 0, col: 0))
        XCTAssertNil(grid.cell(atRow: -1, col: 0))
        XCTAssertNil(grid.cell(atRow: 16, col: 0))
    }

    func testGridMapCanPlaceTower() {
        let grid = GridMap(
            rows: 4, cols: 4,
            cellSize: CGSize(width: 30, height: 30),
            origin: .zero
        )
        // All cells default to .ground — should be placeable
        XCTAssertTrue(grid.canPlaceTower(atRow: 0, col: 0))
        XCTAssertTrue(grid.canPlaceTower(atRow: 3, col: 3))

        // Place tower
        grid.placeTower(ObjectIdentifier(NSObject()), atRow: 1, col: 1)
        XCTAssertFalse(grid.canPlaceTower(atRow: 1, col: 1))

        // Out of bounds
        XCTAssertFalse(grid.canPlaceTower(atRow: -1, col: 0))
        XCTAssertFalse(grid.canPlaceTower(atRow: 0, col: 10))
    }

    func testGridMapPlaceAndRemoveTower() {
        let grid = GridMap(
            rows: 4, cols: 4,
            cellSize: CGSize(width: 30, height: 30),
            origin: .zero
        )
        let id = ObjectIdentifier(NSObject())
        XCTAssertTrue(grid.placeTower(id, atRow: 2, col: 2))
        XCTAssertFalse(grid.canPlaceTower(atRow: 2, col: 2))
        grid.removeTower(atRow: 2, col: 2)
        XCTAssertTrue(grid.canPlaceTower(atRow: 2, col: 2))
    }

    func testGridMapWorldPositionAndBack() {
        let grid = GridMap(
            rows: 4, cols: 4,
            cellSize: CGSize(width: 30, height: 30),
            origin: CGPoint(x: 10, y: 50)
        )
        let worldPos = grid.worldPosition(forRow: 0, col: 0)
        // Row 0 is the top row -> mapped to highest Y
        XCTAssertGreaterThan(worldPos.y, 100)

        let gridPos = grid.gridPosition(for: worldPos)
        XCTAssertNotNil(gridPos)
        XCTAssertEqual(gridPos?.row, 0)
        XCTAssertEqual(gridPos?.col, 0)
    }

    func testGridMapLoadLevel() {
        let grid = GridMap(
            rows: 4, cols: 4,
            cellSize: CGSize(width: 30, height: 30),
            origin: .zero
        )
        let level = LevelDefinition(
            gridLayout: [
                [0, 1, 2, 0],
                [0, 1, 2, 0],
                [0, 1, 2, 0],
                [0, 3, 0, 0],
            ],
            dronePaths: [],
            waves: [],
            startingResources: 500
        )
        grid.loadLevel(level)
        XCTAssertEqual(grid.cell(atRow: 0, col: 0)?.terrain, .ground)
        XCTAssertEqual(grid.cell(atRow: 0, col: 1)?.terrain, .highGround)
        XCTAssertEqual(grid.cell(atRow: 0, col: 2)?.terrain, .blocked)
        XCTAssertEqual(grid.cell(atRow: 3, col: 1)?.terrain, .headquarters)

        XCTAssertTrue(grid.canPlaceTower(atRow: 0, col: 1))
        XCTAssertFalse(grid.canPlaceTower(atRow: 0, col: 2))
        XCTAssertFalse(grid.canPlaceTower(atRow: 3, col: 1))
    }

    func testFixedPadsRestrictPlacementAndSnapMagnetically() {
        let grid = GridMap(
            rows: Constants.TowerDefense.gridRows,
            cols: Constants.TowerDefense.gridCols,
            cellSize: CGSize(width: 39, height: 39),
            origin: CGPoint(x: 0, y: 70)
        )
        grid.loadLevel(LevelDefinition.campaignLevel1)

        XCTAssertEqual(grid.fixedPads.count, 9)
        XCTAssertEqual(grid.buildableCellCount(), 9)

        // Pad cells accept placement (both highGround and lowland)
        XCTAssertTrue(grid.canPlaceTower(atRow: 4, col: 1))
        XCTAssertTrue(grid.canPlaceTower(atRow: 2, col: 3))

        // Non-pad ground cells reject placement
        XCTAssertFalse(grid.canPlaceTower(atRow: 0, col: 0))
        XCTAssertFalse(grid.canPlaceTower(atRow: 4, col: 2))
        XCTAssertFalse(grid.canPlaceTower(atRow: 5, col: 5))

        // Off-center world point near pad (4, 1) snaps magnetically to (4, 1)
        let padCenter = grid.worldPosition(forRow: 4, col: 1)
        let offCenterPoint = CGPoint(x: padCenter.x + grid.cellSize.width * 0.9,
                                     y: padCenter.y - grid.cellSize.height * 0.4)
        let snapped = grid.nearestAvailablePad(
            to: offCenterPoint,
            maxDistance: grid.cellSize.width * 1.8,
            footprint: (rows: 1, cols: 1)
        )
        XCTAssertEqual(snapped?.row, 4)
        XCTAssertEqual(snapped?.col, 1)

        // Once occupied, pad is no longer returned by nearestAvailablePad and count drops
        XCTAssertTrue(grid.placeTower(ObjectIdentifier(NSObject()), atRow: 4, col: 1))
        XCTAssertEqual(grid.buildableCellCount(), 8)
        let snappedAfterOccupied = grid.nearestAvailablePad(
            to: padCenter,
            maxDistance: grid.cellSize.width * 1.8,
            footprint: (rows: 1, cols: 1)
        )
        XCTAssertNil(snappedAfterOccupied)
    }

    // MARK: - Economy Tests

    func testEconomyManager() {
        let economy = EconomyManager(startingResources: 500)
        XCTAssertEqual(economy.resources, 500)
        XCTAssertTrue(economy.canAfford(100))
        XCTAssertTrue(economy.spend(100))
        XCTAssertEqual(economy.resources, 400)
        XCTAssertFalse(economy.canAfford(500))
        XCTAssertFalse(economy.spend(500))
        XCTAssertEqual(economy.resources, 400)
        economy.earn(200)
        XCTAssertEqual(economy.resources, 600)
    }

    func testEconomyReset() {
        let economy = EconomyManager(startingResources: 500)
        economy.spend(300)
        economy.reset(to: 1000)
        XCTAssertEqual(economy.resources, 1000)
    }

    // MARK: - Tower Stats Tests

    func testTowerStatsDurabilityAndRepair() {
        let stats = TowerStatsComponent(
            towerType: .autocannon,
            range: 100,
            fireRate: 8,
            damage: 1,
            reachableAltitudes: [.low, .medium],
            cost: 100
        )
        XCTAssertEqual(stats.level, 1)
        XCTAssertFalse(stats.isDisabled)

        stats.takeBombDamage(stats.maxDurability)
        XCTAssertTrue(stats.isDisabled)
        XCTAssertEqual(stats.durability, 0)

        stats.updateRepair(deltaTime: stats.repairTime)
        XCTAssertFalse(stats.isDisabled)
        XCTAssertEqual(stats.durability, stats.maxDurability)
    }

    func testTowerTypeCosts() {
        XCTAssertEqual(TowerType.autocannon.cost, Constants.TowerDefense.autocannonCost)
        XCTAssertEqual(TowerType.ciws.cost, Constants.TowerDefense.ciwsCost)
        XCTAssertEqual(TowerType.samLauncher.cost, Constants.TowerDefense.samCost)
        XCTAssertEqual(TowerType.interceptor.cost, Constants.TowerDefense.interceptorCost)
        XCTAssertEqual(TowerType.radar.cost, Constants.TowerDefense.radarCost)
    }

    func testTowerTypeAltitudes() {
        XCTAssertTrue(TowerType.autocannon.reachableAltitudes.contains(.micro))
        XCTAssertTrue(TowerType.autocannon.reachableAltitudes.contains(.low))
        XCTAssertTrue(TowerType.autocannon.reachableAltitudes.contains(.medium))
        XCTAssertTrue(TowerType.ciws.reachableAltitudes.contains(.micro))
        XCTAssertTrue(TowerType.ciws.reachableAltitudes.contains(.low))
        XCTAssertFalse(TowerType.samLauncher.reachableAltitudes.contains(.micro))
        XCTAssertFalse(TowerType.interceptor.reachableAltitudes.contains(.micro))
        XCTAssertTrue(TowerType.radar.reachableAltitudes.isEmpty)
    }

    // MARK: - Tower Entity Tests

    func testTowerEntityCreation() {
        let tower = TowerEntity(
            towerType: .autocannon,
            at: (row: 5, col: 3),
            worldPosition: CGPoint(x: 100, y: 200)
        )
        XCTAssertEqual(tower.towerType, .autocannon)
        XCTAssertNotNil(tower.stats)
        XCTAssertNotNil(tower.component(ofType: SpriteComponent.self))
        XCTAssertNotNil(tower.component(ofType: GridPositionComponent.self))
        XCTAssertNotNil(tower.component(ofType: TowerTargetingComponent.self))
        XCTAssertNotNil(tower.component(ofType: TowerRotationComponent.self))

        let gridPos = tower.component(ofType: GridPositionComponent.self)!
        XCTAssertEqual(gridPos.row, 5)
        XCTAssertEqual(gridPos.col, 3)
    }

    func testTowerRangeIndicator() {
        let tower = TowerEntity(
            towerType: .samLauncher,
            at: (row: 5, col: 3),
            worldPosition: CGPoint(x: 100, y: 200)
        )
        let spriteNode = tower.component(ofType: SpriteComponent.self)!.spriteNode
        let baseChildren = spriteNode.children.count // ammo dots for S-300

        tower.showRangeIndicator()
        XCTAssertEqual(spriteNode.children.count, baseChildren + 1) // + range circle

        tower.hideRangeIndicator()
        XCTAssertEqual(spriteNode.children.count, baseChildren)
    }

    // MARK: - Altitude Tests

    func testDroneAltitudeProperties() {
        XCTAssertEqual(DroneAltitude.low.shadowScale, 1.0)
        XCTAssertGreaterThan(DroneAltitude.low.shadowScale, DroneAltitude.medium.shadowScale)
        XCTAssertGreaterThan(DroneAltitude.medium.shadowScale, DroneAltitude.high.shadowScale)

        XCTAssertEqual(DroneAltitude.low.droneVisualScale, 1.0)
        XCTAssertLessThan(DroneAltitude.high.droneVisualScale, 1.0)
    }

    func testAltitudeComponent() {
        let comp = AltitudeComponent(altitude: .medium)
        XCTAssertEqual(comp.altitude, .medium)
        comp.altitude = .high
        XCTAssertEqual(comp.altitude, .high)
    }

    // MARK: - Shadow Tests

    func testShadowComponent() {
        let shadow = ShadowComponent()
        XCTAssertNotNil(shadow.shadowNode)

        let pos = CGPoint(x: 100, y: 200)
        shadow.updateShadow(dronePosition: pos, altitude: .low)
        XCTAssertEqual(
            shadow.shadowNode.position.x,
            pos.x + DroneAltitude.low.shadowOffset.x
        )

        shadow.updateShadow(dronePosition: pos, altitude: .high)
        XCTAssertEqual(
            shadow.shadowNode.position.x,
            pos.x + DroneAltitude.high.shadowOffset.x
        )
    }

    // MARK: - Flight Path Tests

    func testDroneFlightPathToFlyingPath() {
        let waypoints = [
            CGPoint(x: 100, y: 800),
            CGPoint(x: 200, y: 600),
            CGPoint(x: 100, y: 400),
            CGPoint(x: 200, y: 200),
        ]
        let flightPath = DroneFlightPath(
            waypoints: waypoints,
            altitude: .low,
            spawnEdge: .top
        )
        let flyingPath = flightPath.toFlyingPath()
        XCTAssertEqual(flyingPath.startLevel, 800)
        XCTAssertEqual(flyingPath.endLevel, 200)
    }

    func testEmptyFlightPathFallback() {
        let flightPath = DroneFlightPath(
            waypoints: [],
            altitude: .low,
            spawnEdge: .top
        )
        let flyingPath = flightPath.toFlyingPath()
        // Should produce a valid fallback path
        XCTAssertGreaterThan(flyingPath.topLevel, 0)
    }

    // MARK: - Wave Definition Tests

    func testDefaultWaveDefinition() {
        let wave1 = WaveDefinition.defaultWave(number: 1)
        XCTAssertGreaterThan(wave1.droneCount, 0)
        XCTAssertGreaterThan(wave1.speed, 0)
        XCTAssertGreaterThan(wave1.spawnInterval, 0)

        let wave10 = WaveDefinition.defaultWave(number: 10)
        XCTAssertGreaterThan(wave10.droneCount, wave1.droneCount)
        XCTAssertGreaterThan(wave10.speed, wave1.speed)
    }

    func testLevelDefinitionLevel1Exists() {
        let level = LevelDefinition.level1
        XCTAssertEqual(level.gridLayout.count, Constants.TowerDefense.gridRows)
        XCTAssertEqual(level.gridLayout.first?.count, Constants.TowerDefense.gridCols)
        XCTAssertFalse(level.dronePaths.isEmpty)
        XCTAssertFalse(level.waves.isEmpty)
        XCTAssertEqual(level.startingResources, Constants.TowerDefense.startingResources)
    }

    // MARK: - Scene Tests

    func testSceneStartsInMainMenu() {
        let (scene, _) = makeScene()
        XCTAssertEqual(scene.currentPhase, .mainMenu)
    }

    func testSceneStartGame() {
        let (scene, _) = makeScene()
        scene.startGame()
        XCTAssertEqual(scene.currentPhase, .build)
        XCTAssertEqual(scene.score, 0)
        XCTAssertEqual(scene.lives, Constants.TowerDefense.hqLives)
    }

    func testSceneStopGame() {
        let (scene, _) = makeScene()
        scene.startGame()
        XCTAssertEqual(scene.currentPhase, .build)
        scene.stopGame()
        XCTAssertEqual(scene.currentPhase, .mainMenu)
    }

    func testDroneReachingHQDoesNotReduceLivesOutsideCombat() {
        let (scene, _) = makeScene()
        scene.startGame()
        XCTAssertEqual(scene.currentPhase, .build)

        let initialLives = scene.lives
        // onDroneReachedHQ should be no-op outside combat
        scene.onDroneReachedHQ(drone: nil)
        XCTAssertEqual(scene.lives, initialLives)
    }

    func testDroneDestroyedRequiresCombat() {
        let (scene, _) = makeScene()
        scene.startGame()
        XCTAssertEqual(scene.score, 0)
        // onDroneDestroyed should be no-op outside combat
        scene.onDroneDestroyed(drone: nil)
        XCTAssertEqual(scene.score, 0)
    }

    func testStartGameResetsState() {
        let (scene, _) = makeScene()
        scene.startGame()
        XCTAssertEqual(scene.currentPhase, .build)
        XCTAssertEqual(scene.lives, Constants.TowerDefense.hqLives)
        XCTAssertEqual(scene.score, 0)
        XCTAssertEqual(scene.dronesDestroyed, 0)
    }

    // MARK: - Fire Control Tests

    func testFireControlStateReset() {
        var fc = FireControlState()
        fc.reset()
        XCTAssertTrue(fc.decisionLog.isEmpty)
    }

    func testFireControlPlanLaunchNoTracks() {
        var fc = FireControlState()
        let profile = FireControlState.PlanningProfile(
            blastRadius: 100,
            maxRange: nil,
            nominalSpeed: 200,
            acceleration: 1400,
            maxSpeed: 1700
        )
        let plan = fc.planLaunch(
            preferredPoint: nil,
            origin: CGPoint(x: 195, y: 100),
            reservingAssignments: false,
            excludingRocketID: nil,
            profile: profile
        )
        XCTAssertNil(plan)
    }

    func testFireControlSquaredDistance() {
        let a = CGPoint(x: 0, y: 0)
        let b = CGPoint(x: 3, y: 4)
        XCTAssertEqual(FireControlState.squaredDistance(a, b), 25)
    }

    // MARK: - Bullet / Rocket Tests

    func testBulletEntityCreation() {
        let bullet = BulletEntity(damage: 1, startImpact: 1450, imageName: "Bullet")
        XCTAssertNotNil(bullet.component(ofType: SpriteComponent.self))
        XCTAssertNotNil(bullet.component(ofType: ShootComponent.self))
        XCTAssertNotNil(bullet.component(ofType: GeometryComponent.self))
    }

    func testRocketEntityCreation() {
        let spec = Constants.GameBalance.standardRocketSpec
        let rocket = RocketEntity(spec: spec)
        XCTAssertEqual(rocket.blastRadius, spec.blastRadius)
        XCTAssertTrue(rocket.detonatesOnDirectImpact) // standard now has 0 blast radius (single-target)
    }

    func testInterceptorRocketDirectImpact() {
        let spec = Constants.GameBalance.interceptorRocketBaseSpec
        let rocket = RocketEntity(spec: spec)
        XCTAssertTrue(rocket.detonatesOnDirectImpact) // interceptor has 0 blast radius
    }

    // MARK: - Constants Tests

    func testTowerDefenseConstants() {
        XCTAssertEqual(Constants.TowerDefense.gridRows, 16)
        XCTAssertEqual(Constants.TowerDefense.gridCols, 10)
        XCTAssertGreaterThan(Constants.TowerDefense.startingResources, 0)
        XCTAssertGreaterThan(Constants.TowerDefense.hqLives, 0)
        XCTAssertGreaterThan(Constants.TowerDefense.sellRefundPercent, 0)
        XCTAssertLessThanOrEqual(Constants.TowerDefense.sellRefundPercent, 1.0)
    }

    func testRocketSpecs() {
        let standard = Constants.GameBalance.standardRocketSpec
        let shortRange = Constants.GameBalance.shortRangeRapidRocketSpec
        let interceptor = Constants.GameBalance.interceptorRocketBaseSpec

        XCTAssertGreaterThan(standard.maxFlightDistance, shortRange.maxFlightDistance)
        XCTAssertEqual(standard.blastRadius, 0)
        XCTAssertEqual(interceptor.blastRadius, 0) // interceptor = direct hit
        XCTAssertGreaterThan(shortRange.defaultAmmo, standard.defaultAmmo) // rapid has more ammo
    }

    // MARK: - Drone Entity Tests

    func testDroneEntityCanBeCreated() {
        let drone = makeDetachedDrone()
        XCTAssertNotNil(drone.component(ofType: SpriteComponent.self))
        XCTAssertNotNil(drone.component(ofType: FlyingProjectileComponent.self))
    }

    func testDroneIsHitMarking() {
        let drone = makeDetachedDrone()
        XCTAssertFalse(drone.isHit)
        drone.didHit()
        XCTAssertTrue(drone.isHit)
    }

    // MARK: - Drone HP Tests

    func testTakeDamageReducesHealth() {
        let drone = makeDetachedDrone()
        drone.configureHealth(5)
        XCTAssertEqual(drone.health, 5)
        drone.takeDamage(2)
        XCTAssertEqual(drone.health, 3)
        XCTAssertFalse(drone.isHit)
    }

    func testDroneDiesWhenHPReachesZero() {
        let drone = makeDetachedDrone()
        drone.configureHealth(3)
        drone.takeDamage(3)
        XCTAssertEqual(drone.health, 0)
        XCTAssertTrue(drone.isHit)
    }

    func testDroneDiesWhenOverkilled() {
        let drone = makeDetachedDrone()
        drone.configureHealth(2)
        drone.takeDamage(5)
        XCTAssertEqual(drone.health, 0)
        XCTAssertTrue(drone.isHit)
    }

    func testTakeDamageIgnoredWhenAlreadyHit() {
        let drone = makeDetachedDrone()
        drone.configureHealth(3)
        drone.takeDamage(3)
        XCTAssertTrue(drone.isHit)
        // Further damage should be ignored
        drone.takeDamage(1)
        XCTAssertEqual(drone.health, 0)
    }

    func testWaveDefinitionDroneHealth() {
        let wave1 = WaveDefinition.defaultWave(number: 1)
        XCTAssertEqual(wave1.droneHealth, 2) // 2 + (1-1)/2 = 2

        let wave3 = WaveDefinition.defaultWave(number: 3)
        XCTAssertEqual(wave3.droneHealth, 3) // 2 + (3-1)/2 = 3

        let wave5 = WaveDefinition.defaultWave(number: 5)
        XCTAssertEqual(wave5.droneHealth, 4) // 2 + (5-1)/2 = 4

        let wave7 = WaveDefinition.defaultWave(number: 7)
        XCTAssertEqual(wave7.droneHealth, 5) // 2 + (7-1)/2 = 5
    }

    func testWaveDefinitionSpawnBatch() {
        let wave1 = WaveDefinition.defaultWave(number: 1)
        XCTAssertEqual(wave1.spawnBatchSize, 3) // 3 + 1/2 = 3

        let wave2 = WaveDefinition.defaultWave(number: 2)
        XCTAssertEqual(wave2.spawnBatchSize, 4) // 3 + 2/2 = 4

        let wave6 = WaveDefinition.defaultWave(number: 6)
        XCTAssertEqual(wave6.spawnBatchSize, 6) // 3 + 6/2 = 6, capped at 6

        let wave10 = WaveDefinition.defaultWave(number: 10)
        XCTAssertEqual(wave10.spawnBatchSize, 6) // capped at 6

        XCTAssertGreaterThan(wave10.droneCount, wave1.droneCount)
    }

    // MARK: - Tower Durability Tests

    func testTowerDurabilityInitialization() {
        let stats = TowerStatsComponent(
            towerType: .autocannon,
            range: 100, fireRate: 8, damage: 1,
            reachableAltitudes: [.low, .medium, .micro],
            cost: 100
        )
        XCTAssertEqual(stats.durability, 3)
        XCTAssertEqual(stats.maxDurability, 3)
        XCTAssertFalse(stats.isDisabled)
    }

    func testTowerDurabilityByType() {
        XCTAssertEqual(TowerType.autocannon.baseDurability, 3)
        XCTAssertEqual(TowerType.ciws.baseDurability, 2)
        XCTAssertEqual(TowerType.samLauncher.baseDurability, 1)
        XCTAssertEqual(TowerType.interceptor.baseDurability, 1)
        XCTAssertEqual(TowerType.radar.baseDurability, 1)
    }

    func testTowerRepairTimeByType() {
        XCTAssertEqual(TowerType.autocannon.baseRepairTime, 8)
        XCTAssertEqual(TowerType.ciws.baseRepairTime, 10)
        XCTAssertEqual(TowerType.samLauncher.baseRepairTime, 15)
        XCTAssertEqual(TowerType.interceptor.baseRepairTime, 12)
        XCTAssertEqual(TowerType.radar.baseRepairTime, 12)
    }

    func testTowerTakesBombDamage() {
        let stats = TowerStatsComponent(
            towerType: .autocannon,
            range: 100, fireRate: 8, damage: 1,
            reachableAltitudes: [.low, .medium, .micro],
            cost: 100
        )
        stats.takeBombDamage(1)
        XCTAssertEqual(stats.durability, 2)
        XCTAssertFalse(stats.isDisabled)

        stats.takeBombDamage(2)
        XCTAssertEqual(stats.durability, 0)
        XCTAssertTrue(stats.isDisabled)
    }

    func testTowerDisabledAutoRepair() {
        let stats = TowerStatsComponent(
            towerType: .samLauncher,
            range: 200, fireRate: 1.0, damage: 3,
            reachableAltitudes: [.low, .medium, .high],
            cost: 350
        )
        XCTAssertEqual(stats.durability, 1) // S-300 has 1 durability

        stats.takeBombDamage(1)
        XCTAssertTrue(stats.isDisabled)

        // Tick repair timer — should not repair yet
        stats.updateRepair(deltaTime: 10.0)
        XCTAssertTrue(stats.isDisabled) // 10s < 15s repairTime

        // After full repair time
        stats.updateRepair(deltaTime: 5.0)
        XCTAssertFalse(stats.isDisabled) // 10+5 = 15s >= 15s
        XCTAssertEqual(stats.durability, stats.maxDurability)
    }

    func testTowerNotRepairedWhenNotDisabled() {
        let stats = TowerStatsComponent(
            towerType: .autocannon,
            range: 100, fireRate: 8, damage: 1,
            reachableAltitudes: [.low, .medium, .micro],
            cost: 100
        )
        stats.takeBombDamage(1) // 3 -> 2
        XCTAssertFalse(stats.isDisabled)
        stats.updateRepair(deltaTime: 100) // should not repair non-disabled tower
        XCTAssertEqual(stats.durability, 2) // unchanged
    }

    // MARK: - Micro Altitude Tests

    func testMicroAltitudeProperties() {
        XCTAssertEqual(DroneAltitude.micro.droneVisualScale, 0.6)
        XCTAssertEqual(DroneAltitude.micro.displayName, "Micro")
        XCTAssertEqual(DroneAltitude.micro.shadowScale, 1.0)
    }

    func testRegularCasesExcludesMicro() {
        XCTAssertFalse(DroneAltitude.regularCases.contains(.micro))
        XCTAssertTrue(DroneAltitude.regularCases.contains(.low))
        XCTAssertTrue(DroneAltitude.regularCases.contains(.medium))
        XCTAssertTrue(DroneAltitude.regularCases.contains(.high))
    }

    func testMicroAltitudeTargeting() {
        // ZU (autocannon) can target .micro
        XCTAssertTrue(TowerType.autocannon.reachableAltitudes.contains(.micro))
        // ZRPK (ciws) can target .micro
        XCTAssertTrue(TowerType.ciws.reachableAltitudes.contains(.micro))
        // S-300 cannot target .micro
        XCTAssertFalse(TowerType.samLauncher.reachableAltitudes.contains(.micro))
        // Interceptor cannot target .micro
        XCTAssertFalse(TowerType.interceptor.reachableAltitudes.contains(.micro))
        // Radar cannot target anything
        XCTAssertFalse(TowerType.radar.reachableAltitudes.contains(.micro))
    }

    // MARK: - Tower Accuracy Tests

    func testAutocannonAccuracyVsRegular() {
        XCTAssertEqual(TowerType.autocannon.accuracy(against: .low), 0.70)
        XCTAssertEqual(TowerType.autocannon.accuracy(against: .medium), 0.70)
        XCTAssertEqual(TowerType.autocannon.accuracy(against: .high), 0.70)
    }

    func testAutocannonAccuracyVsMicro() {
        XCTAssertEqual(TowerType.autocannon.accuracy(against: .micro), 0.05)
    }

    func testCiwsAccuracyVsRegular() {
        XCTAssertEqual(TowerType.ciws.accuracy(against: .low), 0.90)
    }

    func testCiwsAccuracyVsMicro() {
        XCTAssertEqual(TowerType.ciws.accuracy(against: .micro), 0.15)
    }

    func testRocketTowersAlwaysHit() {
        for altitude in DroneAltitude.allCases {
            XCTAssertEqual(TowerType.samLauncher.accuracy(against: altitude), 1.0)
            XCTAssertEqual(TowerType.interceptor.accuracy(against: altitude), 1.0)
            XCTAssertEqual(TowerType.radar.accuracy(against: altitude), 1.0)
        }
    }

    // MARK: - Best Bombing Target Tests

    /// Helper: place a tower in the scene via TowerPlacementManager.
    private func placeTower(_ type: TowerType, row: Int, col: Int, scene: InPlaySKScene) -> TowerEntity? {
        scene.towerPlacement.selectTowerType(type)
        return scene.towerPlacement.placeTower(at: (row: row, col: col), economy: scene.economyManager)
    }

    func testBombingTargetIsolatedSAM() {
        let (scene, _) = makeScene()
        scene.startGame()

        // Place an isolated S-300 on a fixed pad — no anti-micro tower nearby
        let sam = placeTower(.samLauncher, row: 1, col: 1, scene: scene)
        XCTAssertNotNil(sam)

        let target = scene.bestBombingTarget()
        XCTAssertTrue(target === sam, "Isolated S-300 should be a valid bombing target")
    }

    func testBombingTargetCoveredBySAMNearZU() {
        let (scene, _) = makeScene()
        scene.startGame()

        // Place S-300 at (1, 1) and ZU at (4, 1) highGround (range 144 pt, distance ~97.5 pt).
        let sam = placeTower(.samLauncher, row: 1, col: 1, scene: scene)
        let zu = placeTower(.autocannon, row: 4, col: 1, scene: scene)
        XCTAssertNotNil(sam)
        XCTAssertNotNil(zu)

        let target = scene.bestBombingTarget()
        XCTAssertNil(target, "S-300 covered by ZU should not be a valid bombing target")
    }

    func testBombingTargetDisabledZUDoesNotCover() {
        let (scene, _) = makeScene()
        scene.startGame()

        // Place S-300 at (1, 1) and ZU at (4, 1) highGround.
        let sam = placeTower(.samLauncher, row: 1, col: 1, scene: scene)
        let zu = placeTower(.autocannon, row: 4, col: 1, scene: scene)
        XCTAssertNotNil(sam)
        XCTAssertNotNil(zu)

        // Disable the ZU by depleting its durability
        zu!.stats!.takeBombDamage(zu!.stats!.maxDurability)
        XCTAssertTrue(zu!.stats!.isDisabled)

        let target = scene.bestBombingTarget()
        XCTAssertTrue(target === sam, "S-300 should be targetable when covering ZU is disabled")
    }

    func testBombingTargetOnlyAntiMicroTowersReturnsNil() {
        let (scene, _) = makeScene()
        scene.startGame()

        // Place only anti-micro towers
        let zu = placeTower(.autocannon, row: 1, col: 1, scene: scene)
        XCTAssertNotNil(zu)

        let target = scene.bestBombingTarget()
        XCTAssertNil(target, "Only anti-micro towers on field — no valid bombing target")
    }

    // MARK: - Wave Mine Layer Tests

    func testSamLauncherMagazine() {
        let stats = TowerStatsComponent(
            towerType: .samLauncher,
            range: 200, fireRate: 1.0, damage: 3,
            reachableAltitudes: [.low, .medium, .high, .ballistic],
            cost: 350
        )
        XCTAssertEqual(stats.magazineAmmo, 4)
        XCTAssertFalse(stats.isReloading)

        // Consume all 4 rounds
        for i in (1...4).reversed() {
            XCTAssertEqual(stats.magazineAmmo, i)
            XCTAssertTrue(stats.consumeAmmo())
        }
        XCTAssertEqual(stats.magazineAmmo, 0)
        XCTAssertTrue(stats.isReloading)

        // Can't fire while reloading
        XCTAssertFalse(stats.consumeAmmo())

        // Tick reload timer partially
        stats.updateMagazineReload(deltaTime: 6.0)
        XCTAssertTrue(stats.isReloading) // 6s < 12s
        XCTAssertEqual(stats.reloadProgress, 0.5, accuracy: 0.01)

        // Complete reload
        stats.updateMagazineReload(deltaTime: 6.0)
        XCTAssertFalse(stats.isReloading)
        XCTAssertEqual(stats.magazineAmmo, 4)

        // Non-magazine tower has nil ammo
        let autoStats = TowerStatsComponent(
            towerType: .autocannon,
            range: 120, fireRate: 8, damage: 1,
            reachableAltitudes: [.low, .medium, .micro],
            cost: 100
        )
        XCTAssertNil(autoStats.magazineAmmo)
        XCTAssertFalse(autoStats.isReloading)
        XCTAssertFalse(autoStats.consumeAmmo())
    }

    func testSamLauncherReplenishMagazine() {
        let stats = TowerStatsComponent(
            towerType: .samLauncher,
            range: 200, fireRate: 1.0, damage: 3,
            reachableAltitudes: [.low, .medium, .high, .ballistic],
            cost: 350
        )
        // Deplete magazine
        for _ in 0..<4 { stats.consumeAmmo() }
        XCTAssertTrue(stats.isReloading)

        // Replenish instantly
        stats.replenishMagazine()
        XCTAssertFalse(stats.isReloading)
        XCTAssertEqual(stats.magazineAmmo, 4)
    }

    func testInterceptorMagazine() {
        let stats = TowerStatsComponent(
            towerType: .interceptor,
            range: 150, fireRate: 2.0, damage: 2,
            reachableAltitudes: [.low, .medium, .high, .ballistic],
            cost: Constants.TowerDefense.interceptorCost
        )
        XCTAssertEqual(stats.magazineAmmo, 6)
        XCTAssertFalse(stats.isReloading)

        // Consume all 6 rounds
        for i in (1...6).reversed() {
            XCTAssertEqual(stats.magazineAmmo, i)
            XCTAssertTrue(stats.consumeAmmo())
        }
        XCTAssertEqual(stats.magazineAmmo, 0)
        XCTAssertTrue(stats.isReloading)

        // Can't fire while reloading
        XCTAssertFalse(stats.consumeAmmo())

        // Tick reload timer partially
        stats.updateMagazineReload(deltaTime: 4.0)
        XCTAssertTrue(stats.isReloading) // 4s < 8s
        XCTAssertEqual(stats.reloadProgress, 0.5, accuracy: 0.01)

        // Complete reload
        stats.updateMagazineReload(deltaTime: 4.0)
        XCTAssertFalse(stats.isReloading)
        XCTAssertEqual(stats.magazineAmmo, 6)
    }

    func testWaveDefinitionMineLayerCount() {
        let wave1 = WaveDefinition.defaultWave(number: 1)
        XCTAssertEqual(wave1.mineLayerCount, 0) // No mine layers before wave 3

        let wave3 = WaveDefinition.defaultWave(number: 3)
        XCTAssertEqual(wave3.mineLayerCount, 1) // Mine layers from wave 3+
    }

    // MARK: - Scene Lifecycle Tests

    func testSceneDelegateRootViewController() {
        let navigationController = SceneDelegate.makeRootViewController()
        XCTAssertTrue(navigationController.isNavigationBarHidden)
        XCTAssertTrue(navigationController.viewControllers.first is GameViewController)
    }

    func testInfoPlistContainsSceneManifest() {
        let manifest = Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") as? [String: Any]
        XCTAssertNotNil(manifest)

        let configurations = manifest?["UISceneConfigurations"] as? [String: Any]
        let applicationSessions = configurations?["UIWindowSceneSessionRoleApplication"] as? [[String: Any]]
        let defaultSession = applicationSessions?.first
        XCTAssertEqual(defaultSession?["UISceneConfigurationName"] as? String, AppDelegate.defaultSceneConfigurationName)
        XCTAssertEqual(defaultSession?["UISceneDelegateClassName"] as? String, "PVOGame.SceneDelegate")
    }

    func testStopGameClearsDebugOverlays() {
        let (scene, _) = makeScene()
        scene.startGame()
        scene.startCombatPhase()
        scene.logKill(weapon: "Gun", enemy: "Shahed")

        XCTAssertNil(scene.debugWaveInfoLabel)
        XCTAssertNil(scene.debugKillLogLabel)
        XCTAssertFalse(scene.debugKillLogLines.isEmpty)

        scene.stopGame()

        XCTAssertNil(scene.debugWaveInfoLabel)
        XCTAssertNil(scene.debugKillLogLabel)
        XCTAssertTrue(scene.debugKillLogLines.isEmpty)
    }

    func testEndOverlayInputDelayBlocksImmediateTaps() {
        let (scene, _) = makeScene()
        scene.startGame()

        let shownAt: TimeInterval = 100.0
        scene.lockEndOverlayInput(now: shownAt)

        XCTAssertFalse(scene.isEndOverlayInputEnabled(at: shownAt))
        XCTAssertFalse(scene.isEndOverlayInputEnabled(at: shownAt + Constants.TowerDefense.endOverlayInputDelay - 0.05))
        XCTAssertTrue(scene.isEndOverlayInputEnabled(at: shownAt + Constants.TowerDefense.endOverlayInputDelay))

        scene.startGame()
        XCTAssertTrue(scene.isEndOverlayInputEnabled(at: 0))
    }

    func testTowerPaletteShowsFixedAvailableTowersAndCooldowns() {
        let (scene, _) = makeScene()
        let palette = TowerPaletteManager()
        palette.setAvailableTowers([.autocannon, .radar, .oilRefinery])
        palette.setup(in: scene, safeBottom: 0)

        XCTAssertEqual(palette.slots, [.autocannon, .radar, .oilRefinery])
        XCTAssertFalse(palette.isOnCooldown(at: 0))

        // Select and consume autocannon -> enters cooldown
        XCTAssertTrue(palette.handleTap(nodeName: "paletteCard_0"))
        XCTAssertEqual(palette.selectedTowerType, .autocannon)
        XCTAssertEqual(palette.consumeSelected(), .autocannon)
        XCTAssertTrue(palette.isOnCooldown(at: 0))
        XCTAssertNil(palette.selectedTowerType)

        // Cannot select while cooling down
        XCTAssertTrue(palette.handleTap(nodeName: "paletteCard_0"))
        XCTAssertNil(palette.selectedTowerType)

        // Cooldown expires after placementCooldown seconds
        palette.update(deltaTime: TowerType.autocannon.placementCooldown)
        XCTAssertFalse(palette.isOnCooldown(at: 0))
        XCTAssertTrue(palette.handleTap(nodeName: "paletteCard_0"))
        XCTAssertEqual(palette.selectedTowerType, .autocannon)
    }

    func testTowerPaletteAffordabilityAndInstantCooldowns() {
        let (scene, _) = makeScene()
        let palette = TowerPaletteManager()
        palette.setAvailableTowers([.autocannon, .oilRefinery])
        palette.setup(in: scene, safeBottom: 0)

        palette.updateAffordability(resources: 150)
        XCTAssertTrue(palette.isReady(at: 0, resources: 150))
        XCTAssertFalse(palette.isReady(at: 1, resources: 150))

        palette.instantCooldowns = true
        _ = palette.consumeCard(at: 0)
        XCTAssertFalse(palette.isOnCooldown(at: 0))
    }

    func testGameViewControllerPresentsSceneOnLayout() {
        let controller = GameViewController()
        controller.loadViewIfNeeded()
        let skView = controller.view as? SKView
        XCTAssertNotNil(skView)
        XCTAssertNil(skView?.scene)

        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.viewDidLayoutSubviews()

        XCTAssertTrue(skView?.scene is InPlaySKScene)
        XCTAssertEqual(skView?.scene?.size, CGSize(width: 390, height: 844))
    }

    func testCampaignLevel1FollowsTutorialDesignRules() {
        let level = LevelDefinition.campaignLevel1
        XCTAssertEqual(level.availableTowers, [.autocannon])
        XCTAssertFalse(level.abilitiesEnabled)
        XCTAssertEqual(level.waves.count, 3)
        XCTAssertEqual(level.startingResources, 200)
        XCTAssertEqual(level.waveCompletionBonus, 65)
        XCTAssertEqual(Constants.Shahed.hqDamage, 2)
        let wave1MaxDP = level.waves[0].shahedCount * Constants.Shahed.reward + level.waveCompletionBonus
        XCTAssertGreaterThanOrEqual(wave1MaxDP, TowerType.autocannon.cost)
        let totalShaheds = level.waves.reduce(0) { $0 + $1.shahedCount }
        let maxTotalDP = level.startingResources
            + totalShaheds * Constants.Shahed.reward
            + max(0, level.waves.count - 1) * level.waveCompletionBonus
        XCTAssertLessThanOrEqual(maxTotalDP, 700)
        let hasConcealed = level.gridLayout.flatMap { $0 }.contains(CellTerrain.concealed.rawValue)
        XCTAssertFalse(hasConcealed)
        XCTAssertEqual(CampaignManager.shared.levels.first?.waveCount, 3)
    }

    func testStartGameHidesUnusedAbilityButtons() {
        let (scene, _) = makeScene()
        scene.selectedLevel = LevelDefinition.campaignLevel1
        scene.startGame()

        XCTAssertNil(scene.abilityManager.fighterButton)
        XCTAssertNil(scene.abilityManager.barrageButton)
        XCTAssertNil(scene.abilityManager.reloadButton)

        // Level 2 has no rocket towers: fighter and barrage show, reload stays hidden
        scene.selectedLevel = LevelDefinition.campaignLevel2
        scene.startGame()

        XCTAssertNotNil(scene.abilityManager.fighterButton)
        XCTAssertNotNil(scene.abilityManager.barrageButton)
        XCTAssertNil(scene.abilityManager.reloadButton)
    }

    func testEarlyStartButtonShowsActionAndBonus() {
        let (scene, _) = makeScene()
        scene.selectedLevel = LevelDefinition.campaignLevel1
        scene.selectedCampaignLevelId = CampaignManager.shared.levels.first?.id
        scene.startGame()

        XCTAssertEqual(scene.startWaveLabel?.text, "START WAVE")
        XCTAssertEqual(scene.startWaveBonusGroup?.isHidden, false)
        XCTAssertEqual(scene.startWaveBonusLabel?.text, "+30")
        XCTAssertEqual(scene.waveLabel?.text, "WAVE 0/3")

        scene.interWaveCountdown = 0
        scene.updateStartWaveButton()
        XCTAssertEqual(scene.startWaveLabel?.text, "START WAVE")
        XCTAssertEqual(scene.startWaveBonusGroup?.isHidden, true)
    }

    func testCaptureAllSevenUIScreensIfRequested() throws {
        let triggerPath = "/tmp/pvo_capture_ui.trigger"
        let envDir = ProcessInfo.processInfo.environment["PVO_CAPTURE_UI_DIR"]
        let fileDir = (try? String(contentsOfFile: triggerPath, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let outputDir = (envDir?.isEmpty == false ? envDir : fileDir),
              !outputDir.isEmpty else {
            return
        }

        let dirURL = URL(fileURLWithPath: outputDir, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first,
              let nav = window.rootViewController as? UINavigationController,
              let gameVC = nav.viewControllers.first as? GameViewController,
              let skView = gameVC.view as? SKView,
              let scene = skView.scene as? InPlaySKScene else {
            XCTFail("Expected live GameViewController with InPlaySKScene in key window")
            return
        }

        func pump(_ duration: TimeInterval = 0.25) {
            RunLoop.current.run(until: Date().addingTimeInterval(duration))
        }

        func capture(_ filename: String) throws {
            pump(0.30)
            let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
            let image = renderer.image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            guard let png = image.pngData() else {
                XCTFail("Failed to encode PNG for \(filename)")
                return
            }
            try png.write(to: dirURL.appendingPathComponent(filename))
        }

        // 1. Main Menu
        scene.stopGame()
        scene.showMainMenu()
        try capture("01_main_menu.png")

        // 2. Campaign Select
        scene.showLevelSelect()
        try capture("02_campaign_select.png")

        // 3. Gameplay Build (Campaign Level 1)
        let level1 = CampaignManager.shared.levels[0]
        scene.selectedLevel = level1.definition
        scene.selectedCampaignLevelId = level1.id
        scene.startGame()
        // Dismiss announcement banners for clean build HUD inspection
        scene.enumerateChildNodes(withName: "//*") { node, _ in
            if let label = node as? SKLabelNode,
               (label.text == "WAVE 1" || label.text == level1.name.uppercased()) {
                node.parent?.removeFromParent()
            }
        }
        try capture("03_gameplay_build.png")
        if let startBtn = scene.startWaveButton {
            scene.setTacticalButtonPressed(startBtn, pressed: true, animated: false)
            try capture("03b_gameplay_build_pressed.png")
            scene.setTacticalButtonPressed(startBtn, pressed: false, animated: false)
        }

        // 4. Gameplay Combat (place one ZU on a high-ground pad and start wave 1)
        if let pad = scene.gridMap.fixedPads.first {
            scene.towerPlacement.selectTowerType(.autocannon)
            _ = scene.towerPlacement.placeTower(at: (pad.row, pad.col), economy: scene.economyManager)
            scene.towerPlacement.selectTowerType(nil)
        }
        scene.startCombatPhase()
        pump(2.2)
        try capture("04_gameplay_combat.png")

        // 5. Pause Menu
        scene.presentPauseMenu()
        try capture("05_pause_menu.png")
        if let pauseMenu = scene.view?.subviews.compactMap({ $0 as? InGameSettingsMenu }).first,
           let resumeBtn = pauseMenu.arrangedSubviews.compactMap({ $0 as? UIButton }).first {
            resumeBtn.isHighlighted = true
            pump(0.1)
            try capture("05b_pause_menu_pressed.png")
            resumeBtn.isHighlighted = false
            pump(0.18)
        }

        // 6. Victory (show 2/3 stars so both filled gold stars and empty recessed slot are verified)
        scene.resumeGame()
        scene.score = 1250
        scene.dronesDestroyed = 18
        scene.lives = 14
        let level2 = CampaignManager.shared.levels[1]
        scene.selectedCampaignLevelId = level2.id
        scene.showCampaignVictory()
        try capture("06_victory.png")

        // 7. Defeat
        scene.enumerateChildNodes(withName: "//victoryOverlay") { node, _ in node.removeFromParent() }
        scene.gameWaveResults = [
            (wave: 1, kills: 10, leaked: 0, livesLost: 0),
            (wave: 2, kills: 12, leaked: 1, livesLost: 2),
            (wave: 3, kills: 8, leaked: 4, livesLost: 18),
        ]
        scene.gameTotalLeakedByType = ["Shahed": 5]
        scene.lives = 0
        scene.triggerGameOver()
        try capture("07_defeat.png")
    }

    func testPauseMenuButtonsHaveEqualHeight() {
        let menu = InGameSettingsMenu(
            frame: CGRect(x: 0, y: 0, width: 310, height: Constants.GameBalance.settingsMenuHeight),
            onResume: {},
            onRestart: {},
            onExit: {}
        )
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        host.addSubview(menu)
        NSLayoutConstraint.activate([
            menu.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            menu.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            menu.widthAnchor.constraint(equalToConstant: 310),
            menu.heightAnchor.constraint(equalToConstant: Constants.GameBalance.settingsMenuHeight),
        ])
        host.layoutIfNeeded()

        let buttons = menu.arrangedSubviews.compactMap { $0 as? UIButton }
        XCTAssertEqual(buttons.count, 3)
        let expectedHeight = buttons[0].frame.height
        XCTAssertGreaterThanOrEqual(expectedHeight, 44.0)
        for button in buttons {
            XCTAssertEqual(button.frame.height, expectedHeight, accuracy: 0.5)
        }
    }

    func testStarRatingNodeRendersFilledAndEmptySlots() {
        let node = InPlaySKScene.makeStarRatingNode(earned: 2, total: 3, starSize: 24, spacing: 6)
        XCTAssertEqual(node.children.count, 3)
        XCTAssertEqual(node.children[0].name, "starFilled_0")
        XCTAssertEqual(node.children[1].name, "starFilled_1")
        XCTAssertEqual(node.children[2].name, "starEmpty_2")
    }

    func testTacticalButtonsDepressAndRelease() {
        let scene = InPlaySKScene(size: CGSize(width: 402, height: 874))
        let pair = scene.makeTacticalButton(
            title: "START WAVE",
            role: .hudNeutral,
            size: CGSize(width: 196, height: 36),
            name: "startWaveButton"
        )
        XCTAssertGreaterThanOrEqual(pair.button.size.height, 44.0, "SpriteKit HUD button hit target must be >= 44pt")
        let content = pair.button.childNode(withName: "tacticalButtonContent")
        XCTAssertNotNil(content)
        XCTAssertEqual(content?.position.y ?? 99, 0.0, accuracy: 0.01)

        scene.setTacticalButtonPressed(pair.button, pressed: true, animated: false)
        XCTAssertEqual(content?.position.y ?? 99, -InPlaySKScene.tacticalButtonPressTravelY, accuracy: 0.01)
        XCTAssertEqual(pair.button.position.y, 0.0, accuracy: 0.01, "Hit target must stay stationary while content depresses")

        scene.setTacticalButtonPressed(pair.button, pressed: false, animated: false)
        XCTAssertEqual(content?.position.y ?? 99, 0.0, accuracy: 0.01)

        let uikitBtn = TacticalPressButton(frame: CGRect(x: 0, y: 0, width: 44, height: 36))
        XCTAssertTrue(uikitBtn.point(inside: CGPoint(x: 22, y: -3), with: nil), "UIKit button hit target must expand to >= 44pt")
        uikitBtn.isHighlighted = true
        XCTAssertEqual(uikitBtn.transform, .identity, "UIKit button hit frame must stay stationary")
        XCTAssertEqual(uikitBtn.currentPressOffsetY, TacticalPressButton.pressTravelY, accuracy: 0.01)
        XCTAssertEqual(uikitBtn.visualContainerView.transform.ty, TacticalPressButton.pressTravelY, accuracy: 0.01)
        uikitBtn.isHighlighted = false
        XCTAssertEqual(uikitBtn.currentPressOffsetY, 0.0, accuracy: 0.01)
        XCTAssertEqual(uikitBtn.visualContainerView.transform.ty, 0.0, accuracy: 0.01)
    }

    func testDragDetachGlidesSmoothlyWithoutTeleport() {
        let skView = SKView(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        let scene = InPlaySKScene(size: skView.bounds.size)
        skView.presentScene(scene)
        scene.selectedLevel = CampaignManager.shared.levels[0].definition
        scene.selectedCampaignLevelId = CampaignManager.shared.levels[0].id
        scene.startGame()

        guard let pad = scene.gridMap.fixedPads.first,
              let preview = scene.towerPlacement.createDragPreview(type: .autocannon, at: (pad.row, pad.col)) else {
            XCTFail("Expected drag preview on pad")
            return
        }
        let padPos = preview.sprite.position
        let detachTarget = CGPoint(x: padPos.x + 70, y: padPos.y + 40)

        scene.towerPlacement.moveDragPreviewFreeform(
            sprite: preview.sprite,
            range: preview.range,
            type: .autocannon,
            to: detachTarget,
            fromSnapped: true,
            duration: 0.10
        )

        XCTAssertNotNil(preview.sprite.action(forKey: "freeformCatchup"), "Detaching from a pad must animate smoothly")
        XCTAssertEqual(preview.sprite.position.x, padPos.x, accuracy: 0.01, "Sprite must not teleport on detach")
        XCTAssertEqual(preview.sprite.position.y, padPos.y, accuracy: 0.01, "Sprite must not teleport on detach")

        // Subsequent freeform move during glide must not cancel the catch-up animation or teleport
        let nextTarget = CGPoint(x: detachTarget.x + 15, y: detachTarget.y + 10)
        scene.towerPlacement.moveDragPreviewFreeform(
            sprite: preview.sprite,
            range: preview.range,
            type: .autocannon,
            to: nextTarget,
            fromSnapped: false,
            duration: 0.10
        )
        XCTAssertNotNil(preview.sprite.action(forKey: "freeformCatchup"))
        XCTAssertEqual(preview.sprite.position.x, padPos.x, accuracy: 0.01)
        XCTAssertTrue(preview.range.isHidden, "Flat un-occluded range circle should stay hidden when invalid/freeform")

        // Verify asymmetric snap hysteresis: 2.35x cellSize stays locked when already snapped, detaches beyond 2.65x
        let cellW = scene.gridMap.cellSize.width
        let withinHysteresis = CGPoint(x: padPos.x, y: padPos.y - cellW * 2.35)
        let kept = scene.resolvedPlacementGridPos(
            for: withinHysteresis,
            towerType: .autocannon,
            currentSnapped: (pad.row, pad.col)
        )
        XCTAssertNotNil(kept, "Hysteresis should keep pad locked within 2.55x cellSize")
    }

    func testCapturePlacementFlowIfRequested() throws {
        let triggerPath = "/tmp/pvo_capture_placement.trigger"
        guard FileManager.default.fileExists(atPath: triggerPath) else { return }
        let outDir = (try? String(contentsOfFile: triggerPath, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let dir = (outDir?.isEmpty == false) ? outDir! : "/tmp/pvo_placement"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first,
              let nav = window.rootViewController as? UINavigationController,
              let gameVC = nav.viewControllers.first as? GameViewController,
              let skView = gameVC.view as? SKView,
              let scene = skView.scene as? InPlaySKScene else {
            XCTFail("Expected live GameViewController with InPlaySKScene in key window")
            return
        }

        func pump(_ seconds: TimeInterval) {
            RunLoop.current.run(until: Date().addingTimeInterval(seconds))
        }
        func capture(_ filename: String) throws {
            pump(0.25)
            let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
            let img = renderer.image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            guard let data = img.pngData() else {
                XCTFail("Failed to encode \(filename)")
                return
            }
            try data.write(to: URL(fileURLWithPath: "\(dir)/\(filename)"))
        }

        scene.stopGame()

        let level1 = CampaignManager.shared.levels[0]
        scene.selectedLevel = level1.definition
        scene.selectedCampaignLevelId = level1.id
        scene.startGame()
        scene.enumerateChildNodes(withName: "//*") { node, _ in
            if let label = node as? SKLabelNode,
               (label.text == "WAVE 1" || label.text == level1.name.uppercased()) {
                node.parent?.removeFromParent()
            }
        }

        // 1. Card selected (tap-to-place mode)
        _ = scene.towerPalette.handleTap(nodeName: "paletteCard_0")
        scene.towerPlacement.selectTowerType(scene.towerPalette.selectedTowerType)
        try capture("01_card_selected.png")

        // 2. Dragging over high-ground pad
        scene.towerPalette.deselect()
        scene.towerPlacement.selectTowerType(nil)
        scene.towerPlacement.showPadHighlights(for: .autocannon)
        scene.towerPalette.grayOutCard(at: 0)
        let hgPad = scene.gridMap.fixedPads.first {
            scene.gridMap.cell(atRow: $0.row, col: $0.col)?.terrain == .highGround
        } ?? scene.gridMap.fixedPads.first!
        let groundPad = scene.gridMap.fixedPads.first {
            scene.gridMap.cell(atRow: $0.row, col: $0.col)?.terrain != .highGround
        } ?? scene.gridMap.fixedPads.first!

        let dragHG = scene.towerPlacement.createDragPreview(type: .autocannon, at: (hgPad.row, hgPad.col))
        try capture("02_drag_valid_highground.png")
        dragHG?.sprite.removeFromParent()
        dragHG?.range.removeFromParent()

        // 3. Dragging over regular ground pad
        let dragGround = scene.towerPlacement.createDragPreview(type: .autocannon, at: (groundPad.row, groundPad.col))
        try capture("03_drag_valid_ground.png")
        dragGround?.sprite.removeFromParent()
        dragGround?.range.removeFromParent()

        // 4. Dragging freeform over invalid empty grass
        let invalidPos = CGPoint(x: scene.frame.midX, y: scene.frame.midY + 60)
        let dragInvalid = scene.towerPlacement.createDragPreviewFreeform(type: .autocannon, at: invalidPos)
        try capture("04_drag_invalid_freeform.png")
        dragInvalid?.sprite.removeFromParent()
        dragInvalid?.range.removeFromParent()

        // 5. Invalid feedback + placed tower selected + cooldown curtain
        scene.towerPlacement.clearPadHighlights()
        scene.towerPalette.restoreCard(at: 0)
        scene.towerPlacement.selectTowerType(.autocannon)
        if let placed = scene.towerPlacement.placeTower(at: (hgPad.row, hgPad.col), economy: scene.economyManager) {
            scene.towerPalette.consumeCard(at: 0)
            scene.towerPlacement.selectTowerType(nil)
            scene.handleTowerTap(placed)
        }
        scene.showInvalidPlacementFeedback(reason: .insufficientFunds(needed: 100, have: 50), at: CGPoint(x: scene.frame.midX, y: scene.frame.midY - 20))
        pump(0.15)
        try capture("05_feedback_selected_cooldown.png")
    }
}
