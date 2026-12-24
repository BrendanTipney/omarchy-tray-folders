import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "FolderModel.js" as FolderModel

// A folder in the tray's drawer. Hovering it opens a column of what it holds.
Item {
  id: root

  required property var modelData
  required property Item tray
  readonly property string folderId: modelData.id
  readonly property bool open: tray.openFolderId === folderId
  readonly property var rows: tray.folderRows(modelData)
  // The minimal column: icons alone, in a strip as thick as the bar. An empty
  // folder still says so in words.
  readonly property bool minimal: !tray.folderLabels && rows.length > 0
  // On a bar along the top or bottom, that strip is the bar itself turning the
  // corner (TrayStrip). Beside an upright bar it stays a card.
  readonly property bool stripped: minimal && !tray.vertical
  readonly property bool pointed: buttonHover.hovered || flyout.containsMouse || strip.containsMouse

  // Its name, which the strip shows while the pointer is on the folder.
  readonly property string tip: tray.folderName(modelData)

  implicitWidth: tray.trayItemExtent
  implicitHeight: tray.trayItemExtent

  // The bar closes the open popout through its owner. Opening another folder
  // closes this one before `open` has caught up, so ask the tray itself.
  function close() {
    if (tray.openFolderId === folderId) tray.openFolderId = ""
  }

  // The bar gives a click to the last button registered at that point, and the
  // foldered widgets' own buttons are under this one.
  function claimClicks() {
    if (!tray.bar) return
    tray.bar.unregisterClickTarget(folderButton)
    tray.bar.registerClickTarget(folderButton)
  }
  onPointedChanged: {
    if (pointed) {
      closeTimer.stop()
      claimClicks()
    } else closeTimer.restart()
  }

  Component.onCompleted: tray.registerFolderButton(folderId, root)
  Component.onDestruction: {
    if (!tray) return
    close()
    if (tray.folderButtons[folderId] === root) tray.registerFolderButton(folderId, null)
  }

  function pressRow(entry, button) {
    close()
    var app = entry.app
    if (entry.slot) tray.pressWidget(entry.slot, root, button)
    else if (button === Qt.MiddleButton) app.secondaryActivate()
    else if (button === Qt.RightButton || app.onlyMenu) tray.openTrayMenu(app, root, { x: root.width / 2, y: 0 })
    else app.activate()
  }

  // Long enough to pass over a folder without opening it, and to cross the
  // gap from the bar to the column.
  Timer {
    id: openTimer
    interval: 70
    onTriggered: if (buttonHover.hovered && !root.tray.barDragging) root.tray.openFolderId = root.folderId
  }
  Timer {
    id: closeTimer
    interval: 260
    onTriggered: if (!root.pointed) root.close()
  }

  BarIconButton {
    id: folderButton
    anchors.centerIn: parent
    width: parent.width
    height: parent.height
    bar: root.tray.bar
    text: FolderModel.glyph(root.modelData.icon)
    onPressed: function(button) {
      if (button === Qt.RightButton) {
        root.close()
        root.tray.managePopupOpen = true
      } else {
        root.tray.openFolderId = root.folderId
        closeTimer.restart()
      }
    }
  }

  HoverHandler {
    id: buttonHover
    onHoveredChanged: {
      strip.point(root, hovered)
      if (hovered) openTimer.restart()
      else openTimer.stop()
    }
  }

  // A popup is placed once, as it opens; opened while the drawer is still
  // sliding out, it is placed again where the folder comes to rest.
  Connections {
    target: root.tray
    enabled: root.open
    function onRevealProgressChanged() {
      if (root.tray.revealProgress !== 1) return
      flyout.anchor.updateAnchor()
      strip.anchor.updateAnchor()
    }
  }

  PopupCard {
    id: flyout
    anchorItem: root
    owner: root
    bar: root.tray.bar
    open: root.open && !root.stripped
    triggerMode: "hover"
    margin: root.minimal ? 0 : Style.space(4)
    padding: root.minimal ? 0 : Style.space(6)
    contentWidth: root.minimal ? root.tray.barSize : flyout.fittedContentWidth(Style.space(180) + flyout.verticalContentInset)
    contentHeight: flyout.fittedContentHeight(column.implicitHeight)

    Flickable {
      anchors.fill: parent
      contentHeight: column.implicitHeight
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds
      clip: interactive

      Column {
        id: column
        width: parent.width

        Text {
          visible: !root.minimal
          width: parent.width
          leftPadding: Style.space(6)
          bottomPadding: Style.space(4)
          textFormat: Text.PlainText
          text: root.tray.folderName(root.modelData)
          color: Util.alpha(Commons.Color.popups.text, 0.6)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        Text {
          visible: root.rows.length === 0
          width: parent.width
          leftPadding: Style.space(6)
          textFormat: Text.PlainText
          text: root.tray.strings.t("folders.empty")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
        }

        Repeater {
          model: root.rows
          FolderRow {
            folder: root
            width: column.width
            slim: root.minimal
            live: root.open && !root.stripped
          }
        }
      }
    }
  }

  TrayStrip {
    id: strip
    folder: root
    open: root.open && root.stripped
  }
}
