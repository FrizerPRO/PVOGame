//
//  InPlaySKScene.swift
//  PVOGame
//
//  Tower Defense mode — top-down view, portrait orientation.
//  Drones fly above towers along predefined grid routes.
//

import UIKit
import SpriteKit
import GameplayKit

class InPlaySKScene: SKScene {

    // MARK: - Game Phase

    enum GamePhase {
        case mainMenu
        case build
        case combat
        case waveComplete
        case gameOver
    }

    // MARK: - Properties

    var entities = [GKEntity]()
    var entityIdentifiers = Set<ObjectIdentifier>()
    var lastUpdateTime: TimeInterval = 0
    let collisionDelegate = CollisionDetectedInGame()

    private(set) var gridMap: GridMap!
    var waveManager: WaveManager!
    private(set) var economyManager: EconomyManager!
    private(set) var towerPlacement: TowerPlacementManager!
    var settlementManager: SettlementManager?
    var fireControl = FireControlState()
    let militaryAidManager = MilitaryAidManager()
    let synergyManager = TowerSynergyManager()
    var selectedLevel: LevelDefinition = LevelDefinition.level1
    var selectedCampaignLevelId: String?  // nil = endless mode
    var currentPhase: GamePhase = .mainMenu
    var score = 0
    var lives = Constants.TowerDefense.hqLives
    var dronesDestroyed = 0

    var activeDrones = [AttackDroneEntity]()
    var activeRockets = [RocketEntity]()
    // Per-frame caches (rebuilt once per combat frame in rebuildFrameCaches)
    var aliveDrones = [AttackDroneEntity]()
    var aliveNonMineLayerDrones = [AttackDroneEntity]()
    var aliveMissileCount = 0
    var cachedMissileAlertActive = false
    var activeRadars = [(position: CGPoint, rangeSq: CGFloat)]()
    // Per-radar night visuals (range circle + spotted-drone dots) live in
    // RadarComponent; the scene no longer tracks per-tower marker dots.
    var orlanSpottedTowers = [(id: ObjectIdentifier, position: CGPoint)]()
    var elapsedGameplayTime: TimeInterval = 0
    var interWaveCountdown: TimeInterval = 0
    let firstWaveCountdown: TimeInterval = 15.0
    let normalWaveCountdown: TimeInterval = 3.0
    var gameSpeed: CGFloat = 1.0
    var pendingMissileSpawns = 0
    var pendingHarmSpawns = 0
    var pendingShahedSpawns = 0

    // Wave statistics for summary overlay
    var waveKills = 0
    var waveLeaked = 0
    var waveKillsByType = [String: Int]()
    var waveLeakedByType = [String: Int]()
    var waveTotalSpawned = 0
    var waveSettlementHits = 0
    var waveTowerKills = [ObjectIdentifier: Int]()  // tower ID -> kills
    // Per-game stats for game over recap
    var gameWaveResults = [(wave: Int, kills: Int, leaked: Int, livesLost: Int)]()
    var gameTotalKillsByType = [String: Int]()
    var gameTotalLeakedByType = [String: Int]()
    var waveLivesAtStart = 0

    var normalSpeed: CGFloat = 1.0

    var activeDroneCount: Int { activeDrones.count }
    var activeDronesForTowers: [AttackDroneEntity] { aliveDrones }
    var isGameOver: Bool { currentPhase == .gameOver }
    var isMissileAlertActive: Bool { cachedMissileAlertActive }

    var waveHasPendingMissiles: Bool {
        guard let wm = waveManager else { return false }
        return wm.hasPendingMissileSalvos || wm.hasPendingHarmSalvos
    }

    // Compatibility stubs for MineLayerDroneEntity AI (no player gun in TD mode)
    var mainGun: GunEntity? { nil }
    var isGunThreatAssessmentActive: Bool { false }

    // HUD
    var hudNode: SKNode?
    var resourceLabel: SKLabelNode?
    var waveLabel: SKLabelNode?
    var livesLabel: SKLabelNode?
    var startWaveButton: SKSpriteNode?
    var startWaveLabel: SKLabelNode?
    var startWaveBonusGroup: SKNode?
    var startWaveBonusLabel: SKLabelNode?
    var debugWaveInfoLabel: SKLabelNode?
    var debugKillLogLabel: SKLabelNode?
    var debugKillLogLines: [String] = []
    var endOverlayInputUnlockTime: TimeInterval = 0

    // Tactile press tracking for SpriteKit buttons
    weak var pressedTacticalButton: SKSpriteNode?
    var pressedTacticalButtonIsInside = false
    let tacticalButtonHaptic = UIImpactFeedbackGenerator(style: .light)
    let snapSelectionHaptic = UISelectionFeedbackGenerator()

    // Tower palette
    let towerPalette = TowerPaletteManager()

    // Grid visuals
    var gridLayer: SKNode?
    var concealedLayer: SKNode?
    var droneLayer: SKNode?
    var shadowLayer: SKNode?

    // Safe area insets (in scene coordinates, bottom-left origin)
    var safeTop: CGFloat = 0
    var safeBottom: CGFloat = 0

    // Settings
    var settingsButton: SettingsButton?
    var settingsMenu: InGameSettingsMenu?
    var pauseBackdropView: UIView?

    // Haptic feedback (prepared lazily, reused across taps)
    lazy var errorHaptic: UINotificationFeedbackGenerator = {
        let gen = UINotificationFeedbackGenerator()
        gen.prepare()
        return gen
    }()

    // Speed toggle
    var speedButton: SKSpriteNode?
    var speedLabel: SKLabelNode?

    // Off-screen miner drone indicator
    var offscreenIndicator: SKNode?

    // Night overlay
    var nightOverlay: SKSpriteNode?
    var nightOverlayShader: SKShader?
    var nightHoles = [NightHole]()
    var isNightWave = false

    /// Frozen "last seen" radar blip per drone — gun towers (autocannon/ciws/
    /// gepard/pzrk) shoot at these positions during night instead of the
    /// drone's actual position. Populated by RadarComponent every time its
    /// sweep line crosses a drone's bearing. `expiry` matches the visual blip
    /// fade-out so stale entries are ignored automatically.
    struct NightBlip { let position: CGPoint; let expiry: TimeInterval }
    var nightBlips = [ObjectIdentifier: NightBlip]()

    // Ability manager
    var abilityManager = AbilityManager()

    // Active swarm clouds (for update loop)
    var activeSwarmClouds = [SwarmCloudEntity]()

    // Node pools for recycling frequently created/destroyed nodes
    var tracerPool = [SKSpriteNode]()
    var smokePuffPool = [SKSpriteNode]()
    var explosionPool = [SKSpriteNode]()
    let nodePoolCapacity = 100

    // Fire control sync guard — ensures sync runs at most once per frame
    var fireControlSyncedThisFrame = false
    // Rocket retarget budget — limits expensive planLaunch() calls per frame
    var rocketRetargetBudget = 0
    let maxRetargetsPerFrame = 3

    deinit {
        removeAutoPauseObservers()
    }

    // MARK: - Scene Setup

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        size = view.bounds.size
        backgroundColor = UIColor(red: 0.12, green: 0.14, blue: 0.12, alpha: 1)
        physicsWorld.contactDelegate = collisionDelegate
        physicsWorld.gravity = .zero
        collisionDelegate.gameScene = self

        // Safe area: view.safeAreaInsets.top = notch/Dynamic Island, bottom = home indicator
        let insets = view.safeAreaInsets
        safeTop = insets.top
        safeBottom = insets.bottom

        setupGrid()
        setupGridVisuals()
        setupHUD()
        setupTowerPalette()
        setupSettingsButton(view)
        setupSettingsMenu(view)
        registerAutoPauseObservers()

        waveManager = WaveManager(scene: self, level: selectedLevel)
        economyManager = EconomyManager()
        towerPlacement = TowerPlacementManager(scene: self)

        showMainMenu()
    }

    // MARK: - Grid Setup

    private func setupGrid() {
        let cols = Constants.TowerDefense.gridCols
        let rows = Constants.TowerDefense.gridRows
        let paletteHeight: CGFloat = 70 + safeBottom   // Tower palette above home indicator
        let hudHeight: CGFloat = 74 + safeTop          // Top HUD below notch / Dynamic Island with clean bottom margin
        let cellWidth = frame.width / CGFloat(cols)
        let cellHeight = (frame.height - paletteHeight - hudHeight) / CGFloat(rows)
        let cellSize = min(cellWidth, cellHeight)
        let totalWidth = cellSize * CGFloat(cols)
        let originX = (frame.width - totalWidth) / 2
        let originY = paletteHeight  // Grid starts above palette

        gridMap = GridMap(
            rows: rows,
            cols: cols,
            cellSize: CGSize(width: cellSize, height: cellSize),
            origin: CGPoint(x: originX, y: originY)
        )
        gridMap.loadLevel(selectedLevel)
    }

    func setupGridVisuals() {
        gridLayer?.removeFromParent()
        concealedLayer?.removeFromParent()

        let layer = SKNode()
        layer.zPosition = 1
        addChild(layer)
        gridLayer = layer

        let concealed = SKNode()
        concealed.zPosition = 40
        addChild(concealed)
        concealedLayer = concealed

        let cellSize = gridMap.cellSize
        let tileSize = cellSize
        let totalWidth = cellSize.width * CGFloat(gridMap.cols)
        let totalHeight = cellSize.height * CGFloat(gridMap.rows)

        let useIntegratedMap: Bool
        if let mapName = selectedLevel.backgroundImageName, UIImage(named: mapName) != nil {
            let mapTex = SKTexture(imageNamed: mapName)
            let mapWidth = max(totalWidth, frame.width)
            let mapNode = SKSpriteNode(
                texture: mapTex,
                size: CGSize(width: mapWidth, height: totalHeight)
            )
            let mapBottomY = gridMap.origin.y
            let mapTopY = gridMap.origin.y + totalHeight
            mapNode.position = CGPoint(
                x: frame.midX,
                y: mapBottomY + totalHeight / 2
            )
            mapNode.zPosition = 0
            layer.addChild(mapNode)

            // Dedicated unstretched dense 90-deg forest canopy above playable area (under HUD)
            let topGap = max(0, frame.height - mapTopY)
            if topGap > 0 {
                if UIImage(named: "level1_top_forest") != nil {
                    let topTex = SKTexture(imageNamed: "level1_top_forest")
                    let aspect = topTex.size().height / max(topTex.size().width, 1)
                    let naturalHeight = max(topGap + 8, frame.width * aspect)
                    let topForest = SKSpriteNode(texture: topTex, size: CGSize(width: frame.width, height: naturalHeight))
                    topForest.anchorPoint = CGPoint(x: 0.5, y: 0.0)
                    topForest.position = CGPoint(x: frame.midX, y: mapTopY - 4)
                    topForest.zPosition = 0.2
                    layer.addChild(topForest)
                }
            }

            // Dedicated unstretched uniform steel HQ hangar roofs below playable area (under tower dock)
            let bottomGap = max(0, mapBottomY)
            if bottomGap > 0 {
                if UIImage(named: "level1_bottom_hq") != nil {
                    let botTex = SKTexture(imageNamed: "level1_bottom_hq")
                    let aspect = botTex.size().height / max(botTex.size().width, 1)
                    let naturalHeight = max(bottomGap + 8, frame.width * aspect)
                    let bottomHQ = SKSpriteNode(texture: botTex, size: CGSize(width: frame.width, height: naturalHeight))
                    bottomHQ.anchorPoint = CGPoint(x: 0.5, y: 1.0)
                    bottomHQ.position = CGPoint(x: frame.midX, y: mapBottomY + 2)
                    bottomHQ.zPosition = 0.2
                    layer.addChild(bottomHQ)
                }
            }
            useIntegratedMap = true
        } else {
            useIntegratedMap = false
        }

        for row in 0..<gridMap.rows {
            for col in 0..<gridMap.cols {
                guard let cell = gridMap.cell(atRow: row, col: col) else { continue }
                let pos = gridMap.worldPosition(forRow: row, col: col)

                if !useIntegratedMap {
                    // Base tile. Concealed cells use tile_settlement as base; tile_concealed is
                    // a transparent foliage overlay drawn above any tower placed here.
                    let baseTerrain: CellTerrain = (cell.terrain == .concealed) ? .settlement : cell.terrain
                    let tile: SKSpriteNode
                    if let texture = Self.textureForTerrain(baseTerrain) {
                        tile = SKSpriteNode(texture: texture, size: tileSize)
                    } else {
                        tile = SKSpriteNode(
                            color: colorForTerrain(cell.terrain, row: row, col: col),
                            size: tileSize
                        )
                    }
                    tile.position = pos
                    tile.zPosition = 1
                    layer.addChild(tile)
                }

                // Foliage overlay for concealed tiles — sits above towers (z=25), below
                // projectiles (z=41+) so tree crowns visually cover tower edges while the
                // tower body remains readable through the gap in the middle.
                if cell.terrain == .concealed,
                   let overlayTex = Self.textureForTerrain(.concealed) {
                    let overlay = SKSpriteNode(texture: overlayTex, size: tileSize)
                    overlay.position = pos
                    concealed.addChild(overlay)
                }

                // For levels without an integrated illustrated map, render diegetic pad sprites
                // (integrated maps like level1_map.png already bake hills & earth pads seamlessly).
                let coord = GridCoord(row: row, col: col)
                if !useIntegratedMap && gridMap.fixedPads.contains(coord) {
                    if cell.terrain == .highGround,
                       let rockTex = Self.textureForTerrain(.highGround) {
                        let rockSprite = SKSpriteNode(texture: rockTex, size: CGSize(width: 70, height: 70))
                        rockSprite.position = pos
                        rockSprite.zPosition = 2.5
                        layer.addChild(rockSprite)
                    } else if UIImage(named: "pad_ground") != nil {
                        let padSprite = SKSpriteNode(
                            texture: SKTexture(imageNamed: "pad_ground"),
                            size: CGSize(width: 60, height: 60)
                        )
                        padSprite.position = pos
                        padSprite.zPosition = 2.5
                        layer.addChild(padSprite)
                    } else {
                        let padMarker = makeFixedPadMarker(for: coord, terrain: cell.terrain, cellSize: cellSize)
                        padMarker.position = pos
                        padMarker.zPosition = 4
                        layer.addChild(padMarker)
                    }
                }
            }
        }

        if shadowLayer == nil {
            let shadows = SKNode()
            shadows.zPosition = 5
            addChild(shadows)
            shadowLayer = shadows
        }

        if droneLayer == nil {
            let drones = SKNode()
            drones.zPosition = 61
            addChild(drones)
            droneLayer = drones
        }
    }

    private func makeFixedPadMarker(for coord: GridCoord, terrain: CellTerrain, cellSize: CGSize) -> SKNode {
        let container = SKNode()
        container.name = "fixedPad_\(coord.row)_\(coord.col)"

        let padW = max(50, cellSize.width + 10)
        let padH = max(50, cellSize.height + 10)
        let padRect = CGRect(x: -padW / 2, y: -padH / 2, width: padW, height: padH)
        let isHighGround = (terrain == .highGround)

        let base = SKShapeNode(rect: padRect, cornerRadius: 6)
        base.fillColor = isHighGround
            ? UIColor(red: 0.96, green: 0.78, blue: 0.24, alpha: 0.12)
            : UIColor(red: 0.16, green: 0.18, blue: 0.17, alpha: 0.42)
        base.strokeColor = isHighGround
            ? UIColor(red: 0.96, green: 0.78, blue: 0.24, alpha: 0.9)
            : UIColor(white: 0.85, alpha: 0.55)
        base.lineWidth = isHighGround ? 1.8 : 1.2
        container.addChild(base)

        // Corner tactical brackets
        let inset: CGFloat = 2.5
        let arm = min(padW, padH) * 0.22
        let hw = padW / 2 - inset
        let hh = padH / 2 - inset
        let bracketPath = CGMutablePath()
        // Top-left
        bracketPath.move(to: CGPoint(x: -hw, y: hh - arm))
        bracketPath.addLine(to: CGPoint(x: -hw, y: hh))
        bracketPath.addLine(to: CGPoint(x: -hw + arm, y: hh))
        // Top-right
        bracketPath.move(to: CGPoint(x: hw - arm, y: hh))
        bracketPath.addLine(to: CGPoint(x: hw, y: hh))
        bracketPath.addLine(to: CGPoint(x: hw, y: hh - arm))
        // Bottom-left
        bracketPath.move(to: CGPoint(x: -hw, y: -hh + arm))
        bracketPath.addLine(to: CGPoint(x: -hw, y: -hh))
        bracketPath.addLine(to: CGPoint(x: -hw + arm, y: -hh))
        // Bottom-right
        bracketPath.move(to: CGPoint(x: hw - arm, y: -hh))
        bracketPath.addLine(to: CGPoint(x: hw, y: -hh))
        bracketPath.addLine(to: CGPoint(x: hw, y: -hh + arm))

        let brackets = SKShapeNode(path: bracketPath)
        brackets.strokeColor = isHighGround
            ? UIColor(red: 1.0, green: 0.86, blue: 0.35, alpha: 0.95)
            : UIColor(white: 0.88, alpha: 0.75)
        brackets.fillColor = .clear
        brackets.lineWidth = 1.5
        brackets.zPosition = 1
        container.addChild(brackets)

        if isHighGround {
            let bonusLabel = SKLabelNode(fontNamed: Constants.GameBalance.hudFontName)
            bonusLabel.text = "+20%"
            bonusLabel.fontSize = 7
            bonusLabel.fontColor = UIColor(red: 1.0, green: 0.86, blue: 0.35, alpha: 0.85)
            bonusLabel.verticalAlignmentMode = .center
            bonusLabel.horizontalAlignmentMode = .center
            bonusLabel.position = CGPoint(x: 0, y: -padH / 2 + 6)
            bonusLabel.zPosition = 2
            container.addChild(bonusLabel)
        }

        return container
    }

    private static var terrainTextureCache: [CellTerrain: SKTexture?] = [:]

    private static func textureForTerrain(_ terrain: CellTerrain) -> SKTexture? {
        if let cached = terrainTextureCache[terrain] { return cached }
        let name: String
        switch terrain {
        case .ground:       name = "tile_ground"
        case .highGround:   name = "tile_highGround"
        case .blocked:      name = "tile_blocked"
        case .headquarters: name = "tile_headquarters"
        case .settlement:   name = "tile_settlement"
        case .concealed:    name = "tile_concealed"
        case .valley:       name = "tile_valley"
        }
        let texture: SKTexture? = UIImage(named: name) != nil ? SKTexture(imageNamed: name) : nil
        terrainTextureCache[terrain] = texture
        return texture
    }

    private func colorForTerrain(_ terrain: CellTerrain, row: Int = 0, col: Int = 0) -> UIColor {
        switch terrain {
        case .ground:
            // Subtle checkerboard variation
            let base: CGFloat = (row + col) % 2 == 0 ? 0.18 : 0.19
            return UIColor(red: base, green: base + 0.04, blue: base, alpha: 1)
        case .highGround:
            return UIColor(red: 0.28, green: 0.24, blue: 0.16, alpha: 1)
        case .blocked:
            return UIColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1)
        case .headquarters:
            return UIColor(red: 0.7, green: 0.2, blue: 0.15, alpha: 1)
        case .settlement:
            return UIColor(red: 0.25, green: 0.35, blue: 0.25, alpha: 1)
        case .concealed:
            return UIColor(red: 0.12, green: 0.20, blue: 0.12, alpha: 1)
        case .valley:
            return UIColor(red: 0.22, green: 0.26, blue: 0.20, alpha: 1)
        }
    }


    // MARK: - Entity Management

    public func addEntity(_ entity: GKEntity) {
        let id = ObjectIdentifier(entity)
        guard !entityIdentifiers.contains(id) else { return }
        entities.append(entity)
        entityIdentifiers.insert(id)
        if let rocket = entity as? RocketEntity {
            activeRockets.append(rocket)
        }
        if let node = entity.component(ofType: SpriteComponent.self)?.spriteNode, node.parent == nil {
            addChild(node)
        }
    }

    public func removeEntity(_ entity: GKEntity) {
        entityIdentifiers.remove(ObjectIdentifier(entity))
        if let rocket = entity as? RocketEntity {
            fireControl.handleRocketRemoved(ObjectIdentifier(rocket))
            if let idx = activeRockets.firstIndex(where: { $0 === rocket }) {
                activeRockets.remove(at: idx)
            }
        }
        if let node = entity.component(ofType: SpriteComponent.self)?.spriteNode {
            node.removeFromParent()
        }
        // Remove shadow
        if let shadow = entity.component(ofType: ShadowComponent.self) {
            shadow.shadowNode.removeFromParent()
        }
        if let index = entities.firstIndex(of: entity) {
            entities.remove(at: index)
        }
        if let drone = entity as? AttackDroneEntity,
           let activeIndex = activeDrones.firstIndex(of: drone) {
            activeDrones.remove(at: activeIndex)
        }
    }


    // MARK: - Touch Handling State (methods in InPlaySKScene+TouchHandling.swift)

    var dragState: DragState?
    let dragThreshold: CGFloat = 10
    let cellSnapDuration: TimeInterval = 0.08
    var selectedTower: TowerEntity?
    var selectedSettlement: SettlementEntity?
    var levelSelectContentNode: SKNode?
    var levelSelectScrollThumb: SKSpriteNode?
    var levelSelectScrollOffset: CGFloat = 0
    var levelSelectMaxScrollOffset: CGFloat = 0
    var levelSelectViewportTop: CGFloat = 0
    var levelSelectViewportBottom: CGFloat = 0
    var levelSelectTouchStart: CGPoint?
    var levelSelectLastTouchY: CGFloat = 0
    var levelSelectDidScroll = false

    // MARK: - Update Loop

    override func update(_ currentTime: TimeInterval) {
        super.update(currentTime)
        if lastUpdateTime == 0 {
            lastUpdateTime = currentTime
            return
        }
        let dt = currentTime - lastUpdateTime
        lastUpdateTime = currentTime

        guard currentPhase == .combat || currentPhase == .build else { return }

        let scaledDt = dt * Double(gameSpeed)

        // Update tower palette cooldowns
        towerPalette.update(deltaTime: scaledDt)

        // Keep night overlay shader uniforms in sync with active explosion holes
        updateNightHoles(currentTime: currentTime)

        // Inter-wave countdown (always real-time, not affected by speed)
        if currentPhase == .build && interWaveCountdown > 0 {
            interWaveCountdown -= dt
            if interWaveCountdown <= 0 {
                interWaveCountdown = 0
                startCombatPhase()
            } else {
                updateStartWaveButton()
            }
        }

        if currentPhase == .combat {
            elapsedGameplayTime += scaledDt
            // Rebuild per-frame caches (alive drones, radar coverage, missile alert)
            rebuildFrameCaches()
            // Sync fire control ONCE before entity updates so towers/rockets see fresh data
            fireControlSyncedThisFrame = false
            rocketRetargetBudget = 0
            syncFireControlState()
        }

        // Update all entities
        for entity in entities {
            entity.update(deltaTime: scaledDt)
        }

        if currentPhase == .combat {
            waveManager.update(deltaTime: scaledDt)
            applyValleySpeedBoost(deltaTime: scaledDt)
            cleanupDrones()
            updateMineLayerOffscreenIndicator()

            // Update swarm clouds
            for swarm in activeSwarmClouds {
                swarm.update(deltaTime: scaledDt)
            }



            // Check wave completion
            if let waveManager, !waveManager.isWaveInProgress && activeDrones.isEmpty {
                onWaveComplete()
            }
        }

        // Update ability cooldowns (always, even in build phase)
        abilityManager.update(deltaTime: scaledDt)

        updateHUD()
    }
}

// MARK: - MineLayerDroneDelegate

extension InPlaySKScene: MineLayerDroneDelegate {
    func mineLayer(
        _ mineLayer: MineLayerDroneEntity,
        spawnBombAt position: CGPoint,
        isFromCrashedDrone: Bool
    ) {
        let bomb = MineBombEntity()
        bomb.place(at: position)
        bomb.configureForTDBombing(target: mineLayer.targetTower)
        bomb.configureOrigin(isFromCrashedDrone: isFromCrashedDrone, sourceDrone: mineLayer)
        addEntity(bomb)
    }

    func mineLayerDidExitForRearm(_ mineLayer: MineLayerDroneEntity) {
        removeEntity(mineLayer)
    }
}
