# PVOGame UI Design Contract

## Identity

* Use English for every visible title, label, button, tooltip, and overlay.
* Match all interface panels and buttons to the cel-shaded map and steel-roof art style.
* Keep debug counters and logs disabled by default.

## Colors

```yaml
colors:
  surface:
    primary: "#161B17"
    elevated: "#222A23"
    panel: "#364738"
    control: "#485A4A"
    disabled: "#1C201D"
    backdrop: "#0E120F"
  border:
    subtle: "#3E4D40"
    active: "#66C46D"
    ink: "#1A1F19"
  action:
    primary: "#469E4E"
    primary_bright: "#74D67B"
    amber: "#EDB038"
    amber_text: "#211A0D"
    neutral: "#CDD4C8"
    danger: "#C94646"
    danger_bright: "#F06565"
    danger_surface: "#3A1F1F"
  accent:
    gold: "#E6BE4A"
  text:
    primary: "#F2F4EE"
    secondary: "#9AA89B"
```

* Use only the colors from the palette above; derive highlight and shadow shades from them.

## Typography

```yaml
typography:
  fonts:
    display: "AvenirNext-Bold"      # titles, buttons, and HUD counters
    body: "AvenirNext-DemiBold"     # subtitles, tips, and secondary labels
  scale:
    display: "22-34 pt"             # screen, modal, and banner titles
    control: "14-16 pt"             # buttons and HUD counters
    caption: "9-13 pt"              # card labels, tips, and lists
    micro: "7-8 pt"                 # compact map badges and dock labels
```

## HUD

* Keep the resource counter, wave progress, headquarters health, pause button, and speed button visible during gameplay.
* Show the early-wave start button only during the build phase, with an explicit action label and the currency bonus it awards.
* Place floating status indicators over the top dense forest zone and the tower dock over the bottom uniform hangar roofs without solid black letterbox bars.

## Tower Cards

* Display each tower using its actual base and turret sprite inside a rounded elevated card.
* Place the tower name above the sprite and the currency cost below the sprite with visible clearance between text and sprite edges.
* Dim unavailable or unaffordable cards and highlight the selected card with the active border and a slight upward lift.

## Layout

* Keep all interactive controls inside the top and bottom device safe areas.

## Verification

* Inspect all seven screens on the portrait simulator: Main Menu, Campaign Select, Gameplay Build, Gameplay Combat, Pause Menu, Victory, and Defeat.
* Treat verification as passed only when zero critical defects remain across all seven screens.
