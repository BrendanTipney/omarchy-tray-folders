import QtQuick
import qs.Commons
import qs.Commons as Commons

// One thing in a folder's column: an app's icon, or a picture of a bar
// widget's, with its name unless the column is slim.
Rectangle {
  id: root

  required property var modelData
  required property Item folder
  readonly property Item tray: folder.tray
  property bool slim: false
  // On the bar's own background: drawn just as the bar draws its icons.
  property bool onBar: false
  property bool live: false
  readonly property color textColor: onBar ? tray.foreground : Commons.Color.popups.text

  readonly property bool pointed: rowMouse.containsMouse
  // What its icon says on the bar, or its name for one that says nothing.
  readonly property string tip: {
    if (modelData.app) return tray.trayTooltip(modelData.app) || modelData.label
    var button = modelData.slot ? tray.pressTarget(modelData.slot.activeItem) : null
    return String(button && button.tooltipText || "") || modelData.label
  }

  height: slim ? tray.trayItemExtent : Style.space(32)
  radius: Math.max(2, Style.cornerRadius)
  color: rowMouse.containsMouse && !onBar ? Style.hoverFillFor(textColor, textColor) : "transparent"

  Item {
    id: iconBox
    width: root.slim ? parent.width : Style.space(34)
    height: parent.height
    anchors.left: parent.left
    // Held down, the icon gives a little, as the bar's do.
    scale: rowMouse.pressed ? 0.9 : 1
    Behavior on scale {
      NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    TrayImage {
      visible: !!root.modelData.app
      x: Math.round((parent.width - width) / 2)
      y: Math.round((parent.height - height) / 2)
      width: Style.bar.iconSize
      height: Style.bar.iconSize
      icon: root.modelData.app ? root.modelData.app.icon : ""
      color: root.textColor
    }

    WidgetPicture {
      visible: !!root.modelData.slot
      anchors.centerIn: parent
      // An icon's slot has empty margins that may hang over a narrow strip;
      // a wider widget, with a count, is shrunk to fit.
      width: implicitWidth <= root.tray.trayItemExtent ? implicitWidth : Math.min(implicitWidth, parent.width)
      height: Math.min(implicitHeight, parent.height)
      widget: root.modelData.slot ? root.modelData.slot.activeItem : null
      live: root.live && !!root.modelData.slot
      tinted: !root.onBar
      color: root.textColor
    }
  }

  Text {
    visible: !root.slim
    anchors.left: iconBox.right
    anchors.leftMargin: Style.space(4)
    anchors.right: parent.right
    anchors.rightMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    text: root.modelData.label
    color: root.textColor
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideRight
  }

  MouseArea {
    id: rowMouse
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: function(mouse) { root.folder.pressRow(root.modelData, mouse.button) }
    onWheel: function(wheel) {
      if (root.modelData.app) root.modelData.app.scroll(wheel.angleDelta.y, false)
      else wheel.accepted = false
    }
  }
}
