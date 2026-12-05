import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// Opcoes do navegador de wallpapers: tipo, resolucao (chips dinamicos + campo LxA),
// tela/ajuste/transicao/duracao/troca automatica e o bloco de video. Fica num
// Flickable com a altura da coluna da grade (o painel nao cresce com os chips).
Item {
  id: side
  property var popup: null
  property real sideP: 1
  readonly property real openP: Math.max(0, Math.min(1, sideP))

  readonly property var fits: [{ v: "crop", l: "Preencher" }, { v: "fit", l: "Caber" }, { v: "no", l: "Original" }]
  readonly property var transitions: [{ v: "center", l: "Círculo" }, { v: "fade", l: "Fade" }, { v: "wave", l: "Onda" }, { v: "wipe", l: "Varrer" }, { v: "random", l: "Aleatória" }, { v: "none", l: "Nenhuma" }]
  readonly property var durations: [0.5, 1.2, 2, 3]
  readonly property var slides: [0, 1, 5, 15, 30, 60]
  readonly property var kinds: [{ v: "all", l: "Tudo" }, { v: "image", l: "Imagem" }, { v: "video", l: "Vídeo" }]
  property bool badResolution: false

  // Largura fixa: a sidebar nao reflui os chips enquanto o container fecha; o
  // conteudo sai deslizando/fazendo fade para a direita, clipado pelo painel.
  Flickable {
    id: flick
    width: 330
    height: parent.height
    x: (1 - side.openP) * 10
    scale: 0.97 + 0.03 * side.openP
    opacity: Math.max(0, Math.min(1, (side.openP - 0.2) / 0.8))
    transformOrigin: Item.Right
    contentWidth: width
    contentHeight: col.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick

    ColumnLayout {
      id: col
      width: flick.width
      spacing: Theme.space.xs

      UiText {
        color: Theme.fgSurfaceVariant
        font.pixelSize: Theme.type.label_m
        font.weight: Font.Bold
        text: "Opções"
      }

      OptionRow {
        title: "Tipo"
        titleWidth: 84
        slideAccent: true
        labels: side.kinds.map(k => k.l)
        current: side.kinds.findIndex(k => k.v === Wallpapers.kind)
        onPicked: i => {
          Wallpapers.kind = side.kinds[i].v;
          if (side.popup)
            side.popup.resetView();
        }
      }

      UiText {
        Layout.topMargin: Theme.space.xs
        color: Theme.fgSurfaceVariant
        font.pixelSize: Theme.type.label_m
        text: "Resolução"
      }
      Flow {
        Layout.fillWidth: true
        spacing: Theme.space.xs
        Chip {
          label: "Todas"
          on: Wallpapers.resolutions.length === 0
          onPicked: {
            Wallpapers.clearResolutions();
            if (side.popup)
              side.popup.resetView();
          }
        }
        Repeater {
          model: Wallpapers.resolutionOptions
          Chip {
            required property var modelData
            label: modelData.w + "×" + modelData.h + " (" + modelData.count + ")"
            on: Wallpapers.resolutions.indexOf(modelData.key) >= 0
            onPicked: {
              Wallpapers.toggleResolution(modelData.key);
              if (side.popup)
                side.popup.resetView();
            }
          }
        }
      }
      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        Layout.topMargin: Theme.space.xs
        radius: Theme.shape.sm
        color: Theme.surfaceContainer
        border.width: 1
        border.color: side.badResolution ? Theme.error : (resField.activeFocus ? Theme.primary : Theme.surfaceContainerHighest)
        TextInput {
          id: resField
          anchors.fill: parent
          anchors.leftMargin: 10
          anchors.rightMargin: 10
          verticalAlignment: TextInput.AlignVCenter
          color: Theme.fgSurface
          font.family: Theme.uiFont
          font.pixelSize: Theme.type.label_m
          selectByMouse: true
          onTextChanged: side.badResolution = false
          Keys.onReturnPressed: side.commitResolution()
          Keys.onEnterPressed: side.commitResolution()
          UiText {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: resField.text === ""
            color: Theme.outline
            font.pixelSize: Theme.type.label_m
            text: "1366x768"
          }
        }
      }
      UiText {
        Layout.fillWidth: true
        visible: side.badResolution
        color: Theme.error
        font.pixelSize: Theme.type.label_s
        text: "Use largura x altura, ex.: 1366x768"
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Theme.space.sm
        Layout.preferredHeight: 1
        color: Theme.outlineVariant
      }

      OptionRow {
        visible: Quickshell.screens.length > 1
        title: "Tela"
        titleWidth: 84
        labels: ["Todas"].concat(Quickshell.screens.map(sc => sc.name))
        current: !side.popup || side.popup.target === "" ? 0 : 1 + Quickshell.screens.findIndex(sc => sc.name === side.popup.target)
        onPicked: i => {
          if (!side.popup)
            return;
          side.popup.target = i === 0 ? "" : Quickshell.screens[i - 1].name;
          side.popup.selectShown();
        }
      }
      OptionRow {
        title: "Ajuste"
        titleWidth: 84
        labels: side.fits.map(f => f.l)
        current: side.fits.findIndex(f => f.v === ShellState.wallResize)
        onPicked: i => ShellState.wallResize = side.fits[i].v
      }
      OptionRow {
        title: "Transição"
        titleWidth: 84
        labels: side.transitions.map(t => t.l)
        current: side.transitions.findIndex(t => t.v === ShellState.wallTransition)
        onPicked: i => ShellState.wallTransition = side.transitions[i].v
      }
      OptionRow {
        visible: ShellState.wallTransition !== "none"
        title: "Duração"
        titleWidth: 84
        slideAccent: true
        labels: side.durations.map(d => String(d).replace(".", ",") + " s")
        current: side.durations.indexOf(ShellState.wallDuration)
        onPicked: i => ShellState.wallDuration = side.durations[i]
      }
      OptionRow {
        title: "Trocar sozinho"
        titleWidth: 84
        labels: side.slides.map(m => m === 0 ? "Não" : m + " min")
        current: side.slides.indexOf(ShellState.wallSlideshow)
        onPicked: i => ShellState.wallSlideshow = side.slides[i]
      }
      UiText {
        Layout.fillWidth: true
        Layout.leftMargin: Theme.space.xs
        visible: ShellState.wallSlideshow > 0
        wrapMode: Text.Wrap
        color: Theme.fgSurfaceVariant
        font.pixelSize: Theme.type.label_m
        text: Wallpapers.video !== "" ? "Parada enquanto toca vídeo" : "Imagem aleatória em cada tela"
      }
      MenuRow {
        popup: side.popup
        icon: Icons.shuffle
        label: !side.popup || side.popup.target === "" ? "Aleatório agora" : "Aleatório agora em " + side.popup.target
        onFired: Wallpapers.random(side.popup ? side.popup.target : "")
      }

      UiText {
        visible: Wallpapers.video !== ""
        Layout.topMargin: Theme.space.sm
        color: Theme.fgSurfaceVariant
        font.pixelSize: Theme.type.label_m
        font.weight: Font.Bold
        text: "Vídeo"
      }
      MenuRow {
        visible: Wallpapers.video !== ""
        popup: side.popup
        keepOpen: true
        checkable: true
        checked: Wallpapers.pauseOnBattery
        icon: Icons.pause
        label: "Pausar na bateria" + (Wallpapers.paused ? " (pausado agora)" : "")
        onFired: Wallpapers.togglePauseOnBattery()
      }
      MenuRow {
        visible: Wallpapers.video !== ""
        popup: side.popup
        keepOpen: true
        checkable: true
        checked: Wallpapers.audio
        icon: Wallpapers.audio ? Icons.volumeDefault : Icons.volumeMuted
        label: "Som do vídeo"
        onFired: Wallpapers.toggleAudio()
      }
    }
  }

  Item {
    visible: flick.contentHeight > flick.height
    opacity: Math.max(0, Math.min(1, (side.openP - 0.2) / 0.8))
    anchors.top: parent.top
    anchors.right: parent.right
    width: 4
    height: parent.height
    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: Theme.surfaceContainer
    }
    Rectangle {
      width: parent.width
      y: flick.visibleArea.yPosition * parent.height
      height: Math.max(24, flick.visibleArea.heightRatio * parent.height)
      radius: height / 2
      color: Theme.surfaceContainerHighest
    }
  }

  function commitResolution() {
    if (Wallpapers.addResolution(resField.text)) {
      resField.text = "";
      side.badResolution = false;
      if (side.popup)
        side.popup.resetView();
    } else {
      side.badResolution = true;
    }
  }
}
