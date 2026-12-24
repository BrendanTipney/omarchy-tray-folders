import QtQuick
import QtQuick.Effects

// A tray icon. Symbolic icons ship a fixed fill the host is meant to recolor,
// known by the freedesktop "-symbolic" name suffix, so they are painted in
// `color`; `tinted` does the same for any picture.
Item {
  id: root

  // Quickshell resolves tray icons into ready-to-use image:// URLs.
  required property var icon
  property color color: "white"
  property bool tinted: String(icon || "").split("?")[0].slice(-9) === "-symbolic"

  Image {
    id: image
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    // Decoded at physical pixels, so PNG icons stay sharp on HiDPI displays.
    sourceSize.width: Math.round(Math.min(width, height) * Screen.devicePixelRatio)
    sourceSize.height: Math.round(Math.min(width, height) * Screen.devicePixelRatio)
    source: String(root.icon || "")
    // Kept as a hidden layer so the effect can sample it as a texture.
    visible: !root.tinted
    layer.enabled: root.tinted
  }

  // The color painted through the icon's alpha. MultiEffect's colorization
  // keeps the source's lightness, so a dark fill would stay dark.
  Rectangle {
    anchors.fill: image
    color: root.color
    visible: root.tinted
    layer.enabled: root.tinted
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: image
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }
}
