import QtQuick
import qs.Commons
import qs.Ui
import "FolderModel.js" as FolderModel

// Which folder an icon is in. Pressed, it shows the folders to pick from
// (FolderPicker), or makes the first one.
Button {
  id: root

  required property Item tray
  required property string itemKey
  readonly property string folderId: FolderModel.folderIdOf(tray.folders, itemKey)
  readonly property var folder: tray.folders.find(entry => entry.id === folderId) || null

  iconText: folder ? FolderModel.glyph(folder.icon) : "󰉖"
  foreground: tray.foreground
  selected: tray.assigningKey === itemKey
  opacity: folder || selected ? 1 : 0.6
  horizontalPadding: 8
  verticalPadding: 3
  iconSize: Style.font.body
  onClicked: {
    if (tray.folders.length === 0) tray.saveFolders(FolderModel.assign(FolderModel.add([]), itemKey, "folder-1"))
    else tray.assigningKey = selected ? "" : itemKey
  }
}
