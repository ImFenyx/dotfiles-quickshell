import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// Ficha do wallpaper escolhido (clique direito ou Alt+Enter): miniatura, metadados
// completos e acoes de copiar o caminho/abrir a pasta. Vive na camada `overlay` do
// PopupBase, acima do seletor; o cartao pega o foco e o Esc fecha so ele.
FocusScope {
  id: root
  anchors.fill: parent
  visible: item !== null
  focus: item !== null

  property var item: null
  property bool copied: false
  signal closed

  function open(it) {
    item = it;
    copied = false;
    forceActiveFocus();
  }
  function close() {
    item = null;
    closed();
  }
  function fileName() {
    if (!item)
      return "";
    return item.rel.slice(item.rel.lastIndexOf("/") + 1);
  }
  function folderPath() {
    if (!item)
      return "";
    return Wallpapers.rootDir + (item.dir !== "" ? "/" + item.dir : "");
  }
  function copyPath() {
    if (!item)
      return;
    Quickshell.execDetached(["wl-copy", "--", item.path]);
    copied = true;
    copyReset.restart();
  }

  Keys.onEscapePressed: root.close()
  Timer {
    id: copyReset
    interval: 1600
    onTriggered: root.copied = false
  }

  Rectangle {
    anchors.fill: parent
    color: Qt.alpha(Theme.scrim, 0.55)
    // o corpo do picker tem cantos inferiores arredondados; o scrim acompanha
    bottomLeftRadius: Theme.shape.popup
    bottomRightRadius: Theme.shape.popup
    MouseArea {
      anchors.fill: parent
      onClicked: root.close()
    }
  }

  Rectangle {
    id: card
    width: Math.min(440, parent.width - 48)
    height: cardCol.implicitHeight + 2 * Theme.space.lg
    anchors.centerIn: parent
    radius: Theme.shape.lg
    color: Theme.surfaceContainerHigh
    border.width: 1
    border.color: Theme.outlineVariant
    clip: true

    // impede que o clique no cartao chegue no fundo (fecha o modal)
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onClicked: {}
    }

    ColumnLayout {
      id: cardCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Theme.space.lg
      spacing: Theme.space.sm

      RowLayout {
        Layout.fillWidth: true
        UiText {
          Layout.fillWidth: true
          font.pixelSize: Theme.type.body_l
          font.weight: Font.Bold
          text: "Propriedades"
        }
        Item {
          width: 28
          height: 28
          Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            StateLayer { hovered: closeArea.containsMouse; pressed: closeArea.pressed }
            Glyph {
              anchors.centerIn: parent
              font.pixelSize: Theme.icon.s
              text: Icons.close
            }
            MouseArea {
              id: closeArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.close()
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.space.xs
        spacing: Theme.space.md
        ClippingRectangle {
          Layout.preferredWidth: 132
          Layout.preferredHeight: 80
          radius: Theme.shape.sm
          color: Theme.surfaceContainer
          Image {
            anchors.fill: parent
            source: root.item ? root.item.thumb : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 264
            sourceSize.height: 160
          }
        }
        ColumnLayout {
          Layout.fillWidth: true
          spacing: 2
          UiText {
            Layout.fillWidth: true
            font.pixelSize: Theme.type.body_m
            font.weight: Font.Bold
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.fileName()
          }
          UiText {
            color: Theme.fgSurfaceVariant
            font.pixelSize: Theme.type.label_m
            text: root.item && root.item.video ? "Vídeo" : "Imagem"
          }
        }
      }

      MetaRow {
        label: "Resolução"
        value: root.item && root.item.w && root.item.h ? root.item.w + "×" + root.item.h : "—"
      }
      MetaRow {
        label: "Tamanho"
        value: root.item ? Wallpapers.bytesText(root.item.bytes) : "—"
      }
      MetaRow {
        label: "Modificado"
        value: root.item ? Qt.formatDateTime(new Date(root.item.mtime * 1000), "dd/MM/yyyy HH:mm") : "—"
      }
      MetaRow {
        visible: root.item !== null && root.item.video
        label: "Duração"
        value: root.item && root.item.duration !== null ? Wallpapers.durationText(root.item.duration) : "—"
      }
      MetaRow {
        visible: root.item !== null && root.item.video
        label: "Codec"
        value: root.item && root.item.codec ? root.item.codec : "—"
      }
      MetaRow {
        visible: root.item !== null && root.item.video
        label: "FPS"
        value: root.item && root.item.fps !== null ? String(root.item.fps).replace(".", ",") + " fps" : "—"
      }
      MetaRow {
        visible: root.item !== null && root.item.video
        label: "Taxa"
        value: root.item && root.item.bitrate ? (root.item.bitrate / 1e6).toFixed(1).replace(".", ",") + " Mb/s" : "—"
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Theme.space.xs
        Layout.preferredHeight: 34
        radius: Theme.shape.sm
        color: Theme.surfaceContainer
        UiText {
          anchors.fill: parent
          anchors.leftMargin: 10
          anchors.rightMargin: 34
          verticalAlignment: Text.AlignVCenter
          color: Theme.fgSurfaceVariant
          font.pixelSize: Theme.type.label_s
          elide: Text.ElideMiddle
          textFormat: Text.PlainText
          text: root.item ? root.item.path : ""
        }
        Item {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: 30
          height: 30
          Rectangle {
            anchors.fill: parent
            radius: Theme.shape.xs
            color: "transparent"
            StateLayer { hovered: copyIconArea.containsMouse; pressed: copyIconArea.pressed }
            Glyph {
              anchors.centerIn: parent
              font.pixelSize: Theme.icon.xs
              text: Icons.copy
            }
            MouseArea {
              id: copyIconArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.copyPath()
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.space.sm
        spacing: Theme.space.sm
        Item { Layout.fillWidth: true }
        ActionButton {
          glyph: Icons.folder
          label: "Abrir pasta"
          onFired: Quickshell.execDetached(Config.app(["xdg-open", root.folderPath()]))
        }
        ActionButton {
          glyph: Icons.copy
          label: root.copied ? "Copiado" : "Copiar caminho"
          onFired: root.copyPath()
        }
      }
    }
  }

  component MetaRow: RowLayout {
    id: meta
    property string label: ""
    property string value: ""
    Layout.fillWidth: true
    spacing: Theme.space.sm
    UiText {
      Layout.preferredWidth: 92
      color: Theme.fgSurfaceVariant
      font.pixelSize: Theme.type.label_m
      text: meta.label
    }
    UiText {
      Layout.fillWidth: true
      font.pixelSize: Theme.type.label_m
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: meta.value
    }
  }

  component ActionButton: Rectangle {
    id: button
    property string glyph: ""
    property string label: ""
    signal fired
    implicitWidth: buttonRow.implicitWidth + 2 * Theme.space.md
    implicitHeight: 34
    radius: height / 2
    color: Theme.surfaceContainer
    StateLayer {
      hovered: buttonArea.containsMouse
      pressed: buttonArea.pressed
    }
    RowLayout {
      id: buttonRow
      anchors.centerIn: parent
      spacing: 6
      Glyph {
        font.pixelSize: Theme.icon.xs
        text: button.glyph
      }
      UiText {
        font.pixelSize: Theme.type.label_m
        text: button.label
      }
    }
    MouseArea {
      id: buttonArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: button.fired()
    }
  }
}
