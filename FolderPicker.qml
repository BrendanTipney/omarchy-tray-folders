import QtQuick
import qs.Commons
import qs.Ui
import "FolderModel.js" as FolderModel

// The folders an icon can go in, under its row in the manage popup.
Flow {
  id: root

  required property Item tray
  required property string itemKey
  readonly property string folderId: FolderModel.folderIdOf(tray.folders, itemKey)

  visible: tray.assigningKey === itemKey
  spacing: Style.space(4)

  Repeater {
    model: root.visible ? [{ id: "", icon: "", items: [] }].concat(root.tray.folders) : []

    Button {
      required property var modelData
      iconText: modelData.id ? FolderModel.glyph(modelData.icon) : ""
      text: modelData.id ? root.tray.folderName(modelData) : root.tray.strings.t("folder.remove")
      foreground: root.tray.foreground
      bordered: true
      selected: root.folderId === modelData.id
      horizontalPadding: 8
      verticalPadding: 3
      iconSize: Style.font.bodySmall
      fontSize: Style.font.bodySmall
      onClicked: root.tray.assignFolder(root.itemKey, modelData.id)
    }
  }
}
