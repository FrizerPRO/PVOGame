//
//  MilitaryAidManager.swift
//  PVOGame
//
//  Roguelike upgrade picker — "Military Aid" between waves.
//  Every N waves the player picks 1 of 3 random upgrades.
//  ALL upgrades produce visible on-screen effects.
//

import SpriteKit

// MARK: - Upgrade Definition

enum MilitaryAidType: String, CaseIterable {
    case funding            // +200 DP (visible: HUD number jumps)
    case fortification      // HQ: +5 HP (visible: HUD number jumps)
    case airstrike          // Destroy 8 random drones on screen (visible: explosions)
    case repairAll          // Repair all disabled towers (visible: towers flash white)
    case shieldHQ           // HQ immune for 1 wave (visible: blue shield bubble)
    case reloadAll          // Instantly reload all magazines (visible: ammo dots refill)
    case slowField          // Slow all current enemies 60% for 10s (visible: enemies crawl)
    case bonusWave          // Spawn 5 bonus reward drones — easy kills worth 50 DP each

    var title: String {
        switch self {
        case .funding:          return "FUNDING"
        case .fortification:    return "FORTIFICATION"
        case .airstrike:        return "AIRSTRIKE"
        case .repairAll:        return "REPAIR ALL"
        case .shieldHQ:         return "HQ SHIELD"
        case .reloadAll:        return "RELOAD ALL"
        case .slowField:        return "EW JAMMING"
        case .bonusWave:        return "BONUS TARGETS"
        }
    }

    var description: String {
        switch self {
        case .funding:          return "Instant +200 DP"
        case .fortification:    return "HQ gains +5 HP"
        case .airstrike:        return "Destroy 8 enemies on screen"
        case .repairAll:        return "Repair all damaged towers"
        case .shieldHQ:         return "HQ immune for 1 wave"
        case .reloadAll:        return "Reload all SAM magazines"
        case .slowField:        return "Slow all enemies for 10s"
        case .bonusWave:        return "5 bonus drones (+50 DP each)"
        }
    }

    var color: UIColor {
        switch self {
        case .funding:          return .systemYellow
        case .fortification:    return .systemBlue
        case .airstrike:        return .systemRed
        case .repairAll:        return .systemGreen
        case .shieldHQ:         return .systemCyan
        case .reloadAll:        return .systemOrange
        case .slowField:        return .systemPurple
        case .bonusWave:        return .systemYellow
        }
    }
}

// MARK: - Manager

class MilitaryAidManager {

    static let aidInterval = 3  // offer aid every N waves

    /// Currently offered options (shown in UI)
    var currentOptions: [MilitaryAidType] = []

    /// Shield state (tracked by scene)
    private(set) var isShieldActive = false

    func shouldOfferAid(afterWave wave: Int) -> Bool {
        wave > 0 && wave % MilitaryAidManager.aidInterval == 0
    }

    func generateOptions() -> [MilitaryAidType] {
        let shuffled = MilitaryAidType.allCases.shuffled()
        currentOptions = Array(shuffled.prefix(3))
        return currentOptions
    }

    func activateShield() { isShieldActive = true }
    func deactivateShield() { isShieldActive = false }

    func reset() {
        currentOptions = []
        isShieldActive = false
    }

    /// No cumulative buffs — all effects are immediate/visual
    func applyBuffsToNewTower(_ stats: TowerStatsComponent) {
        // No persistent stat buffs in the new system
    }
}
