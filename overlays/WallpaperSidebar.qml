import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// Opcoes do navegador de wallpapers. Duas secoes: "Filtros" (tipo e resolucao)
// aberta, "Aparência" (tela/ajuste/transicao/duracao/automático/video) fechada.
// Fica num Flickable com a altura da coluna da grade; o painel nao cresce.
Item {
  id: side
  property var popup: null
  property real sideP: 1
  readonly property real openP: Math.max(0, Math.min(1, sideP))
  property bool filtersOpen: true
  property bool appearanceOpen: false
  property bool showAllRes: false
  property bool badResolution: false

  readonly property var fits: [{ v: "crop", l: "Preencher" }, { v: "fit", l: "Caber" }, { v: "no", l: "Original" }]
  readonly property var transitions: [{ v: "center", l: "Círculo" }, { v: "fade", l: "Fade" }, { v: "wave", l: "Onda" }, { v: "wipe", l: "Varrer" }, { v: "random", l: "Aleatória" }, { v: "none", l: "Nenhuma" }]
  readonly property var durations: [0.5, 1.2, 2, 3]
  readonly property var slides: [0, 1, 5, 15, 30, 60]
  readonly property var kinds: [{ v: "all", l: "Tudo" }, { v: "image", l: "Imagem" }, { v: "video", l: "Vídeo" }]

  // Top 4 + selecionadas: o "Ver mais" nunca esconde um filtro ativo.
  readonly property var resShown: {
    const all = Wallpapers.resolutionOptions;
    if (side.showAllRes)
      return all;
    const shown = all.slice(0, 4);
    for (let i = 4; i < all.length; i++)
      if (Wallpapers.resolutions.indexOf(all[i].key) >= 0)
        shown.push(all[i]);
    return shown;
  }
  readonly property int resHidden: Wallpapers.resolutionOptions.length - resShown.length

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

      SectionHeader {
        title: "Filtros"
        open: side.filtersOpen
        onToggled: side.filtersOpen = !side.filtersOpen
      }

      ColumnLayout {
        visible: side.filtersOpen
        Layout.fillWidth: true
        spacing: Theme.space.xs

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
          Layout.leftMargin: Theme.space.xs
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
            model: side.resShown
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
          Chip {
            visible: side.showAllRes || side.resHidden > 0
            label: side.showAllRes ? "Ver menos" : "Ver mais (" + side.resHidden + ")"
            onPicked: side.showAllRes = !side.showAllRes
          }
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.topMargin: Theme.space.xs
          spacing: Theme.space.xs

          Rectangle {
            Layout.preferredWidth: 74
            Layout.preferredHeight: 32
            radius: Theme.shape.sm
            color: Theme.surfaceContainer
            border.width: 1
            border.color: side.badResolution ? Theme.error : (resW.activeFocus ? Theme.primary : Theme.surfaceContainerHighest)
            TextInput {
              id: resW
              anchors.fill: parent
              anchors.leftMargin: 8
              anchors.rightMargin: 8
              horizontalAlignment: TextInput.AlignHCenter
              verticalAlignment: TextInput.AlignVCenter
              color: Theme.fgSurface
              font.family: Theme.uiFont
              font.pixelSize: Theme.type.label_m
              selectByMouse: true
              validator: IntValidator { bottom: 1; top: 16384 }
              onTextChanged: side.badResolution = false
              Keys.onReturnPressed: resH.forceActiveFocus()
              Keys.onEnterPressed: resH.forceActiveFocus()
              UiText {
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                visible: resW.text === ""
                color: Theme.outline
                font.pixelSize: Theme.type.label_m
                text: "1366"
              }
            }
          }
          UiText {
            color: Theme.fgSurfaceVariant
            font.pixelSize: Theme.type.label_l
            text: "×"
          }
          Rectangle {
            Layout.preferredWidth: 74
            Layout.preferredHeight: 32
            radius: Theme.shape.sm
            color: Theme.surfaceContainer
            border.width: 1
            border.color: side.badResolution ? Theme.error : (resH.activeFocus ? Theme.primary : Theme.surfaceContainerHighest)
            TextInput {
              id: resH
              anchors.fill: parent
              anchors.leftMargin: 8
              anchors.rightMargin: 8
              horizontalAlignment: TextInput.AlignHCenter
              verticalAlignment: TextInput.AlignVCenter
              color: Theme.fgSurface
              font.family: Theme.uiFont
              font.pixelSize: Theme.type.label_m
              selectByMouse: true
              validator: IntValidator { bottom: 1; top: 16384 }
              onTextChanged: side.badResolution = false
              Keys.onReturnPressed: side.commitResolution()
              Keys.onEnterPressed: side.commitResolution()
              UiText {
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                visible: resH.text === ""
                color: Theme.outline
                font.pixelSize: Theme.type.label_m
                text: "768"
              }
            }
          }
          Item {
            Layout.fillWidth: true
          }
          Rectangle {
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            radius: height / 2
            color: Theme.primary
            StateLayer {
              hovered: addArea.containsMouse
              pressed: addArea.pressed
              tint: Theme.fgPrimary
            }
            Glyph {
              anchors.centerIn: parent
              color: Theme.fgPrimary
              font.pixelSize: Theme.icon.xs
              text: Icons.plus
            }
            MouseArea {
              id: addArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: side.commitResolution()
            }
          }
        }
        UiText {
          Layout.fillWidth: true
          Layout.leftMargin: Theme.space.xs
          visible: side.badResolution
          color: Theme.error
          font.pixelSize: Theme.type.label_s
          text: "Largura e altura entre 1 e 16384."
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Theme.space.xs
        Layout.bottomMargin: Theme.space.xs
        Layout.preferredHeight: 1
        color: Theme.outlineVariant
      }

      SectionHeader {
        title: "Aparência"
        open: side.appearanceOpen
        onToggled: side.appearanceOpen = !side.appearanceOpen
      }

      ColumnLayout {
        visible: side.appearanceOpen
        Layout.fillWidth: true
        spacing: Theme.space.xs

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
          slideAccent: true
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
          title: "Automático"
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
          Layout.leftMargin: Theme.space.xs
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
    const w = Number(resW.text);
    const h = Number(resH.text);
    if (resW.text === "" || resH.text === "" || !Number.isInteger(w) || !Number.isInteger(h)
        || w < 1 || h < 1 || w > 16384 || h > 16384) {
      side.badResolution = true;
      return;
    }
    if (!Wallpapers.addResolution(w + "x" + h)) {
      side.badResolution = true;
      return;
    }
    resW.text = "";
    resH.text = "";
    side.badResolution = false;
    resW.forceActiveFocus();
    if (side.popup)
      side.popup.resetView();
  }

  component SectionHeader: Item {
    id: sec
    property string title: ""
    property bool open: true
    signal toggled
    Layout.fillWidth: true
    implicitHeight: 32

    Rectangle {
      anchors.fill: parent
      radius: Theme.shape.sm
      color: "transparent"
      StateLayer {
        hovered: secArea.containsMouse
        pressed: secArea.pressed
      }
    }
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Theme.space.xs
      anchors.rightMargin: Theme.space.xs
      spacing: Theme.space.xs
      UiText {
        Layout.fillWidth: true
        color: Theme.fgSurfaceVariant
        font.pixelSize: Theme.type.label_m
        font.weight: Font.Bold
        text: sec.title
      }
      Glyph {
        color: Theme.fgSurfaceVariant
        font.pixelSize: Theme.icon.xs
        text: sec.open ? Icons.chevronUp : Icons.chevronDown
      }
    }
    MouseArea {
      id: secArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: sec.toggled()
    }
  }
}
