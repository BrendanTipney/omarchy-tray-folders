import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "FolderModel.js" as FolderModel

// The manage popup's part about folders: which folder each bar widget in the
// tray is in, and the folders themselves with their icons.
Column {
  id: root

  required property Item tray

  spacing: Style.space(6)

  component Heading: Text {
    width: root.width
    topPadding: Style.space(6)
    textFormat: Text.PlainText
    color: root.tray.foreground
    font.family: root.tray.fontFamily
    font.pixelSize: Style.font.bodySmall
    font.bold: true
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.tray.foreground
    font.family: root.tray.fontFamily
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideRight
  }

  component SmallButton: Button {
    foreground: root.tray.foreground
    horizontalPadding: 8
    verticalPadding: 3
    iconSize: Style.font.bodySmall
    fontSize: Style.font.bodySmall
  }

  Heading {
    visible: root.tray.sectionIds.length > 0
    text: root.tray.strings.t("widgets.title")
  }

  Repeater {
    model: root.tray.sectionIds

    Column {
      id: widgetRow
      required property string modelData
      width: root.width
      spacing: Style.space(3)

      Item {
        width: parent.width
        height: 28

        Label {
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: parent.left
          anchors.right: badge.left
          anchors.rightMargin: Style.space(8)
          text: FolderModel.widgetLabel(widgetRow.modelData)
        }
        FolderBadge {
          id: badge
          tray: root.tray
          itemKey: "widget:" + widgetRow.modelData
          anchors.verticalCenter: parent.verticalCenter
          anchors.right: parent.right
        }
      }

      FolderPicker {
        tray: root.tray
        itemKey: "widget:" + widgetRow.modelData
        width: parent.width
      }
    }
  }

  Item {
    width: root.width
    height: 32

    Heading {
      anchors.verticalCenter: parent.verticalCenter
      topPadding: 0
      text: root.tray.strings.t("folders.title")
    }
    SmallButton {
      anchors.verticalCenter: parent.verticalCenter
      anchors.right: parent.right
      iconText: "󰉗"
      text: root.tray.strings.t("folders.new")
      onClicked: {
        var next = FolderModel.add(root.tray.folders)
        root.tray.saveFolders(next)
        root.tray.editingFolderId = next[next.length - 1].id
      }
    }
  }

  Label {
    visible: root.tray.folders.length === 0
    width: root.width
    wrapMode: Text.WordWrap
    opacity: 0.7
    text: root.tray.strings.t("folders.none")
  }

  Repeater {
    model: root.tray.folders

    Column {
      id: folderRow
      required property var modelData
      readonly property bool editing: root.tray.editingFolderId === modelData.id
      width: root.width
      spacing: Style.space(3)

      Item {
        width: parent.width
        height: 28

        Button {
          id: iconButton
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: parent.left
          iconText: FolderModel.glyph(folderRow.modelData.icon)
          foreground: root.tray.foreground
          bordered: true
          selected: folderRow.editing
          horizontalPadding: 8
          verticalPadding: 3
          iconSize: Style.font.body
          onClicked: root.tray.editingFolderId = folderRow.editing ? "" : folderRow.modelData.id
        }
        Label {
          visible: !folderRow.editing
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: iconButton.right
          anchors.leftMargin: Style.space(8)
          anchors.right: count.left
          anchors.rightMargin: Style.space(8)
          text: root.tray.folderName(folderRow.modelData) + "  󰏫"

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.tray.editingFolderId = folderRow.modelData.id
          }
        }
        TextField {
          id: nameField
          visible: folderRow.editing
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: iconButton.right
          anchors.leftMargin: Style.space(8)
          anchors.right: count.left
          anchors.rightMargin: Style.space(8)
          foreground: root.tray.foreground
          font.pixelSize: Style.font.bodySmall
          verticalPadding: 3
          maximumLength: 40
          text: folderRow.modelData.name || ""
          placeholderText: root.tray.strings.t("icon." + folderRow.modelData.icon)
          onTextEdited: root.tray.nameDraft = { id: folderRow.modelData.id, text: text }
          onAccepted: root.tray.editingFolderId = ""
          Keys.onEscapePressed: {
            root.tray.nameDraft = null
            root.tray.editingFolderId = ""
          }
          Component.onCompleted: if (visible) forceActiveFocus()
          onVisibleChanged: if (visible) forceActiveFocus()
        }
        Label {
          id: count
          anchors.verticalCenter: parent.verticalCenter
          anchors.right: deleteButton.left
          anchors.rightMargin: Style.space(6)
          opacity: 0.6
          text: root.tray.strings.tn("folders.count", folderRow.modelData.items.length).arg(Commons.I18n.formatNumber(folderRow.modelData.items.length))
        }
        SmallButton {
          id: deleteButton
          anchors.verticalCenter: parent.verticalCenter
          anchors.right: parent.right
          text: root.tray.strings.t("folders.delete")
          onClicked: root.tray.saveFolders(FolderModel.remove(root.tray.folders, folderRow.modelData.id))
        }
      }

      Flow {
        visible: folderRow.editing
        width: parent.width
        spacing: Style.space(2)

        Repeater {
          model: folderRow.editing ? FolderModel.icons : []

          Button {
            required property var modelData
            iconText: modelData.glyph
            tooltipText: root.tray.strings.t("icon." + modelData.id)
            foreground: root.tray.foreground
            selected: folderRow.modelData.icon === modelData.id
            horizontalPadding: 8
            verticalPadding: 5
            iconSize: Style.font.icon
            onClicked: root.tray.saveFolders(FolderModel.setIcon(root.tray.folders, folderRow.modelData.id, modelData.id))
          }
        }
      }
    }
  }

  SmallButton {
    visible: root.tray.folders.length > 0
    iconText: root.tray.folderLabels ? "󰄱" : "󰄲"
    text: root.tray.strings.t("folders.minimal")
    onClicked: root.tray.saveSettings({ folderLabels: !root.tray.folderLabels })
  }
}
