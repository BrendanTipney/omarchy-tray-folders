import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WindowFrames.js" as WindowFrames

// A folder's minimal column on a horizontal bar: the bar turning the corner.
// As thick as the bar and joined to its edge, it grows out of it with the same
// icons in the same colors. A clear bar shows the wallpaper by having nothing
// in front of it; this sits over windows, so it draws the wallpaper itself,
// placed so each pixel lands where the desktop has it. Where it cuts into a
// window, that window's border goes around the cut.
PopupWindow {
  id: root

  required property Item folder
  readonly property Item tray: folder.tray
  readonly property var bar: tray.bar
  property bool open: false
  readonly property bool containsMouse: hover.hovered
  readonly property bool atBottom: !!bar && bar.position === "bottom"

  readonly property var barWindow: folder.QsWindow.window
  readonly property var barScreen: barWindow ? barWindow.screen : null
  readonly property int thickness: tray.barSize
  readonly property bool clear: !!bar && bar.transparent
  // Shown only once the wallpaper is in, so it never flashes empty.
  readonly property bool ready: !clear || wallpaper.status === Image.Ready || wallpaper.status === Image.Error
    || (tray.wallpaperKnown && tray.wallpaperPath === "")
  // The drawer carries the folder along as it slides, so it lands first.
  readonly property bool up: open && ready && tray.revealProgress === 1

  // Where it stands in the bar window, and how far its middle is from the
  // folder's: whole pixels for the strip, the rest made up by the icons.
  property int left: 0
  property real nudge: 0

  // Room around the strip for a window's border: both sides and the far end.
  readonly property int edge: tray.frames.size
  // Hyprland draws borders in whole device pixels, 3 for 2 at a scale of 1.25,
  // out from the window's own rounded edge.
  readonly property real scale: tray.frames.scale || 1
  readonly property real line: Math.round(edge * scale) / scale
  function drawnBottom(frame) {
    var origin = barScreen ? barScreen.y : 0
    return origin + Math.round((frame.y + frame.height - edge - origin) * scale) / scale + line
  }
  readonly property real screenLeft: (barScreen ? barScreen.x : 0) + left - edge
  readonly property real screenTop: !barScreen ? 0 : barScreen.y
    + (atBottom ? barScreen.height - thickness - implicitHeight : thickness)
  readonly property var cuts: WindowFrames.under(tray.frames.windows, screenLeft, screenTop, implicitWidth, implicitHeight)

  color: "transparent"
  implicitWidth: thickness + edge * 2
  implicitHeight: Math.max(1, rows.implicitHeight + edge)
  visible: up || shown > 0
  mask: Region { item: root.up ? shape : null }

  property real shown: up ? 1 : 0
  Behavior on shown {
    id: showing
    NumberAnimation {
      duration: Style.duration(showing.targetValue > 0 ? 180 : 120)
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }
  }

  onEdgeChanged: anchor.updateAnchor()
  onOpenChanged: {
    if (!bar) return
    if (open) bar.requestPopout(folder)
    else if (bar.activePopout === folder) bar.releasePopout(folder)
  }

  anchor {
    window: root.barWindow
    adjustment: PopupAdjustment.None
    edges: Edges.Top | Edges.Left
    gravity: Edges.Bottom | Edges.Right
    rect.width: 1
    rect.height: 1

    onAnchoring: {
      var window = root.barWindow
      if (!window) return
      var middle = window.contentItem.mapFromItem(root.folder, root.folder.width / 2, 0).x
      root.left = Math.round(middle - root.thickness / 2)
      root.nudge = middle - root.thickness / 2 - root.left
      // qmllint disable unresolved-type
      root.anchor.rect.x = root.left - root.edge
      root.anchor.rect.y = root.atBottom ? window.height - root.thickness - root.implicitHeight : root.thickness
      // qmllint enable unresolved-type
    }
  }

  // The folder or icon under the pointer names itself beside the strip, on the bar's own
  // timing: after a pause, then at once from one icon to the next.
  property Item tipRow: null
  property bool tipShown: false
  function point(row, pointed) {
    if (pointed) {
      tipRow = row
      if (tipShown || Date.now() - tray.tipHiddenAt < 400) tipShown = true
      else tipDelay.restart()
      tip.anchor.updateAnchor()
    } else if (tipRow === row) {
      hideTip()
    }
  }
  function hideTip() {
    tipDelay.stop()
    if (tip.visible) tray.tipHiddenAt = Date.now()
    tipShown = false
    tipRow = null
  }
  onUpChanged: if (!up) hideTip()
  // The strip finds its place as it opens; a label already up goes with it.
  onLeftChanged: tip.anchor.updateAnchor()
  onImplicitHeightChanged: tip.anchor.updateAnchor()
  Timer { id: tipDelay; interval: 400; onTriggered: if (root.tipRow) root.tipShown = true }

  PopupWindow {
    id: tip
    visible: root.up && root.tipShown && !!root.tipRow && tipLabel.text !== ""
    color: "transparent"
    // It never takes the pointer from the icons.
    mask: Region {}
    // In steps of 4, whole device pixels at any quarter scale, or the far
    // border is cut off.
    implicitWidth: Math.ceil(bubble.implicitWidth / 4) * 4
    implicitHeight: Math.ceil(bubble.implicitHeight / 4) * 4

    // A fresh surface starts at a whole-number scale; it stays unseen until it
    // has the screen's own, as the bar's does.
    readonly property bool scaleReady: visible && !!root.barWindow
      && Math.round(devicePixelRatio * 120) === Math.round(root.barWindow.devicePixelRatio * 120)
    property bool revealed: false
    onVisibleChanged: if (!visible) revealed = false
    onScaleReadyChanged: if (scaleReady) Qt.callLater(function() { if (tip.scaleReady) tip.revealed = true })
    onImplicitWidthChanged: anchor.updateAnchor()

    anchor {
      window: root.barWindow
      adjustment: PopupAdjustment.None
      edges: Edges.Top | Edges.Left
      gravity: Edges.Bottom | Edges.Right
      rect.width: 1
      rect.height: 1

      onAnchoring: {
        var window = root.barWindow
        var row = root.tipRow
        if (!window || !row) return
        // Right of the strip, or left of it where the screen ends.
        var x = root.left + root.thickness + root.edge + 6
        if (x + tip.implicitWidth > window.width) x = root.left - root.edge - 6 - tip.implicitWidth
        var top = root.atBottom ? window.height - root.thickness - root.implicitHeight : root.thickness
        var y = top + (root.atBottom ? root.edge : 0) + row.y + (row.height - tip.implicitHeight) / 2
        // The folder itself is in the bar: its name goes at the strip's foot.
        if (row === root.folder) y = root.atBottom ? window.height : 0
        // Clear of the bar, whose own icons sit beside the strip.
        y = root.atBottom ? Math.min(y, window.height - root.thickness - tip.implicitHeight - 2) : Math.max(y, root.thickness + 2)
        // qmllint disable unresolved-type
        tip.anchor.rect.x = Math.round(Math.max(0, x))
        tip.anchor.rect.y = Math.round(y)
        // qmllint enable unresolved-type
      }
    }

    BorderSurface {
      id: bubble
      anchors.fill: parent
      opacity: tip.revealed ? 1 : 0
      implicitWidth: tipLabel.implicitWidth + 20
      implicitHeight: tipLabel.implicitHeight + 14
      color: Commons.Color.tooltip.background
      borderSpec: Border.surfaceSpec("tooltip", "border", Commons.Color.tooltip.border, 1)
      radius: Style.cornerRadius

      Text {
        id: tipLabel
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.tipRow ? root.tipRow.tip : ""
        color: Commons.Color.tooltip.text
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
        horizontalAlignment: Text.AlignHCenter
      }
    }
  }

  // What has grown out so far, held to the bar's edge. The border's room is
  // part of it only over a window.
  Item {
    id: shape
    readonly property int inset: root.cuts.length > 0 ? 0 : root.edge
    x: inset
    width: parent.width - inset * 2
    height: Math.round(parent.height * root.shown)
    y: root.atBottom ? parent.height - height : 0
    clip: true

    Rectangle {
      anchors.fill: parent
      visible: !root.clear || wallpaper.status !== Image.Ready
      color: root.bar ? Qt.rgba(root.bar.background.r, root.bar.background.g, root.bar.background.b, 1) : "black"
    }

    // The whole screen's wallpaper, cropped as the desktop crops it. The
    // strip is a window onto it, so it holds still as the strip grows.
    Image {
      id: wallpaper
      visible: root.clear && status === Image.Ready
      x: root.edge - root.left - shape.x
      y: (root.atBottom ? root.implicitHeight + root.thickness - height : -root.thickness) - shape.y
      width: root.barScreen ? root.barScreen.width : 0
      height: root.barScreen ? root.barScreen.height : 0
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      // Loaded as the drawer opens, ahead of the folder, and let go after.
      source: root.clear && root.folder.stripped && (root.tray.drawerOpen || root.visible) && root.tray.wallpaperPath
        ? Util.fileUrl(root.tray.wallpaperPath) : ""
    }

    // Each window's border around the cut, as far as the window goes, so it
    // meets the border along the window's own edge and stops there.
    Repeater {
      model: root.cuts
      Item {
        id: cut
        required property var modelData
        x: modelData.x - root.screenLeft - shape.x
        y: modelData.y - root.screenTop - shape.y
        width: modelData.width
        height: root.drawnBottom(modelData) - modelData.y
        clip: true
        visible: modelData.color !== ""

        Item {
          x: -cut.x
          y: -cut.y
          width: shape.width
          height: shape.height

          Rectangle {
            y: root.atBottom ? 0 : parent.height - height
            width: parent.width
            height: Math.min(root.line, parent.height)
            color: cut.modelData.color || "transparent"
          }
          Repeater {
            model: 2
            Rectangle {
              required property int index
              x: index === 0 ? 0 : parent.width - width
              y: root.atBottom ? root.line : 0
              width: root.line
              height: Math.max(0, parent.height - root.line)
              color: cut.modelData.color || "transparent"
            }
          }
        }
      }
    }

    // The icons ride out on the strip's far end.
    Column {
      id: rows
      x: root.edge - shape.x + root.nudge
      y: root.atBottom ? root.edge : shape.height - root.edge - implicitHeight
      width: root.thickness

      Repeater {
        model: root.folder.rows
        FolderRow {
          folder: root.folder
          width: rows.width
          slim: true
          onBar: true
          live: root.open
          onPointedChanged: root.point(this, pointed)
        }
      }
    }

    HoverHandler { id: hover }
  }
}
