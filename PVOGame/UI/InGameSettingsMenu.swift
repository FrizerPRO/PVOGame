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
    private let resumeButton = TacticalPressButton(type: .custom)
    private let restartButton = TacticalPressButton(type: .custom)
    private let exitButton = TacticalPressButton(type: .custom)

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
        distribution = .fill
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 26, bottom: 24, trailing: 26)
        backgroundColor = .clear

        panelBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        panelBackgroundView.contentMode = .scaleToFill
        panelBackgroundView.isUserInteractionEnabled = false
        insertSubview(panelBackgroundView, at: 0)
        NSLayoutConstraint.activate([
            panelBackgroundView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -5),
            panelBackgroundView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: 5),
            panelBackgroundView.topAnchor.constraint(equalTo: topAnchor, constant: -5),
            panelBackgroundView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: 5),
        ])

        titleLabel.attributedText = InPlaySKScene.makeCelShadedTitleAttributed(
            "PAUSED",
            fontName: Constants.UIPalette.fontBold,
            fontSize: 22,
            color: Constants.UIPalette.textPrimary,
            kern: 1.2,
            withInkStroke: false
        )
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = .header
        titleLabel.heightAnchor.constraint(equalToConstant: 44).isActive = true

        configureTacticalButton(resumeButton, title: "RESUME", role: .primary)
        resumeButton.addTarget(self, action: #selector(resumeDidTap), for: .touchUpInside)

        configureTacticalButton(restartButton, title: "RESTART", role: .secondary)
        restartButton.addTarget(self, action: #selector(restartDidTap), for: .touchUpInside)

        configureTacticalButton(exitButton, title: "EXIT TO MENU", role: .secondary)
        exitButton.addTarget(self, action: #selector(exitDidTap), for: .touchUpInside)

        addArrangedSubview(titleLabel)
        setCustomSpacing(20, after: titleLabel)
        addArrangedSubview(resumeButton)
        addArrangedSubview(restartButton)
        addArrangedSubview(exitButton)

        resumeButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        restartButton.heightAnchor.constraint(equalTo: resumeButton.heightAnchor).isActive = true
        exitButton.heightAnchor.constraint(equalTo: resumeButton.heightAnchor).isActive = true
        accessibilityViewIsModal = true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        panelBackgroundView.image = InPlaySKScene.renderPaintedModalPlate(size: bounds.size)
        let btnSize = resumeButton.bounds.size
        if btnSize.width > 0, btnSize.height > 0 {
            applyPlate(to: resumeButton, size: btnSize, role: .primary)
            applyPlate(to: restartButton, size: btnSize, role: .secondary)
            applyPlate(to: exitButton, size: btnSize, role: .secondary)
        }
    }

    private func configureTacticalButton(
        _ button: TacticalPressButton,
        title: String,
        role: InPlaySKScene.TacticalButtonRole,
        titleColorOverride: UIColor? = nil
    ) {
        let color = titleColorOverride ?? InPlaySKScene.tacticalButtonColors(for: role).text
        let attr = InPlaySKScene.makeCelShadedTitleAttributed(
            title,
            fontName: Constants.UIPalette.fontBold,
            fontSize: 15,
            color: color,
            kern: 0.6,
            withInkStroke: false
        )
        button.setTacticalAttributedTitle(attr)
        button.backgroundColor = .clear
        applyPlate(to: button, size: CGSize(width: 240, height: 46), role: role)
    }

    private func applyPlate(
        to button: TacticalPressButton,
        size: CGSize,
        role: InPlaySKScene.TacticalButtonRole
    ) {
        let normalPlate = InPlaySKScene.renderPaintedButtonPlate(role: role, size: size, pressed: false)
        let pressedPlate = InPlaySKScene.renderPaintedButtonPlate(role: role, size: size, pressed: true)
        button.setPlates(normal: normalPlate, pressed: pressedPlate)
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
