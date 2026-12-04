import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.components
import qs.services

// Seletor de wallpaper (SUPER+CTRL+W): desce da barra com a grade de miniaturas
// de Config.wallpaperDir (imagens e videos, estes com selo ▶) e as opcoes a direita
// (services/Wallpapers): tela (todas ou uma), ajuste, transicao, duracao, troca
// automatica e, com video tocando, pausar na bateria e som. Busca pelo nome, setas
// navegam, Enter/clique aplica e fecha (a transicao do awww aparece logo depois), Esc
// sai. O que esta na tela escolhida fica marcado e ja vem selecionado.
PopupBase {
  id: root
  layerName: "wallpaper"

  panelWidth: 1080
  padTop: Theme.space.lg
  padBottom: Theme.space.lg
  padX: Theme.space.lg
  spacing: 10
  backdropFocus: false     // o foco e do campo de busca

  readonly property int cols: 4
  property int sel: 0
  property string target: ""   // tela ("" = todas); fica entre aberturas
  readonly property var shown: Wallpapers.shownOn(target)

  // opcoes: valor salvo (ShellState) <-> chip
  readonly property var fits: [{ v: "crop", l: "Preencher" }, { v: "fit", l: "Caber" }, { v: "no", l: "Original" }]
  readonly property var transitions: [{ v: "center", l: "Círculo" }, { v: "fade", l: "Fade" }, { v: "wave", l: "Onda" }, { v: "wipe", l: "Varrer" }, { v: "random", l: "Aleatória" }, { v: "none", l: "Nenhuma" }]
  readonly property var durations: [0.5, 1.2, 2, 3]
  readonly property var slides: [0, 1, 5, 15, 30, 60]

  readonly property var results: {
    const q = search.text.trim().toLowerCase();
    return q === "" ? Wallpapers.items : Wallpapers.items.filter(it => it.name.toLowerCase().includes(q));
  }

  function toggle() {
    if (open) {
      close();
      return;
    }
    search.text = "";
    Wallpapers.refresh();
    if (target !== "" && Quickshell.screens.every(sc => sc.name !== target))
      target = "";
    sel = Math.max(0, results.findIndex(it => shown.indexOf(it.path) >= 0));
    open = true;
    // o modelo so enche com a janela visivel: rola ate o atual no proximo ciclo
    Qt.callLater(() => grid.positionViewAtIndex(root.sel, GridView.Contain));
  }
  function apply(it) {
    close();
    Wallpapers.apply(it, target);
  }
  function move(d) {
    if (results.length === 0)
      return;
    sel = Math.max(0, Math.min(results.length - 1, sel + d));
    grid.positionViewAtIndex(sel, GridView.Contain);
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Theme.space.xl

    ColumnLayout {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignTop
      spacing: 10

        // cabecalho: titulo + quantidade + busca
        RowLayout {
          Layout.fillWidth: true
          spacing: 10
          Glyph {
            font.pixelSize: Theme.icon.m
            text: Icons.image
          }
          UiText {
            font.pixelSize: Theme.type.body_l
            font.weight: Font.Bold
            text: "Wallpapers"
          }
          UiText {
            color: Theme.fgSurfaceVariant
            font.pixelSize: Theme.type.body_m
            text: Wallpapers.items.length > 0 ? String(Wallpapers.items.length) : ""
          }
          Item {
            Layout.fillWidth: true
          }
          Rectangle {
            Layout.preferredWidth: 240
            Layout.preferredHeight: 32
            radius: height / 2
            color: Theme.surfaceContainer
            border.width: 1
            border.color: search.activeFocus ? Theme.primary : Theme.surfaceContainerHighest
            Glyph {
              anchors.left: parent.left
              anchors.leftMargin: 12
              anchors.verticalCenter: parent.verticalCenter
              font.pixelSize: Theme.icon.s
              text: Icons.search
            }
            TextInput {
              id: search
              anchors.fill: parent
              anchors.leftMargin: 34
              anchors.rightMargin: 12
              verticalAlignment: TextInput.AlignVCenter
              color: Theme.fgSurface
              font.family: Theme.uiFont
              font.pixelSize: Theme.type.body_m
              focus: root.open
              onTextChanged: root.sel = 0
              Keys.onEscapePressed: root.close()
              Keys.onPressed: event => {
                if (event.key === Qt.Key_Left)
                  root.move(-1);
                else if (event.key === Qt.Key_Right)
                  root.move(1);
                else if (event.key === Qt.Key_Up)
                  root.move(-root.cols);
                else if (event.key === Qt.Key_Down)
                  root.move(root.cols);
                else if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
                  if (root.results.length > 0)
                    root.apply(root.results[Math.min(root.sel, root.results.length - 1)]);
                } else
                  return;
                event.accepted = true;
              }
              UiText {
                anchors.fill: parent
                visible: search.text === ""
                verticalAlignment: Text.AlignVCenter
                color: Theme.outline
                font.pixelSize: Theme.type.body_m
                text: "Buscar"
              }
            }
          }
        }

        // grade (3 linhas visiveis) + scrollbar fina
        Item {
          Layout.fillWidth: true
          Layout.preferredHeight: grid.cellHeight * 3

          GridView {
            id: grid
            anchors.fill: parent
            clip: true
            cellWidth: width / root.cols
            cellHeight: Math.round(cellWidth * 0.6)
            boundsBehavior: Flickable.StopAtBounds
            // fechado (fim da animacao de saida), os delegates saem
            model: ScriptModel {
              values: root.visible ? root.results : []
            }
            delegate: Item {
              id: cell
              required property var modelData
              required property int index
              readonly property bool selected: root.sel === index
              readonly property bool isCurrent: root.shown.indexOf(modelData.path) >= 0

              width: GridView.view.cellWidth
              height: GridView.view.cellHeight

              Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: Theme.shape.md
                color: Theme.surfaceContainer
                border.width: 2
                border.color: cell.selected ? Theme.primary : (cellArea.containsMouse ? Theme.surfaceContainerHighest : "transparent")

                ClippingRectangle {
                  anchors.fill: parent
                  anchors.margins: 3
                  radius: Theme.shape.sm
                  color: "transparent"
                  Image {
                    anchors.fill: parent
                    source: cell.modelData.thumb
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 320
                    sourceSize.height: 180
                  }
                  // nome: so na selecionada / com o mouse
                  Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 22
                    visible: cell.selected || cellArea.containsMouse
                    color: Theme.surface
                    opacity: 0.85
                    UiText {
                      anchors.fill: parent
                      anchors.leftMargin: 8
                      anchors.rightMargin: 8
                      verticalAlignment: Text.AlignVCenter
                      font.pixelSize: Theme.type.label_s
                      elide: Text.ElideMiddle
                      textFormat: Text.PlainText
                      text: cell.modelData.name
                    }
                  }
                }
                // video (gslapper/mpvpaper)
                Rectangle {
                  anchors.top: parent.top
                  anchors.left: parent.left
                  anchors.margins: 8
                  width: 22
                  height: 20
                  radius: height / 2
                  visible: cell.modelData.video
                  color: Theme.surface
                  opacity: 0.85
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
              }
              MouseArea {
                id: cellArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.sel = cell.index
                onClicked: root.apply(cell.modelData)
              }
            }
          }

          Item {
            visible: grid.contentHeight > grid.height
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.rightMargin: -8
            width: 4
            height: parent.height
            Rectangle {
              anchors.fill: parent
              radius: height / 2
              color: Theme.surfaceContainer
            }
            Rectangle {
              width: parent.width
              y: grid.visibleArea.yPosition * parent.height
              height: Math.max(24, grid.visibleArea.heightRatio * parent.height)
              radius: height / 2
              color: Theme.surfaceContainerHighest
            }
          }

          UiText {
            anchors.centerIn: parent
            visible: root.results.length === 0
            color: Theme.outline
            textFormat: Text.PlainText
            text: Wallpapers.loading && Wallpapers.items.length === 0 ? "Gerando miniaturas…" : (search.text !== "" ? "Nada encontrado" : "Nenhuma imagem em " + Config.wallpaperDir)
          }
        }

        UiText {
          Layout.fillWidth: true
          color: Theme.outline
          font.pixelSize: Theme.type.label_m
          font.weight: Font.Medium
          text: "← → ↑ ↓  navegar     Enter  aplicar     Esc  sair"
        }
    }

    // ---- opcoes ----
    ColumnLayout {
      Layout.preferredWidth: 340
      Layout.maximumWidth: 340
      Layout.alignment: Qt.AlignTop
      spacing: Theme.space.xs

      UiText {
        color: Theme.fgSurfaceVariant
        font.pixelSize: Theme.type.label_m
        font.weight: Font.Bold
        text: "Opções"
      }
      OptionRow {
        visible: Quickshell.screens.length > 1
        title: "Tela"
        titleWidth: 84
        labels: ["Todas"].concat(Quickshell.screens.map(sc => sc.name))
        current: root.target === "" ? 0 : 1 + Quickshell.screens.findIndex(sc => sc.name === root.target)
        onPicked: i => {
          root.target = i === 0 ? "" : Quickshell.screens[i - 1].name;
          root.sel = Math.max(0, root.results.findIndex(it => root.shown.indexOf(it.path) >= 0));
        }
      }
      OptionRow {
        title: "Ajuste"
        titleWidth: 84
        labels: root.fits.map(f => f.l)
        current: root.fits.findIndex(f => f.v === ShellState.wallResize)
        onPicked: i => ShellState.wallResize = root.fits[i].v
      }
      OptionRow {
        title: "Transição"
        titleWidth: 84
        labels: root.transitions.map(t => t.l)
        current: root.transitions.findIndex(t => t.v === ShellState.wallTransition)
        onPicked: i => ShellState.wallTransition = root.transitions[i].v
      }
      OptionRow {
        visible: ShellState.wallTransition !== "none"
        title: "Duração"
        titleWidth: 84
        labels: root.durations.map(d => String(d).replace(".", ",") + " s")
        current: root.durations.indexOf(ShellState.wallDuration)
        onPicked: i => ShellState.wallDuration = root.durations[i]
      }
      OptionRow {
        title: "Trocar sozinho"
        titleWidth: 84
        labels: root.slides.map(m => m === 0 ? "Não" : m + " min")
        current: root.slides.indexOf(ShellState.wallSlideshow)
        onPicked: i => ShellState.wallSlideshow = root.slides[i]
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
        popup: root
        icon: Icons.shuffle
        label: root.target === "" ? "Aleatório agora" : "Aleatório agora em " + root.target
        onFired: Wallpapers.random(root.target)
      }

      // ---- video tocando (saiu do centro) ----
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
        popup: root
        keepOpen: true
        checkable: true
        checked: Wallpapers.pauseOnBattery
        icon: Icons.pause
        label: "Pausar na bateria" + (Wallpapers.paused ? " (pausado agora)" : "")
        onFired: Wallpapers.togglePauseOnBattery()
      }
      MenuRow {
        visible: Wallpapers.video !== ""
        popup: root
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
