//
//  InGameSettingsMenu.swift
//  PVOGame
//
//  Created by Frizer on 09.01.2023.
//

import UIKit

class InGameSettingsMenu: UIStackView {
    private let onResume: () -> Void
    private let onExit: () -> Void
    private let onRestart: () -> Void
    private let titleLabel = UILabel()
    private let resumeButton = UIButton(type: .system)
    private let restartButton = UIButton(type: .system)
    private let exitButton = UIButton(type: .system)

    init(frame: CGRect, onResume: @escaping () -> Void, onRestart: @escaping () -> Void, onExit: @escaping () -> Void) {
        self.onResume = onResume
        self.onRestart = onRestart
        self.onExit = onExit
        super.init(frame: frame)
        setupUI()
    }

    private let panelBackgroundView = UIImageView()

    private func setupUI() {
        translatesAutoresizingMaskIntoConstraints = false
        axis = .vertical
        spacing = 12
        alignment = .fill
        distribution = .fillEqually
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 22, leading: 22, bottom: 22, trailing: 22)
        backgroundColor = .clear

        panelBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        panelBackgroundView.contentMode = .scaleToFill
        panelBackgroundView.isUserInteractionEnabled = false
        insertSubview(panelBackgroundView, at: 0)
        NSLayoutConstraint.activate([
            panelBackgroundView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -4),
            panelBackgroundView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: 4),
            panelBackgroundView.topAnchor.constraint(equalTo: topAnchor, constant: -4),
            panelBackgroundView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: 4),
        ])

        let boldFont = UIFont(name: Constants.UIPalette.fontBold, size: 24) ?? .boldSystemFont(ofSize: 24)
        let btnFont = UIFont(name: Constants.UIPalette.fontBold, size: 15) ?? .boldSystemFont(ofSize: 15)

        titleLabel.text = "PAUSED"
        titleLabel.textColor = Constants.UIPalette.textPrimary
        titleLabel.textAlignment = .center
        titleLabel.font = boldFont

        configureTacticalButton(resumeButton, title: "RESUME", font: btnFont, role: .primary)
        resumeButton.addTarget(self, action: #selector(resumeDidTap), for: .touchUpInside)

        configureTacticalButton(restartButton, title: "RESTART", font: btnFont, role: .secondary)
        restartButton.addTarget(self, action: #selector(restartDidTap), for: .touchUpInside)

        configureTacticalButton(exitButton, title: "EXIT TO MENU", font: btnFont, role: .destructive)
        exitButton.addTarget(self, action: #selector(exitDidTap), for: .touchUpInside)

        addArrangedSubview(titleLabel)
        addArrangedSubview(resumeButton)
        addArrangedSubview(restartButton)
        addArrangedSubview(exitButton)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        panelBackgroundView.image = InPlaySKScene.renderBeveledPlate(
            size: bounds.size,
            topColor: Constants.UIPalette.shaded(Constants.UIPalette.surfaceElevated, factor: 1.04, alpha: 0.97),
            bottomColor: Constants.UIPalette.shaded(Constants.UIPalette.surfacePrimary, factor: 0.96, alpha: 0.98),
            borderColor: Constants.UIPalette.borderSubtle,
            lipColor: Constants.UIPalette.shaded(Constants.UIPalette.backdrop, factor: 0.85, alpha: 1.0),
            cornerRadius: 16,
            lipHeight: 4.5,
            withRivets: true
        )
        let btnSize = resumeButton.bounds.size
        if btnSize.width > 0, btnSize.height > 0 {
            applyPlate(to: resumeButton, size: btnSize, role: .primary)
            applyPlate(to: restartButton, size: btnSize, role: .secondary)
            applyPlate(to: exitButton, size: btnSize, role: .destructive)
        }
    }

    private func configureTacticalButton(
        _ button: UIButton,
        title: String,
        font: UIFont,
        role: InPlaySKScene.TacticalButtonRole
    ) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = font
        button.backgroundColor = .clear
        button.setTitleColor(Constants.UIPalette.textPrimary, for: .normal)
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 0, bottom: 3, right: 0)
        applyPlate(to: button, size: CGSize(width: 240, height: 46), role: role)
    }

    private func applyPlate(to button: UIButton, size: CGSize, role: InPlaySKScene.TacticalButtonRole) {
        let colors = InPlaySKScene.tacticalButtonColors(for: role)
        let plate = InPlaySKScene.renderBeveledPlate(
            size: size,
            topColor: colors.top,
            bottomColor: colors.bottom,
            borderColor: Constants.UIPalette.borderInk,
            lipColor: colors.lip,
            cornerRadius: 10,
            lipHeight: 3.5,
            withRivets: false
        )
        button.setBackgroundImage(plate, for: .normal)
        button.setTitleColor(colors.text, for: .normal)
    }

    @objc
    private func resumeDidTap() {
        onResume()
    }

    @objc
    private func restartDidTap() {
        onRestart()
    }

    @objc
    private func exitDidTap() {
        onExit()
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
