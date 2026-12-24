import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Services.SystemTray
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TrayModel.js" as TrayModel
import "FolderModel.js" as FolderModel
import "WindowFrames.js" as WindowFrames

BarWidget {
  id: root
  moduleName: "omarchy.tray"

  property bool expanded: false
  property bool managePopupOpen: false
  property bool trayMenuOpen: false
  property var activeTrayItem: null
  property var activeTrayAnchor: null
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property var pinnedIds: settings.pinned instanceof Array ? settings.pinned : []
  readonly property var hiddenIds: settings.hidden instanceof Array ? settings.hidden : []
  readonly property var pinnedItems: bucket("pinned")
  readonly property var drawerItems: bucket("drawer")
  readonly property var allItems: bucket("all")
  readonly property int drawerCount: drawerItems.length

  // Folders: icons gathered behind one, which opens as a column on hover
  // (TrayFolder). Their items are keyed "app:<tray id>" and "widget:<id>".
  readonly property var folders: FolderModel.normalize(settings.folders)
  readonly property bool folderLabels: settings.folderLabels !== false
  readonly property int foldersExtent: folders.length * trayItemExtent
  readonly property var sectionIds: {
    var entries = bar && bar.layoutConfig && Array.isArray(bar.layoutConfig.tray) ? bar.layoutConfig.tray : []
    return entries.map(function(entry) { return TrayModel.entryId(entry) }).filter(function(id) { return id !== "" })
  }
  // The folder whose column is open, and the folders' buttons by id.
  property string openFolderId: ""
  property var folderButtons: ({})
  // The bar's slots for the tray section's widgets, by widget id.
  property var sectionSlots: ({})
  // What the manage popup is choosing for: a folder's icon, or an icon's folder.
  property string editingFolderId: ""
  property string assigningKey: ""

  Commons.Translations { id: folderStrings; directory: Qt.resolvedUrl("i18n") }
  readonly property alias strings: folderStrings

  function folderName(folder) {
    return folder.name || strings.t("icon." + folder.icon)
  }

  function appLabel(item) {
    var id = String(item.id || "")
    return String(item.title || "").trim() || String(item.tooltipTitle || "").trim()
      || id.substring(id.lastIndexOf("/") + 1) || Commons.I18n.t("tray.unknown")
  }

  // What a folder's column shows now: its running apps and visible widgets,
  // in the order they were put in.
  function folderRows(folder) {
    var rows = []
    for (var i = 0; i < folder.items.length; i++) {
      var key = folder.items[i]
      if (key.indexOf("app:") === 0) {
        for (var j = 0; j < allItems.length; j++) {
          if ("app:" + String(allItems[j].id || "") === key)
            rows.push({ key: key, app: allItems[j], slot: null, label: appLabel(allItems[j]) })
        }
      } else {
        var id = key.slice(7)
        var slot = sectionSlots[id]
        if (slot && slot.widgetWidth > 0 && slot.widgetHeight > 0)
          rows.push({ key: key, app: null, slot: slot, label: FolderModel.widgetLabel(id) })
      }
    }
    return rows
  }

  // The wallpaper on this screen, for the folders' strips to match (TrayStrip):
  // the Wallpapers plugin's own picture for the monitor, or else Omarchy's.
  // Asked for each time the drawer opens. Empty for one that can't be matched,
  // such as a video.
  property string wallpaperPath: ""
  property bool wallpaperKnown: false
  Process {
    id: wallpaperProc
    command: ["bash", "-c", "omarchy-shell nullmoniker.wallpapers status 2>/dev/null | head -c 200000 | tr -d '\\n'; echo; readlink -f \"$HOME/.local/state/omarchy/current/background\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = String(text).split("\n")
        var path = lines.length > 1 ? lines[1].trim() : ""
        var window = root.QsWindow.window
        try {
          var result = JSON.parse(lines[0]).results[window.screen.name]
          if (result && result.path) path = String(result.path)
        } catch (error) {}
        root.wallpaperPath = path.charAt(0) === "/" && !Util.isVideoPath(path) ? path : ""
        root.wallpaperKnown = true
      }
    }
  }
  function findWallpaper() {
    if (!folderLabels && folders.length > 0 && bar && bar.transparent) wallpaperProc.running = true
  }

  // The windows on this screen and their borders, which a folder's strip takes
  // on where it cuts into one. Asked for as the drawer and a folder open, and
  // again as focus or the windows change under an open one.
  property var frames: ({ size: 0, windows: [] })
  Process {
    id: framesProc
    property bool again: false
    command: ["bash", "-c", "{ hyprctl -j monitors; hyprctl -j clients; hyprctl -j activewindow; hyprctl -j getoption general:border_size; hyprctl -j getoption general:col.active_border; hyprctl -j getoption general:col.inactive_border; } | jq -sc ."]
    stdout: StdioCollector {
      onStreamFinished: {
        var window = root.QsWindow.window
        try {
          root.frames = WindowFrames.read(JSON.parse(text), window.screen.name)
        } catch (error) {
          root.frames = { size: 0, windows: [] }
        }
      }
    }
    onExited: if (again) { again = false; running = true }
  }
  function findFrames() {
    if (folderLabels || folders.length === 0) return
    if (framesProc.running) framesProc.again = true
    else framesProc.running = true
  }
  onOpenFolderIdChanged: if (openFolderId !== "") findFrames()
  Connections {
    target: Hyprland
    enabled: root.openFolderId !== ""
    function onRawEvent(event) {
      if (/^(activewindowv2|openwindow|closewindow|movewindowv2|workspacev2|changefloatingmode|fullscreen|activespecial)$/.test(event.name)) root.findFrames()
    }
  }

  // When a folder's strip last hid a label: the next one, in any folder, skips
  // the pause for a moment after.
  property double tipHiddenAt: 0

  // A folder name being typed ({ id, text }). It goes out with whatever is
  // saved next, as saving anything rebuilds the row it is typed in.
  property var nameDraft: null
  function commitName() { if (nameDraft) saveSettings({}) }
  onEditingFolderIdChanged: commitName()

  function saveFolders(next) { saveSettings({ folders: next }) }

  // A foldered icon is neither pinned nor hidden.
  function assignFolder(key, folderId) {
    var changes = { folders: FolderModel.assign(folders, key, folderId) }
    if (folderId && key.indexOf("app:") === 0) {
      var other = function(id) { return "app:" + id !== key }
      changes.pinned = pinnedIds.filter(other)
      changes.hidden = hiddenIds.filter(other)
    }
    assigningKey = ""
    saveSettings(changes)
  }

  // The bar draws every tray section widget into one list. A foldered one
  // stays alive in its slot, but takes no room, is not drawn and takes no
  // pointer, and is moved under its folder, so a panel it opens hangs from
  // there. The folder's column shows a picture of it and passes on clicks.
  function syncSectionSlots() {
    var list = sectionList
    var found = ({})
    var children = list ? list.children : []
    for (var i = 0; i < children.length; i++) {
      var slot = children[i]
      if (!slot || !("widgetKey" in slot) || !slot.moduleName) continue
      found[slot.moduleName] = slot
      var button = folderButtons[FolderModel.folderIdOf(folders, "widget:" + slot.moduleName)] || null
      slot.opacity = button ? 0 : 1
      slot.enabled = !button
      slot.Layout.maximumWidth = button && !vertical ? 0 : Number.POSITIVE_INFINITY
      slot.Layout.maximumHeight = button && vertical ? 0 : Number.POSITIVE_INFINITY
      placeSlot(slot, button)
    }
    sectionSlots = found
    for (var id in folderButtons) folderButtons[id].claimClicks()
  }

  function placeSlot(slot, button) {
    var shift = slot.transform.length > 0 ? slot.transform[0] : null
    if (!shift) {
      if (!button) return
      shift = slotShift.createObject(slot)
      slot.transform = [shift]
    }
    var at = button ? button.mapToItem(slot.parent, 0, 0) : null
    shift.x = at && !vertical ? at.x + (button.width - slot.widgetWidth) / 2 - slot.x : 0
    shift.y = at && vertical ? at.y + (button.height - slot.widgetHeight) / 2 - slot.y : 0
  }

  function pressWidget(slot, button, mouseButton) {
    if (!slot || !slot.activeItem) return
    placeSlot(slot, button)
    var target = pressTarget(slot.activeItem)
    if (target) target.triggerPress(mouseButton)
    else if (typeof slot.activeItem.open === "function") slot.activeItem.open()
  }

  function pressTarget(item) {
    if (!item || item.visible === false) return null
    if (typeof item.triggerPress === "function") return item
    for (var i = 0; i < item.children.length; i++) {
      var target = pressTarget(item.children[i])
      if (target) return target
    }
    return null
  }

  function registerFolderButton(id, button) {
    var next = Object.assign({}, folderButtons)
    if (button) next[id] = button
    else delete next[id]
    folderButtons = next
  }

  // The bar's list, once it has been built into sectionHost through a Loader.
  readonly property Item sectionList: {
    var hosted = sectionHost ? sectionHost.children : []
    for (var i = 0; i < hosted.length; i++) if (hosted[i] && hosted[i].item) return hosted[i].item
    return null
  }

  Component { id: slotShift; Translate {} }
  Timer { id: slotSync; interval: 0; onTriggered: root.syncSectionSlots() }
  Connections {
    target: root.sectionList
    function onChildrenChanged() { slotSync.restart() }
    function onWidthChanged() { slotSync.restart() }
    function onHeightChanged() { slotSync.restart() }
  }
  onSectionListChanged: slotSync.restart()
  onFoldersChanged: slotSync.restart()
  onFolderButtonsChanged: slotSync.restart()
  onSectionIdsChanged: slotSync.restart()
  onDrawerCountChanged: slotSync.restart()
  onVerticalChanged: slotSync.restart()

  readonly property int trayItemExtent: Style.bar.iconSlot
  readonly property int trayItemGap: 0
  readonly property int trayJoinGap: 0
  // Bar widgets dragged into the tray section sit in the drawer after the
  // app icons. The bar draws them into sectionHost, and outlines it while a
  // widget is dragged, as it does the center box.
  property Item sectionHost: null
  // The part of the tray section the drawer shows, in the tray ({ x, y,
  // width, height }), or null while it shows none of it. It moves with the
  // drawer's contents as they slide in and out, and is cut to the drawer as
  // they are, so the bar's outline of it never reaches past the tray.
  readonly property var sectionShown: trayContent.item ? trayContent.item.sectionShown : null
  readonly property int sectionCount: bar && bar.layoutConfig && Array.isArray(bar.layoutConfig.tray) ? bar.layoutConfig.tray.length : 0
  readonly property real sectionExtent: sectionHost ? (vertical ? sectionHost.implicitHeight : sectionHost.implicitWidth) : 0
  readonly property bool hasDrawer: allItems.length > 0 || folders.length > 0 || sectionCount > 0 || barDragging
  readonly property int drawerExtent: drawerCount * trayItemExtent + Math.max(0, drawerCount - 1) * trayItemGap + foldersExtent + sectionExtent
  // A widget being dragged along the bar opens the drawer, to show where it
  // can go, and so does any panel open from the tray or the tray section.
  readonly property bool barDragging: !!bar && bar.traySectionDragActive === true
  readonly property bool holdOpen: trayMenuOpen || managePopupOpen || openFolderId !== "" || barDragging || (!!bar && bar.traySectionPopoutOpen === true)
  // The mark under the bar sits under the icon whose menu is open.
  readonly property Item openPanelIndicatorItem: trayMenuOpen ? activeTrayAnchor : null
  // Expand briskly on hover and collapse slightly faster so the drawer stays crisp.
  readonly property int expandDuration: 200
  readonly property int collapseDuration: 135
  readonly property bool drawerOpen: expanded || holdOpen
  property real revealProgress: 0
  readonly property real revealExtent: drawerExtent * revealProgress
  // The pinned icons sit against the tray's fixed edge with the chevron past
  // them. Opening, the drawer grows the tray between the two and pushes the
  // chevron out of the way, while the pointer that opened it stays over the
  // drawer. A centered tray keeps the end-fixed arrangement.
  readonly property bool fixedAtStart: fixedEdge === "start"
  // The edge the tray section's widgets grow from: the one the pinned icons
  // keep to, beside which the section opens.
  readonly property string sectionEdge: fixedAtStart ? "start" : "end"

  // Submenu drill-down state. QsMenuEntry.display() renders a *platform* menu,
  // which Quickshell refuses unless the shell root sets `//@ pragma
  // UseQApplication` - omarchy's shell.qml does not, so every submenu click was
  // a silent no-op ("Cannot display PlatformMenuEntry as quickshell was not
  // started in QApplication mode" in the shell log) and apps whose whole UI is
  // submenus, e.g. radiotray-ng's station list, were unusable. QsMenuEntry
  // inherits QsMenuHandle, so a child entry can feed a nested QsMenuOpener and
  // render inside this popup instead of going through the platform. Each level
  // keeps its own live opener: a child entry is owned by its parent opener's
  // model, so collapsing the stack to a single opener would destroy the very
  // entry being displayed (submenu turns up empty).
  property var submenuStack: []
  readonly property int submenuDepth: submenuStack.length
  readonly property string currentTitle: submenuDepth > 0 ? submenuStack[submenuDepth - 1].title : ""
  readonly property var currentChildren: submenuDepth > 0
    ? submenuStack[submenuDepth - 1].opener.children
    : trayMenuOpener.children

  // Changing level rebuilds the row delegates synchronously, so the next
  // row lands under a cursor that hasn't moved. Submenu clicks used to be
  // silent no-ops, which trained users to click them twice, and that second
  // click would now fire whatever entry took the spot. Ignore row clicks for
  // a beat after each level change; a deliberate follow-up click is slower.
  property bool menuLevelSettling: false

  Component {
    id: submenuOpenerComponent
    QsMenuOpener {}
  }

  Timer {
    id: menuLevelSettleTimer
    interval: 250
    onTriggered: root.menuLevelSettling = false
  }

  function settleMenuLevel() {
    menuLevelSettling = true
    menuLevelSettleTimer.restart()
  }

  function resetTrayMenu() {
    menuLevelSettling = false
    menuLevelSettleTimer.stop()
    // Flickable keeps its offset across a model swap whenever the new content
    // is still tall enough to hold it, so a menu dismissed while scrolled
    // would otherwise reopen part-way down with its first entries off screen.
    trayMenuFlick.contentY = 0
    // Clear the reactive stack before tearing anything down, so no binding can
    // read a partially-destroyed opener while this runs. Then destroy deepest
    // first: an inner opener's menu entry is owned by its parent's children
    // model, so destroying a parent first would invalidate an entry a still-
    // live child opener references.
    var openers = submenuStack
    submenuStack = []
    for (var i = openers.length - 1; i >= 0; i--) openers[i].opener.destroy()
  }

  function enterSubmenu(entry, title) {
    var opener = submenuOpenerComponent.createObject(root, { menu: entry })
    if (!opener) return
    var stack = submenuStack.slice()
    stack.push({ opener: opener, title: title })
    submenuStack = stack
    settleMenuLevel()
  }

  function leaveSubmenu() {
    if (submenuStack.length === 0) return
    var stack = submenuStack.slice()
    var top = stack.pop()
    submenuStack = stack
    top.opener.destroy()
    settleMenuLevel()
  }

  function close() {
    managePopupOpen = false
    trayMenuOpen = false
  }

  function openTrayMenu(item, anchorItem, mouse) {
    if (!item) return

    // Apps that draw their own context menu (Windows apps under Wine) publish
    // no D-Bus menu, and Quickshell can only show D-Bus menus. Ask the app
    // for its menu instead.
    if (!item.hasMenu) {
      Util.execArgv(["omarchy-tray-context-menu", item.id])
      return
    }

    if (!item.menu) {
      var point = anchorItem.QsWindow.contentItem.mapFromItem(anchorItem, mouse.x, mouse.y)
      item.display(anchorItem.QsWindow.window, point.x, point.y)
      return
    }

    // Reset before switching items: trayMenuOpener.menu binds to
    // activeTrayItem.menu, so assigning a new item invalidates the old root's
    // children immediately, before any nested opener referencing them would
    // otherwise get torn down.
    resetTrayMenu()
    activeTrayItem = item
    activeTrayAnchor = anchorItem
    trayMenuOpen = true
  }

  function trayTooltip(item) {
    return item.tooltipTitle || item.title || item.id || ""
  }

  function classifyItem(item) {
    var iid = String(item.id || "")
    if (FolderModel.folderIdOf(folders, "app:" + iid)) return "folder"
    if (hiddenIds.indexOf(iid) !== -1) return "hidden"
    if (pinnedIds.indexOf(iid) !== -1) return "pinned"
    return "drawer"
  }

  function ownedByOmarchy(item) {
    var layout = root.bar && root.bar.layoutConfig ? root.bar.layoutConfig : null
    return TrayModel.ownedByOmarchy(item, layout)
  }

  function bucket(category) {
    var values = SystemTray.items.values
    var result = []
    for (var i = 0; i < values.length; i++) {
      var item = values[i]
      if (item.status === Status.Passive) continue
      if (ownedByOmarchy(item)) continue
      if (category === "all") {
        result.push(item)
        continue
      }
      if (classifyItem(item) === category) result.push(item)
    }
    return result
  }

  // Writes some of the tray's settings, keeping the rest.
  function saveSettings(changes) {
    if (!root.bar || !root.bar.shell || typeof root.bar.shell.updateEntryInline !== "function") return
    var id = root.moduleName || "omarchy.tray"
    if (nameDraft) {
      changes = Object.assign({}, changes, { folders: FolderModel.setName(changes.folders || folders, nameDraft.id, nameDraft.text) })
      nameDraft = null
    }
    root.bar.shell.updateEntryInline(id, Object.assign({ pinned: pinnedIds, hidden: hiddenIds }, settings, changes, { id: id }))
  }

  // Pinned, hidden and in a folder are each instead of the others.
  function toggleIn(name, other, iid) {
    var changes = ({})
    var ids = name === "pinned" ? pinnedIds : hiddenIds
    var others = name === "pinned" ? hiddenIds : pinnedIds
    if (ids.indexOf(iid) !== -1) {
      changes[name] = ids.filter(function(id) { return id !== iid })
    } else {
      changes[name] = ids.concat([iid])
      changes[other] = others.filter(function(id) { return id !== iid })
      changes.folders = FolderModel.assign(folders, "app:" + iid, "")
    }
    saveSettings(changes)
  }

  function togglePin(iid) { toggleIn("pinned", "hidden", iid) }
  function toggleHide(iid) { toggleIn("hidden", "pinned", iid) }

  visible: pinnedItems.length > 0 || hasDrawer
  clip: false
  implicitWidth: root.vertical ? root.barSize : trayContent.implicitWidth
  implicitHeight: root.vertical ? trayContent.implicitHeight : root.barSize

  Component.onCompleted: revealProgress = drawerOpen ? 1 : 0

  onDrawerOpenChanged: {
    if (drawerOpen) {
      findWallpaper()
      findFrames()
    }
    revealAnimation.stop()
    var target = drawerOpen ? 1 : 0
    var duration = Style.duration(drawerOpen ? expandDuration : collapseDuration)
    if (duration <= 0) {
      revealProgress = target
      return
    }
    revealAnimation.to = target
    revealAnimation.duration = duration
    revealAnimation.start()
  }

  NumberAnimation {
    id: revealAnimation
    target: root
    property: "revealProgress"
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
  }

  // The section from `start`, `length` long along the bar, as far as the
  // drawer's clip from `clipStart`, `clipLength` long, shows it
  // (TrayModel.shownSpan).
  function shownSection(clipStart, clipLength, start, length) {
    var span = TrayModel.shownSpan(clipStart, clipLength, start, length)
    if (!span) return null
    return vertical
      ? { x: 0, y: span.start, width: barSize, height: span.length }
      : { x: span.start, y: 0, width: span.length, height: barSize }
  }

  Loader {
    id: trayContent
    anchors.fill: parent
    sourceComponent: root.vertical ? verticalTray : horizontalTray
  }

  Component {
    id: horizontalTray

    Item {
      id: horizontalTrayRoot

      readonly property int chevronWidth: root.hasDrawer ? expandIcon.implicitWidth : 0
      readonly property var sectionShown: root.shownSection(drawerArea.x + trayClip.x, trayClip.width, drawerArea.x + trayClip.x + drawerContent.x + section.x, section.width)

      implicitWidth: pinnedRow.implicitWidth + chevronWidth + root.revealExtent
      implicitHeight: root.barSize

      Item {
        id: drawerArea
        x: root.fixedAtStart ? pinnedRow.implicitWidth : 0
        width: horizontalTrayRoot.chevronWidth + root.revealExtent
        height: root.barSize
        visible: root.hasDrawer

        HoverHandler {
          onHoveredChanged: root.expanded = hovered
        }

        BarIconButton {
          id: expandIcon
          bar: root.bar
          width: implicitWidth
          height: implicitHeight
          x: root.fixedAtStart ? root.revealExtent : 0
          text: root.fixedAtStart ? "\uf054" : "\uf053"
          onPressed: function(button) {
            if (button === Qt.LeftButton || button === Qt.RightButton) root.managePopupOpen = !root.managePopupOpen
          }
        }

        // The icons and the tray section travel out with the chevron from
        // beside the pinned icons, the section nearest them.
        Item {
          id: trayClip
          x: root.fixedAtStart ? 0 : expandIcon.width
          anchors.verticalCenter: parent.verticalCenter
          width: root.revealExtent
          height: root.barSize
          clip: true

          Item {
            id: drawerContent
            x: root.fixedAtStart ? root.revealExtent - root.drawerExtent : 0
            width: root.drawerExtent
            height: root.barSize

            Row {
              id: trayIcons
              x: root.fixedAtStart ? root.sectionExtent + root.foldersExtent : 0
              anchors.verticalCenter: parent.verticalCenter
              spacing: root.trayItemGap
              layer.enabled: true

              Repeater {
                model: root.drawerItems
                TrayItem {}
              }
            }

            Row {
              id: folderIcons
              // Over the foldered widgets, which wait under their folders.
              z: 1
              x: root.fixedAtStart ? root.sectionExtent : trayIcons.width
              anchors.verticalCenter: parent.verticalCenter

              Repeater {
                model: root.folders
                TrayFolder { tray: root }
              }
            }

            // Placed by hand: a Row leaves a child with no width where it
            // was, and an empty section has none.
            SectionArea {
              id: section
              x: root.fixedAtStart ? 0 : trayIcons.width + root.foldersExtent
              anchors.verticalCenter: parent.verticalCenter
            }
          }
        }
      }

      Row {
        id: pinnedRow
        x: root.fixedAtStart ? 0 : drawerArea.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.trayItemGap
        leftPadding: !root.fixedAtStart && root.pinnedItems.length > 0 && root.allItems.length > 0 ? root.trayJoinGap : 0
        rightPadding: root.fixedAtStart && root.pinnedItems.length > 0 && root.allItems.length > 0 ? root.trayJoinGap : 0
        Repeater {
          model: root.pinnedItems
          TrayItem {}
        }
      }
    }
  }

  Component {
    id: verticalTray

    Item {
      id: verticalTrayRoot

      readonly property int chevronHeight: root.hasDrawer ? expandIcon.implicitHeight : 0
      readonly property var sectionShown: root.shownSection(drawerArea.y + trayClip.y, trayClip.height, drawerArea.y + trayClip.y + drawerContent.y + section.y, section.height)

      implicitWidth: root.barSize
      implicitHeight: pinnedCol.implicitHeight + chevronHeight + root.revealExtent

      Item {
        id: drawerArea
        y: root.fixedAtStart ? pinnedCol.implicitHeight : 0
        width: root.barSize
        height: verticalTrayRoot.chevronHeight + root.revealExtent
        visible: root.hasDrawer

        HoverHandler {
          onHoveredChanged: root.expanded = hovered
        }

        BarIconButton {
          id: expandIcon
          bar: root.bar
          width: implicitWidth
          height: implicitHeight
          y: root.fixedAtStart ? root.revealExtent : 0
          text: root.fixedAtStart ? "\uf054" : "\uf053"
          textRotation: 90
          onPressed: function(button) {
            if (button === Qt.LeftButton || button === Qt.RightButton) root.managePopupOpen = !root.managePopupOpen
          }
        }

        // The icons and the tray section travel out with the chevron from
        // beside the pinned icons, the section nearest them.
        Item {
          id: trayClip
          y: root.fixedAtStart ? 0 : expandIcon.height
          anchors.horizontalCenter: parent.horizontalCenter
          width: root.barSize
          height: root.revealExtent
          clip: true

          Item {
            id: drawerContent
            y: root.fixedAtStart ? root.revealExtent - root.drawerExtent : 0
            width: root.barSize
            height: root.drawerExtent

            Column {
              id: trayIcons
              y: root.fixedAtStart ? root.sectionExtent + root.foldersExtent : 0
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: root.trayItemGap
              layer.enabled: true

              Repeater {
                model: root.drawerItems
                TrayItem {}
              }
            }

            Column {
              id: folderIcons
              // Over the foldered widgets, which wait under their folders.
              z: 1
              y: root.fixedAtStart ? root.sectionExtent : trayIcons.height
              anchors.horizontalCenter: parent.horizontalCenter

              Repeater {
                model: root.folders
                TrayFolder { tray: root }
              }
            }

            // Placed by hand: a Column leaves a child with no height where it
            // was, and an empty section has none.
            SectionArea {
              id: section
              y: root.fixedAtStart ? 0 : trayIcons.height + root.foldersExtent
              anchors.horizontalCenter: parent.horizontalCenter
            }
          }
        }
      }

      Column {
        id: pinnedCol
        y: root.fixedAtStart ? 0 : drawerArea.height
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.trayItemGap
        topPadding: !root.fixedAtStart && root.pinnedItems.length > 0 && root.allItems.length > 0 ? root.trayJoinGap : 0
        bottomPadding: root.fixedAtStart && root.pinnedItems.length > 0 && root.allItems.length > 0 ? root.trayJoinGap : 0
        Repeater {
          model: root.pinnedItems
          TrayItem {}
        }
      }
    }
  }

  // A keyboard panel, so folder names can be typed in it.
  KeyboardPanel {
    id: managePopup
    anchorItem: root
    owner: root
    bar: root.bar
    open: root.managePopupOpen
    onVisibleChanged: if (!visible) {
      manageFlick.contentY = 0
      root.editingFolderId = ""
      root.assigningKey = ""
    }
    contentWidth: managePopup.fittedContentWidth(Style.space(380))
    contentHeight: managePopup.fittedContentHeight(
      manageHeader.implicitHeight + manageColumn.spacing + manageListColumn.implicitHeight,
      Style.space(560)
    )

    Column {
      id: manageColumn
      anchors.fill: parent
      spacing: Style.space(8)

      Column {
        id: manageHeader
        width: parent.width
        spacing: Style.space(8)

        Text {
          text: Commons.I18n.t("tray.title")
          textFormat: Text.PlainText
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
        }

        Text {
          text: Commons.I18n.t("tray.help")
          textFormat: Text.PlainText
          color: Qt.darker(root.foreground, 1.4)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          width: parent.width
        }

        Text {
          visible: root.allItems.length === 0
          text: Commons.I18n.t("tray.empty")
          textFormat: Text.PlainText
          color: Qt.darker(root.foreground, 1.5)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.italic: true
        }
      }

      Flickable {
        id: manageFlick
        width: manageColumn.width
        height: Math.max(0, manageColumn.height - manageHeader.height - manageColumn.spacing)
        contentWidth: width
        contentHeight: manageListColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar {
          id: manageScrollBar
          policy: ScrollBar.AsNeeded
        }

        WheelScroll {
          flickable: manageFlick
          stepHeight: 28 + manageListColumn.spacing
        }

        Column {
          id: manageListColumn
          width: manageFlick.width - (manageFlick.interactive ? manageScrollBar.width + Style.space(4) : 0)
          spacing: Style.space(8)

          Repeater {
            model: root.allItems
            delegate: Item {
              id: rowRoot
              required property var modelData
              required property int index
              width: manageListColumn.width
              implicitHeight: 28 + (rowPicker.visible ? rowPicker.height + Style.space(6) : 0)

              readonly property string itemId: String(modelData.id || "")
              readonly property string displayName: root.appLabel(modelData)
              readonly property bool isPinned: root.pinnedIds.indexOf(itemId) !== -1
              readonly property bool isHidden: root.hiddenIds.indexOf(itemId) !== -1

              TrayIcon {
                id: rowIcon
                y: Math.round((28 - height) / 2)
                anchors.left: parent.left
                width: 16
                height: 16
                icon: rowRoot.modelData.icon
              }

              Text {
                textFormat: Text.PlainText
                y: Math.round((28 - height) / 2)
                anchors.left: rowIcon.right
                anchors.leftMargin: Style.space(10)
                anchors.right: rowFolderBtn.left
                anchors.rightMargin: Style.space(8)
                text: rowRoot.displayName
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
              }

              FolderPicker {
                id: rowPicker
                tray: root
                itemKey: "app:" + rowRoot.itemId
                y: 28 + Style.space(3)
                width: parent.width
              }

              FolderBadge {
                id: rowFolderBtn
                tray: root
                itemKey: "app:" + rowRoot.itemId
                y: Math.round((28 - height) / 2)
                anchors.right: rowHideBtn.left
                anchors.rightMargin: Style.space(6)
              }

              Button {
                id: rowPinBtn
                y: Math.round((28 - height) / 2)
                anchors.right: parent.right
                iconText: "\uf08d"
                text: rowRoot.isPinned ? Commons.I18n.t("tray.unpin") : Commons.I18n.t("tray.pin")
                foreground: root.foreground
                horizontalPadding: 8
                verticalPadding: 3
                iconSize: Style.font.bodySmall
                fontSize: Style.font.bodySmall
                onClicked: root.togglePin(rowRoot.itemId)
              }

              Button {
                id: rowHideBtn
                y: Math.round((28 - height) / 2)
                anchors.right: rowPinBtn.left
                anchors.rightMargin: Style.space(6)
                iconText: "\uf06e"
                text: rowRoot.isHidden ? Commons.I18n.t("tray.show") : Commons.I18n.t("tray.hide")
                foreground: root.foreground
                horizontalPadding: 8
                verticalPadding: 3
                iconSize: Style.font.bodySmall
                fontSize: Style.font.bodySmall
                onClicked: root.toggleHide(rowRoot.itemId)
              }
            }
          }

          FolderManager {
            tray: root
            width: manageListColumn.width
          }
        }
      }
    }
  }

  QsMenuOpener {
    id: trayMenuOpener
    menu: root.activeTrayItem ? root.activeTrayItem.menu : null
  }

  PopupCard {
    id: trayMenuPopup
    anchorItem: root.activeTrayAnchor || root
    owner: root
    bar: root.bar
    open: root.trayMenuOpen
    // The card fades out over 140ms (visible stays true for that whole time --
    // see PopupCard's own visible: open || card.opacity > 0), so resetting on
    // "open" would swap a live submenu for the root menu mid-fade: a visible
    // flash, and a resize/reposition if the two have different geometry. Wait
    // for the fade to actually finish. Switching to a different tray item
    // still resets immediately, from openTrayMenu() itself.
    onVisibleChanged: if (!visible) root.resetTrayMenu()
    padding: Style.space(8)
    borderColor: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45)
    contentWidth: trayMenuPopup.fittedContentWidth(Style.space(232))
    contentHeight: trayMenuPopup.fittedContentHeight(menuHeaderHeight + trayMenuColumn.implicitHeight, Style.space(420))

    // Column skips invisible children but keeps reporting their height, so
    // read the header's extent through its own visibility.
    readonly property int menuHeaderHeight: menuHeader.visible ? menuHeader.implicitHeight : 0

    Column {
      id: trayMenuLayout
      anchors.fill: parent
      spacing: 0

      // Header for a drilled-into submenu: names where we are and walks back
      // out. Pinned above the Flickable rather than scrolling with the rows,
      // so the way back stays reachable in a submenu taller than the card.
      // Only present below the root level, so the root menu is unchanged.
      Column {
        id: menuHeader
        visible: root.submenuDepth > 0
        width: trayMenuLayout.width
        spacing: 0

        Item {
          id: menuBackRow
          width: menuHeader.width
          implicitHeight: Style.space(30)

          Rectangle {
            anchors.fill: parent
            radius: Math.max(2, Style.cornerRadius)
            color: backMouse.containsMouse ? Style.hoverFillFor(root.foreground, root.foreground) : "transparent"
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            width: Style.space(22)
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            // Back points against the reading direction.
            text: Commons.I18n.rightToLeft ? "\u203a" : "\u2039"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Style.space(28)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            text: root.currentTitle
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
          }

          MouseArea {
            id: backMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (root.menuLevelSettling) return
              // Reset before the model swap so the parent level shows from
              // the top (same ordering as the row delegate below).
              trayMenuFlick.contentY = 0
              root.leaveSubmenu()
            }
          }
        }

        Item {
          width: menuHeader.width
          implicitHeight: Style.space(11)

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(10)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: Commons.Color.popups.border
            opacity: 0.45
          }
        }
      }

      Flickable {
        id: trayMenuFlick
        width: trayMenuLayout.width
        height: trayMenuLayout.height - trayMenuPopup.menuHeaderHeight
        contentWidth: width
        contentHeight: trayMenuColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        WheelScroll {
          flickable: trayMenuFlick
          stepHeight: Style.space(30)
        }

        Column {
          id: trayMenuColumn
          width: trayMenuFlick.width
          spacing: 0

          Repeater {
            model: root.currentChildren

            delegate: Item {
              id: menuRow
              required property var modelData
              required property int index

              readonly property string rowText: String(modelData.text || "")
              readonly property string activeTitle: root.activeTrayItem ? String(root.activeTrayItem.title || root.activeTrayItem.id || "") : ""
              // Both only ever describe the root menu; inside a submenu the first
              // rows are real entries and must not be swallowed.
              readonly property bool atRoot: root.submenuDepth === 0
              readonly property bool rootTitleEntry: atRoot && index === 0 && modelData.hasChildren && rowText.toLowerCase() === activeTitle.toLowerCase()
              readonly property bool leadingSeparator: atRoot && modelData.isSeparator && index <= 1
              readonly property bool hiddenRow: rootTitleEntry || leadingSeparator

              visible: !hiddenRow
              width: trayMenuColumn.width
              implicitHeight: hiddenRow ? 0 : (modelData.isSeparator ? Style.space(11) : Style.space(30))
              opacity: modelData.enabled ? 1.0 : 0.45

              Rectangle {
                visible: menuRow.modelData.isSeparator
                anchors.left: parent.left
                anchors.leftMargin: Style.space(10)
                anchors.right: parent.right
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                height: 1
                color: Commons.Color.popups.border
                opacity: 0.45
              }

              Rectangle {
                visible: !menuRow.modelData.isSeparator
                anchors.fill: parent
                radius: Math.max(2, Style.cornerRadius)
                color: rowMouse.containsMouse && menuRow.modelData.enabled ? Style.hoverFillFor(root.foreground, root.foreground) : "transparent"
              }

              Text {
                textFormat: Text.PlainText
                visible: !menuRow.modelData.isSeparator && menuRow.modelData.buttonType !== QsMenuButtonType.None
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                width: Style.space(22)
                horizontalAlignment: Text.AlignHCenter
                text: menuRow.modelData.checkState === Qt.Checked ? "\uf00c" : ""
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              Image {
                id: menuIcon
                visible: !menuRow.modelData.isSeparator && String(menuRow.modelData.icon || "") !== ""
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Style.space(24)
                width: Style.space(16)
                height: Style.space(16)
                fillMode: Image.PreserveAspectFit
                // Decode at physical pixels: IconImage uses the logical size,
                // which leaves PNG icons upscaled and blurry on HiDPI displays.
                sourceSize.width: width * Screen.devicePixelRatio
                sourceSize.height: height * Screen.devicePixelRatio
                source: menuRow.modelData.icon
              }

              Text {
                textFormat: Text.PlainText
                visible: !menuRow.modelData.isSeparator
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: menuIcon.visible ? Style.space(46) : Style.space(28)
                anchors.right: submenuGlyph.left
                anchors.rightMargin: Style.space(8)
                text: menuRow.rowText
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
              }

              Text {
                id: submenuGlyph
                visible: !menuRow.modelData.isSeparator && menuRow.modelData.hasChildren
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: Style.space(10)
                textFormat: Text.PlainText
                text: Commons.I18n.rightToLeft ? "\u2039" : "\u203a"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !menuRow.modelData.isSeparator && menuRow.modelData.enabled
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                  if (root.menuLevelSettling) return
                  if (menuRow.modelData.hasChildren) {
                    // Reset scroll BEFORE swapping the model: the swap destroys
                    // this delegate synchronously and ids stop resolving after.
                    trayMenuFlick.contentY = 0
                    root.enterSubmenu(menuRow.modelData, menuRow.rowText)
                  } else {
                    menuRow.modelData.triggered()
                    root.close()
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  component TrayIcon: TrayImage {
    color: root.foreground
  }

  // The tray section's place in the drawer: the bar parents its widgets here.
  // Empty, it takes no room.
  component SectionArea: Item {
    id: sectionArea
    implicitWidth: childrenRect.width
    implicitHeight: childrenRect.height

    Component.onCompleted: root.sectionHost = sectionArea
    // The bar can tear this area down after the widget itself is gone
    // (a plugin rescan destroys them in its own order), so unregister
    // only while the widget is still there to unregister from.
    Component.onDestruction: if (root && root.sectionHost === sectionArea) root.sectionHost = null
  }

  component TrayItem: Item {
    id: trayItemRoot

    required property var modelData

    visible: modelData.status !== Status.Passive
    implicitWidth: visible ? root.trayItemExtent : 0
    implicitHeight: visible ? root.trayItemExtent : 0

    function displayMenu(mouse) {
      root.openTrayMenu(trayItemRoot.modelData, trayItemRoot, mouse)
    }

    TrayIcon {
      x: Math.round((parent.width - width) / 2)
      y: Math.round((parent.height - height) / 2)
      width: Style.bar.iconSize
      height: Style.bar.iconSize
      icon: trayItemRoot.modelData.icon
    }

    MouseArea {
      id: mouseArea
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (root.bar) root.bar.showTooltip(trayItemRoot, root.trayTooltip(modelData))
      onExited: if (root.bar) root.bar.hideTooltip(trayItemRoot)
      onPressed: function(mouse) {
        if (mouse.button === Qt.RightButton) {
          trayItemRoot.displayMenu(mouse)
          mouse.accepted = true
        }
      }
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) {
          mouse.accepted = true
        } else if (mouse.button === Qt.MiddleButton) {
          trayItemRoot.modelData.secondaryActivate()
        } else if (trayItemRoot.modelData.onlyMenu) {
          trayItemRoot.displayMenu(mouse)
        } else {
          trayItemRoot.modelData.activate()
        }
      }
      // A double-click's second click lands here, not in onClicked.
      onDoubleClicked: function(mouse) {
        if (mouse.button === Qt.LeftButton && TrayModel.activatesOnDoubleClick(trayItemRoot.modelData))
          trayItemRoot.modelData.activate()
      }
      onWheel: function(wheel) {
        trayItemRoot.modelData.scroll(wheel.angleDelta.y, false)
      }
    }

    readonly property bool tooltipHovered: visible && opacity > 0 && mouseArea.containsMouse
  }
}
