import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import qs.components

// Celula da grade do navegador de wallpapers: arquivo (imagem/video), pasta (mosaico
// 2x2 + contagem) ou voltar (so a seta). O nome fica em 2 linhas sobre um degrade;
// o nome completo/resolucao/tamanho aparecem na faixa do rodape do seletor.
Item {
  id: cell
  property var entry: null
  property bool selected: false
  property bool isCurrent: false
  property bool showDir: false
  signal activated(var entry)
  signal showProperties(var entry)
  signal hoverChanged(var entry)

  readonly property bool valid: entry !== null && entry !== undefined
  readonly property bool isBack: cell.valid && entry.t === "back"
  readonly property bool isFolder: cell.valid && entry.t === "folder"
  readonly property bool isFile: cell.valid && entry.t === "file"

  Rectangle {
    anchors.fill: parent
    anchors.margins: 4
    radius: Theme.shape.md
    color: Theme.surfaceContainer
    border.width: 2
    border.color: cell.selected ? Theme.primary : (cellArea.containsMouse ? Theme.surfaceContainerHighest : "transparent")
    StateLayer {
      hovered: cellArea.containsMouse
      pressed: cellArea.pressed
      tint: Theme.fgSurface
    }

    ClippingRectangle {
      anchors.fill: parent
      anchors.margins: 3
      radius: Theme.shape.sm
      color: cell.isBack ? Theme.surfaceContainerHigh : "transparent"

      // ---- pasta: mosaico 2x2 ----
      Item {
        anchors.fill: parent
        visible: cell.isFolder
        Rectangle {
          anchors.fill: parent
          color: Theme.surfaceContainerHigh
        }
        Repeater {
          model: 4
          Image {
            required property int index
            x: (index % 2) * width
            y: Math.floor(index / 2) * height
            width: parent.width / 2
            height: parent.height / 2
            source: cell.isFolder && entry.mosaic[index] !== undefined ? entry.mosaic[index] : ""
            visible: source !== ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 160
            sourceSize.height: 90
            cache: true
          }
        }
        Rectangle {
          anchors.fill: parent
          color: Qt.alpha(Theme.scrim, 0.25)
        }
        Rectangle {
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.margins: 8
          width: 26
          height: 26
          radius: height / 2
          color: Qt.alpha(Theme.surface, 0.9)
          Glyph {
            anchors.centerIn: parent
            font.pixelSize: Theme.icon.s
            text: Icons.folder
          }
        }
        Rectangle {
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: 8
          height: 20
          width: countText.implicitWidth + 14
          radius: height / 2
          color: Qt.alpha(Theme.surface, 0.9)
          UiText {
            id: countText
            anchors.centerIn: parent
            color: Theme.fgSurfaceVariant
            font.pixelSize: Theme.type.label_s
            text: cell.valid && cell.isFolder ? (entry.count > 99 ? "99+" : String(entry.count)) : ""
          }
        }
      }

      // ---- arquivo ----
      Image {
        anchors.fill: parent
        visible: cell.isFile
        source: cell.isFile ? entry.item.thumb : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 320
        sourceSize.height: 180
        cache: true
      }

      // ---- voltar ----
      Glyph {
        anchors.centerIn: parent
        visible: cell.isBack
        font.pixelSize: Theme.icon.xl
        text: Icons.arrowLeft
      }

      // selo de video
      Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 8
        width: 22
        height: 20
        radius: height / 2
        visible: cell.isFile && entry.item.video
        color: Qt.alpha(Theme.surface, 0.9)
        Glyph {
          anchors.centerIn: parent
          font.pixelSize: Theme.icon.xs
          text: Icons.play
        }
      }
      // o que esta aplicado
      Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 8
        width: 20
        height: 20
        radius: height / 2
        visible: cell.isCurrent
        color: Theme.primary
        Glyph {
          anchors.centerIn: parent
          color: Theme.fgPrimary
          font.pixelSize: Theme.icon.xs
          text: Icons.check
        }
      }

      // nome em 2 linhas, legivel sobre qualquer imagem
      Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 46
        visible: !cell.isBack
        gradient: Gradient {
          GradientStop { position: 0; color: Qt.alpha(Theme.scrim, 0) }
          GradientStop { position: 1; color: Qt.alpha(Theme.scrim, 0.85) }
        }
      }
      UiText {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.bottomMargin: 6
        visible: !cell.isBack && !cell.showDir
        color: Theme.fgSurface
        font.pixelSize: Theme.type.label_s
        font.weight: Font.Medium
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        lineHeight: 0.95
        textFormat: Text.PlainText
        text: cell.isFolder ? entry.name : (cell.isFile ? entry.item.name : "")
      }
      // modo Tudo: nome em 1 linha e a pasta relativa na 2a
      Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.bottomMargin: 6
        spacing: 0
        visible: !cell.isBack && cell.showDir
        UiText {
          width: parent.width
          color: Theme.fgSurface
          font.pixelSize: Theme.type.label_s
          font.weight: Font.Medium
          wrapMode: Text.NoWrap
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: cell.isFile ? entry.item.name : ""
        }
        UiText {
          width: parent.width
          visible: cell.isFile && entry.item.dir !== ""
          color: Theme.fgSurfaceVariant
          font.pixelSize: Theme.type.label_s
          wrapMode: Text.NoWrap
          elide: Text.ElideMiddle
          textFormat: Text.PlainText
          text: cell.isFile ? entry.item.dir : ""
        }
      }
    }
  }

  MouseArea {
    id: cellArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onEntered: cell.hoverChanged(cell.entry)
    onExited: cell.hoverChanged(null)
    onClicked: mouse => {
      if (mouse.button === Qt.RightButton)
        cell.showProperties(cell.entry);
      else
        cell.activated(cell.entry);
    }
  }
}
