//
//  SettingsButton.swift
//  PVOGame
//
//  Created by Frizer on 09.01.2023.
//

import UIKit

/// UIButton with physical push-down / spring-up press feedback matching SpriteKit tactical buttons.
/// Keeps the button's own frame/hit-target stationary, expands hit area to at least 44x44 pt,
/// and moves plate + title/icon together inside a single visualContainerView so UIButton never
/// resets label/icon transforms during layoutSubviews().
class TacticalPressButton: UIButton {
    static let pressTravelY: CGFloat = 3.0
    static let plateShadowPad: CGFloat = 4.0

    let visualContainerView = UIView()
    private let plateImageView = UIImageView()
    private let customTitleLabel = UILabel()
    private let customIconView = UIImageView()
    private var normalPlateImage: UIImage?
    private var pressedPlateImage: UIImage?
    private let impactGenerator = UIImpactFeedbackGenerator(style: .light)
    private var wasHighlighted = false

    private(set) var currentPressOffsetY: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureVisualHierarchy()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureVisualHierarchy()
    }

    private func configureVisualHierarchy() {
        clipsToBounds = false

        visualContainerView.translatesAutoresizingMaskIntoConstraints = false
        visualContainerView.isUserInteractionEnabled = false
        visualContainerView.clipsToBounds = false
        addSubview(visualContainerView)

        plateImageView.translatesAutoresizingMaskIntoConstraints = false
        plateImageView.contentMode = .scaleToFill
        plateImageView.isUserInteractionEnabled = false
        visualContainerView.addSubview(plateImageView)

        customTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        customTitleLabel.textAlignment = .center
        customTitleLabel.isUserInteractionEnabled = false
        customTitleLabel.isHidden = true
        visualContainerView.addSubview(customTitleLabel)

        customIconView.translatesAutoresizingMaskIntoConstraints = false
        customIconView.contentMode = .center
        customIconView.isUserInteractionEnabled = false
        customIconView.isHidden = true
        visualContainerView.addSubview(customIconView)

        NSLayoutConstraint.activate([
            visualContainerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            visualContainerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            visualContainerView.topAnchor.constraint(equalTo: topAnchor),
            visualContainerView.bottomAnchor.constraint(equalTo: bottomAnchor),

            plateImageView.leadingAnchor.constraint(equalTo: visualContainerView.leadingAnchor, constant: -Self.plateShadowPad),
            plateImageView.trailingAnchor.constraint(equalTo: visualContainerView.trailingAnchor, constant: Self.plateShadowPad),
            plateImageView.topAnchor.constraint(equalTo: visualContainerView.topAnchor, constant: -Self.plateShadowPad),
            plateImageView.bottomAnchor.constraint(equalTo: visualContainerView.bottomAnchor, constant: Self.plateShadowPad),

            customTitleLabel.centerXAnchor.constraint(equalTo: visualContainerView.centerXAnchor),
            customTitleLabel.centerYAnchor.constraint(equalTo: visualContainerView.centerYAnchor, constant: -1),
            customTitleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: visualContainerView.leadingAnchor, constant: 10),
            customTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: visualContainerView.trailingAnchor, constant: -10),

            customIconView.centerXAnchor.constraint(equalTo: visualContainerView.centerXAnchor),
            customIconView.centerYAnchor.constraint(equalTo: visualContainerView.centerYAnchor, constant: -1),
        ])
    }

    func setPlates(normal: UIImage, pressed: UIImage) {
        normalPlateImage = normal
        pressedPlateImage = pressed
        plateImageView.image = isHighlighted ? pressed : normal
    }

    func setTacticalAttributedTitle(_ title: NSAttributedString) {
        customTitleLabel.attributedText = title
        customTitleLabel.isHidden = false
        customIconView.isHidden = true
        accessibilityLabel = title.string
    }

    func setTacticalIcon(_ image: UIImage?, tint: UIColor) {
        customIconView.image = image?.withRenderingMode(.alwaysTemplate)
        customIconView.tintColor = tint
        customIconView.isHidden = (image == nil)
        customTitleLabel.isHidden = true
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let minDim: CGFloat = 44.0
        let dx = max(0, (minDim - bounds.width) / 2)
        let dy = max(0, (minDim - bounds.height) / 2)
        return bounds.insetBy(dx: -dx, dy: -dy).contains(point)
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != wasHighlighted else { return }
            wasHighlighted = isHighlighted
            plateImageView.image = isHighlighted ? (pressedPlateImage ?? normalPlateImage) : normalPlateImage
            if isHighlighted {
                impactGenerator.prepare()
                impactGenerator.impactOccurred()
            }
            let offsetY: CGFloat = (isHighlighted && !UIAccessibility.isReduceMotionEnabled)
                ? Self.pressTravelY
                : 0
            currentPressOffsetY = offsetY
            let targetTransform = offsetY == 0 ? CGAffineTransform.identity : CGAffineTransform(translationX: 0, y: offsetY)
            if isHighlighted {
                UIView.animate(
                    withDuration: 0.055,
                    delay: 0,
                    options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]
                ) {
                    self.visualContainerView.transform = targetTransform
                }
            } else {
                UIView.animate(
                    withDuration: 0.14,
                    delay: 0,
                    usingSpringWithDamping: 0.72,
                    initialSpringVelocity: 0.4,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    self.visualContainerView.transform = targetTransform
                }
            }
        }
    }
}

class SettingsButton: TacticalPressButton {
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
        let plate = InPlaySKScene.renderPaintedButtonPlate(
            role: .hudNeutral,
            size: Constants.GameBalance.settingsButtonSize,
            pressed: false
        )
        let pressedPlate = InPlaySKScene.renderPaintedButtonPlate(
            role: .hudNeutral,
            size: Constants.GameBalance.settingsButtonSize,
            pressed: true
        )
        setPlates(normal: plate, pressed: pressedPlate)

        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .bold)
        let image = UIImage(systemName: "pause.fill", withConfiguration: config)
        setTacticalIcon(image, tint: colors.text)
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
