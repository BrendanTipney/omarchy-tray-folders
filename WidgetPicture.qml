import QtQuick
import QtQuick.Effects

// A bar widget's icon as the bar draws it, for a window the widget isn't in.
// It is retaken while shown, so counts and states keep up. `tinted` paints it
// in `color`, for a card: the bar's own text color can suit the wallpaper
// instead.
Item {
  id: root

  property Item widget: null
  property bool live: false
  property color color: "white"
  property bool tinted: true
  // Holds the picture's file alive while it is shown.
  property var shot: null

  implicitWidth: widget ? widget.width : 0
  implicitHeight: widget ? widget.height : 0

  function take() {
    if (!widget || widget.width <= 0 || widget.height <= 0) return
    var scale = Math.max(2, Math.ceil(Screen.devicePixelRatio))
    widget.grabToImage(function(result) {
      if (root) root.shot = result
    }, Qt.size(Math.ceil(widget.width * scale), Math.ceil(widget.height * scale)))
  }

  onLiveChanged: if (live) take()
  Component.onCompleted: if (live) take()

  Timer {
    interval: 1000
    repeat: true
    running: root.live
    onTriggered: root.take()
  }

  Image {
    id: image
    anchors.fill: parent
    source: root.shot ? root.shot.url : ""
    fillMode: Image.PreserveAspectFit
    visible: !root.tinted
    layer.enabled: root.tinted
  }

  Rectangle {
    anchors.fill: image
    color: root.color
    visible: root.tinted && image.status === Image.Ready
    layer.enabled: root.tinted
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: image
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }
}
