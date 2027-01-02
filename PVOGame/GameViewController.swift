//
//  GameViewController.swift
//  PVOGame
//
//  Created by Frizer on 01.12.2022.
//

import UIKit
import SpriteKit
import GameplayKit

class GameViewController: UIViewController {
    private var hasPresentedScene = false

    override func loadView() {
        view = SKView()
    }

    fileprivate func setupView() {
        let scene = InPlaySKScene(size: view.bounds.size)
        scene.scaleMode = .aspectFill
        if let skView = view as? SKView {
            skView.presentScene(scene)
            skView.ignoresSiblingOrder = true
            skView.showsFPS = false
            skView.showsNodeCount = false
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        AnimationTextureCache.shared.preload()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Wait for layout so view.bounds and safeAreaInsets are populated before building HUD/grid.
        guard !hasPresentedScene, view.bounds.size != .zero else { return }
        hasPresentedScene = true
        setupView()
    }
    
    override var shouldAutorotate: Bool {
        return false
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }
    
    override var prefersStatusBarHidden: Bool {
        return true
    }
}
