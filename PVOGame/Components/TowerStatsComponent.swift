//
//  TowerStatsComponent.swift
//  PVOGame
//

import UIKit
import GameplayKit
import CoreGraphics

class TowerStatsComponent: GKComponent {
    enum MagazineSlotState {
        case loaded
        case empty
        case reloading
    }

    let towerType: TowerType
    var level: Int = 1
    var range: CGFloat
    var fireRate: CGFloat
    var damage: Int
    var reachableAltitudes: Set<DroneAltitude>
    var cost: Int
    var sellValue: Int { Int(CGFloat(cost) * Constants.TowerDefense.sellRefundPercent) }

    // Durability system
    private(set) var maxDurability: Int
    var repairTime: TimeInterval
    private(set) var durability: Int
    private var repairTimer: TimeInterval = 0
    var isDisabled: Bool { durability <= 0 }

    // Magazine system (S-300 / Interceptor)
    private(set) var magazineCapacity: Int?
    private(set) var magazineReloadTime: TimeInterval?
    private(set) var magazineSlotStates: [MagazineSlotState]?
    var magazineAmmo: Int? {
        magazineSlotStates?.filter { $0 == .loaded }.count
    }
    private var magazineReloadTimer: TimeInterval = 0
    private var magazineReloadSlotIndex: Int?
    var isReloading: Bool { magazineReloadSlotIndex != nil }
    var hasLoadedMagazineRound: Bool {
        guard let magazineAmmo else { return true }
        return magazineAmmo > 0
    }
    var reloadProgress: CGFloat {
        guard let reloadTime = magazineReloadTime, reloadTime > 0, isReloading else { return 0 }
        return CGFloat(min(magazineReloadTimer / reloadTime, 1.0))
    }

    init(
        towerType: TowerType,
        range: CGFloat,
        fireRate: CGFloat,
        damage: Int,
        reachableAltitudes: Set<DroneAltitude>,
        cost: Int
    ) {
        self.towerType = towerType
        self.range = range
        self.fireRate = fireRate
        self.damage = damage
        self.reachableAltitudes = reachableAltitudes
        self.cost = cost
        self.maxDurability = towerType.baseDurability
        self.repairTime = towerType.baseRepairTime
        self.durability = towerType.baseDurability
        self.magazineCapacity = towerType.magazineCapacity
        self.magazineReloadTime = towerType.magazineReloadTime
        if let magazineCapacity = towerType.magazineCapacity {
            self.magazineSlotStates = Array(repeating: .loaded, count: magazineCapacity)
        }
        super.init()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func takeBombDamage(_ amount: Int) {
        durability = max(0, durability - amount)
        repairTimer = 0
    }

    func fullRepair() {
        durability = maxDurability
        repairTimer = 0
    }

    func updateRepair(deltaTime: TimeInterval) {
        guard isDisabled else { return }
        repairTimer += deltaTime
        if repairTimer >= repairTime {
            durability = maxDurability
            repairTimer = 0
        }
    }

    // MARK: - Magazine

    @discardableResult
    func consumeAmmo() -> Int? {
        guard let slotIndex = nextLoadedMagazineSlotIndex() else { return nil }
        return consumeAmmo(slotIndex: slotIndex) ? slotIndex : nil
    }

    func nextLoadedMagazineSlotIndex() -> Int? {
        guard let magazineSlotStates else { return nil }
        return magazineSlotStates.firstIndex(of: .loaded)
    }

    @discardableResult
    func consumeAmmo(slotIndex: Int) -> Bool {
        guard var slotStates = magazineSlotStates,
              slotStates.indices.contains(slotIndex),
              slotStates[slotIndex] == .loaded else { return false }
        slotStates[slotIndex] = .empty
        magazineSlotStates = slotStates
        startReloadIfNeeded()
        return true
    }

    func updateMagazineReload(deltaTime: TimeInterval) {
        startReloadIfNeeded()
        guard let reloadSlot = magazineReloadSlotIndex,
              var slotStates = magazineSlotStates,
              slotStates.indices.contains(reloadSlot),
              let reloadTime = magazineReloadTime else { return }
        magazineReloadTimer += deltaTime
        if magazineReloadTimer >= reloadTime {
            slotStates[reloadSlot] = .loaded
            magazineSlotStates = slotStates
            magazineReloadSlotIndex = nil
            magazineReloadTimer = 0
            startReloadIfNeeded()
        }
    }

    func replenishMagazine() {
        guard let magazineCapacity else { return }
        magazineSlotStates = Array(repeating: .loaded, count: magazineCapacity)
        magazineReloadSlotIndex = nil
        magazineReloadTimer = 0
    }

    func emptyMagazine() {
        guard let magazineCapacity else { return }
        magazineSlotStates = Array(repeating: .empty, count: magazineCapacity)
        magazineReloadSlotIndex = nil
        magazineReloadTimer = 0
        startReloadIfNeeded()
    }

    func loadedMagazineSlotIndices() -> [Int] {
        guard let magazineSlotStates else { return [] }
        return magazineSlotStates.indices.filter { magazineSlotStates[$0] == .loaded }
    }

    func isMagazineSlotLoaded(_ index: Int) -> Bool {
        guard let magazineSlotStates, magazineSlotStates.indices.contains(index) else { return false }
        return magazineSlotStates[index] == .loaded
    }

    // MARK: - Military Aid Buffs

    func addMagazineCapacity(_ bonus: Int) {
        guard !towerType.usesPhysicalRocketSilos,
              let cap = magazineCapacity,
              bonus > 0 else { return }
        let newCap = cap + bonus
        magazineCapacity = newCap
        guard var slotStates = magazineSlotStates else { return }
        let newSlots = Array(repeating: MagazineSlotState.loaded, count: bonus)
        slotStates.append(contentsOf: newSlots)
        magazineSlotStates = slotStates
    }

    func applyReloadMultiplier(_ multiplier: CGFloat) {
        guard let t = magazineReloadTime else { return }
        magazineReloadTime = t * TimeInterval(multiplier)
    }

    func addMaxDurability(_ bonus: Int) {
        maxDurability += bonus
        durability += bonus
    }

    private func startReloadIfNeeded() {
        guard magazineReloadSlotIndex == nil,
              var slotStates = magazineSlotStates,
              let emptyIndex = slotStates.firstIndex(of: .empty) else { return }
        slotStates[emptyIndex] = .reloading
        magazineSlotStates = slotStates
        magazineReloadSlotIndex = emptyIndex
        magazineReloadTimer = 0
    }
}
