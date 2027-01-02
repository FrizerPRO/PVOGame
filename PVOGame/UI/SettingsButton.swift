//
//  SettingsButton.swift
//  PVOGame
//
//  Created by Frizer on 09.01.2023.
//

import UIKit

class SettingsButton: UIButton {
    let callInGameSettingsMenu: () -> Void

    init(frame: CGRect, callSettingsMenu: @escaping () -> Void) {
        self.callInGameSettingsMenu = callSettingsMenu
        super.init(frame: frame)
        setupUI()
    }

    private func setupUI() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        let colors = InPlaySKScene.tacticalButtonColors(for: .hudNeutral)
        let plate = InPlaySKScene.renderBeveledPlate(
            size: Constants.GameBalance.settingsButtonSize,
            topColor: colors.top,
            bottomColor: colors.bottom,
            borderColor: Constants.UIPalette.borderInk,
            lipColor: colors.lip,
            cornerRadius: 9,
            lipHeight: 3.2,
            withRivets: false
        )
        setBackgroundImage(plate, for: .normal)
        imageEdgeInsets = UIEdgeInsets(top: 0, left: 0, bottom: 2, right: 0)

        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .bold)
        let image = UIImage(systemName: "pause.fill", withConfiguration: config)
        setImage(image, for: .normal)
        tintColor = colors.text
        accessibilityLabel = "Pause"
        addTarget(self, action: #selector(didTouchButton), for: .touchUpInside)
    }

    @objc
    private func didTouchButton() {
        callInGameSettingsMenu()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
