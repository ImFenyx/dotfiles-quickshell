import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.components
import qs.services

// Seletor de wallpaper (SUPER+CTRL+W): navega a pasta escolhida (ou Config.wallpaperDir)
// por subpastas, com busca/filtros e opcoes a direita. Modo "Pastas" mostra subpastas
// (mosaico + contagem) e os arquivos do nivel; "Tudo" achata a raiz inteira. A primeira
// celula e o voltar quando dentro de uma subpasta. Aplicar/entrar: clique ou Enter;
// propriedades: clique direito ou Alt+Enter; Esc sai. Raiz, modo e sidebar persistem;
// filtros e a pasta atual sao da sessao.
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
  property string target: ""      // tela ("" = todas); fica entre aberturas
  property var hoverEntry: null
  readonly property var entries: Wallpapers.results
  readonly property var shown: Wallpapers.shownOn(target)
  readonly property string fullPath: Wallpapers.rootDir + (Wallpapers.dirMode === "folders" && Wallpapers.cwd !== "" ? "/" + Wallpapers.cwd : "")
  property real sideP: ShellState.wallSidebar ? 1 : 0
  Behavior on sideP {
    enabled: !Theme.reduceMotion
    SpringPanel {}
  }
  readonly property real sideW: 340 * Math.max(0, Math.min(1, sideP))
  onSideWChanged: sideTimer.restart()
  Timer {
    id: sideTimer
    interval: Theme.animMove + 30
    onTriggered: {
      if (grid)
        revealSelection(false);
    }
  }

  function toggle() {
    if (open) {
      close();
      return;
    }
    Wallpapers.resetFilters();
    Wallpapers.refresh();
    hoverEntry = null;
    sel = 0;
    if (target !== "" && Quickshell.screens.every(sc => sc.name !== target))
      target = "";
    open = true;
    selectShown();
    Qt.callLater(() => {
      search.forceActiveFocus();
      revealSelection(false);
    });
  }
  function reopen() {
    open = true;
    Qt.callLater(() => search.forceActiveFocus());
  }
  function selectShown() {
    const i = entries.findIndex(e => e.t === "file" && shown.indexOf(e.item.path) >= 0);
    // so pre-seleciona se cair na primeira tela: rolar ate um arquivo la embaixo
    // abriria o seletor no meio, escondendo as pastas da raiz
    if (i >= 0 && i < cols * 3)
      sel = i;
  }
  function activateEntry(entry) {
    if (!entry)
      return;
    if (entry.t === "back") {
      goUp();
    } else if (entry.t === "folder") {
      Wallpapers.enter(entry.rel);
      resetView();
    } else if (entry.t === "file") {
      close();
      Wallpapers.apply(entry.item, target);
    }
  }
  function activateAt(i) {
    if (i >= 0 && i < entries.length)
      activateEntry(entries[i]);
  }
  function showProps(entry) {
    if (!entry || entry.t !== "file")
      return;
    const i = entries.indexOf(entry);
    if (i >= 0)
      sel = i;
    hoverEntry = entry;
    props.open(entry.item);
  }
  function showPropsAt(i) {
    if (i >= 0 && i < entries.length)
      showProps(entries[i]);
  }
  function goUp() {
    if (Wallpapers.cwd === "")
      return;
    Wallpapers.up();
    resetView();
  }
  function setMode(m) {
    Wallpapers.setMode(m);
    resetView();
  }
  // volta a grade para o inicio (entrar/sair, modo, filtros e busca)
  function resetView() {
    sel = 0;
    hoverEntry = null;
    Qt.callLater(() => {
      grid.positionViewAtBeginning();
      alignGrid();
    });
  }
  function move(d) {
    if (entries.length === 0)
      return;
    sel = Math.max(0, Math.min(entries.length - 1, sel + d));
  }
  function onHover(entry) {
    hoverEntry = entry;
  }
  function infoText() {
    const e = hoverEntry !== null ? hoverEntry : (sel < entries.length ? entries[sel] : null);
    if (!e)
      return "";
    if (e.t === "back")
      return "Voltar";
    if (e.t === "folder")
      return e.name + "  —  " + e.count + (e.count === 1 ? " item" : " itens");
    const it = e.item;
    const base = it.rel.slice(it.rel.lastIndexOf("/") + 1);
    let text = base + "  ·  " + (it.w && it.h ? it.w + "×" + it.h : "—") + "  ·  " + Wallpapers.bytesText(it.bytes);
    if (it.video && it.duration !== null)
      text += "  ·  " + Wallpapers.durationText(it.duration);
    return text;
  }
  function chooseFolder() {
    if (folderProc.running)
      return;
    close();
    folderTimer.restart();
  }

  onEntriesChanged: {
    hoverEntry = null;
    if (sel >= entries.length)
      sel = Math.max(0, entries.length - 1);
  }
  // filtros sao da sessao de navegacao: nao podem restringir a troca automatica
  // depois que o seletor fecha. Connections (e nao onOpenChanged) para nao
  // substituir o handler do PopupBase que arma o focus grab.
  Connections {
    target: root
    function onOpenChanged() {
      if (!root.open)
        Wallpapers.resetFilters();
    }
  }
  onSelChanged: {
    if (open)
      revealSelection(false);
  }
  // rola até a selecao e alinha a grade em linhas inteiras (sem linha cortada no topo)
  function revealSelection(atTop) {
    if (!grid)
      return;
    Qt.callLater(() => {
      if (atTop)
        grid.positionViewAtIndex(root.sel, GridView.Beginning);
      else
        grid.positionViewAtIndex(root.sel, GridView.Contain);
      alignGrid();
    });
  }
  function alignGrid() {
    if (!grid || grid.cellHeight <= 0)
      return;
    const h = grid.cellHeight;
    const rows = Math.max(1, Math.round(grid.height / h));
    let top = Math.floor(grid.contentY / h);
    const row = Math.floor(root.sel / root.cols);
    if (row < top)
      top = row;
    else if (row >= top + rows)
      top = row - rows + 1;
    grid.contentY = Math.max(0, top * h);
  }
  Connections {
    target: Wallpapers
    function onScanningChanged() {
      if (!Wallpapers.scanning && root.open)
        root.selectShown();
    }
  }

  Timer {
    id: folderTimer
    interval: 150
    onTriggered: folderProc.running = true
  }
  Process {
    id: folderProc
    command: ["sh", "-c", 'command -v kdialog >/dev/null || exit 127; exec kdialog --title "$1" --getexistingdirectory "$2"',
      "kdialog", "Escolher pasta de wallpapers", Wallpapers.rootDir]
    stdout: StdioCollector {
      id: folderOut
    }
    onExited: code => {
      if (code === 0) {
        const path = folderOut.text.trim();
        if (path !== "")
          Wallpapers.setRoot(path);
      } else if (code === 127) {
        Wallpapers.error = "kdialog não encontrado. Instale-o para escolher outra pasta.";
      }
      root.reopen();
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: 0

    ColumnLayout {
      id: mainCol
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignTop
      spacing: 10

      // ---- cabecalho: titulo, contagem e busca ----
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
          text: Wallpapers.scanning ? "Varrendo…" : (Wallpapers.total > 0 ? Wallpapers.filtered.length + " de " + Wallpapers.total : "")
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
            text: Wallpapers.query
            onTextChanged: {
              if (Wallpapers.query !== text)
                Wallpapers.query = text;
              root.resetView();
            }
            Keys.onEscapePressed: root.close()
            Keys.onPressed: event => {
              if (event.key === Qt.Key_Left) {
                root.move(-1);
              } else if (event.key === Qt.Key_Right) {
                root.move(1);
              } else if (event.key === Qt.Key_Up) {
                root.move(-root.cols);
              } else if (event.key === Qt.Key_Down) {
                root.move(root.cols);
              } else if (event.key === Qt.Key_Backspace && search.text === "") {
                root.goUp();
              } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (event.modifiers & Qt.AltModifier)
                  root.showPropsAt(root.sel);
                else
                  root.activateAt(root.sel);
              } else {
                return;
              }
              event.accepted = true;
            }
            UiText {
              anchors.fill: parent
              visible: search.text === ""
              verticalAlignment: Text.AlignVCenter
              color: Theme.outline
              font.pixelSize: Theme.type.body_m
              text: Wallpapers.dirMode === "all" ? "Buscar em tudo" : "Buscar nesta pasta"
            }
          }
        }
      }

      // ---- caminho, escolher pasta, atualizar, modo, sidebar ----
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.space.xs
        Glyph {
          font.pixelSize: Theme.icon.s
          text: Icons.folder
        }
        UiText {
          Layout.fillWidth: true
          color: Theme.fgSurfaceVariant
          font.pixelSize: Theme.type.label_m
          elide: Text.ElideMiddle
          textFormat: Text.PlainText
          text: root.fullPath
        }
        IconButton {
          glyph: Icons.copy
          onFired: Quickshell.execDetached(["wl-copy", "--", root.fullPath])
        }
        ToolButton {
          glyph: Icons.folder
          label: "Escolher pasta"
          onFired: root.chooseFolder()
        }
        IconButton {
          glyph: Icons.refresh
          filled: true
          active: Wallpapers.scanning
          onFired: Wallpapers.refresh()
        }
        Chip {
          label: "Pastas"
          on: Wallpapers.dirMode === "folders"
          onPicked: root.setMode("folders")
        }
        Chip {
          label: "Tudo"
          on: Wallpapers.dirMode === "all"
          onPicked: root.setMode("all")
        }
      }

      UiText {
        Layout.fillWidth: true
        visible: Wallpapers.error !== ""
        color: Theme.error
        font.pixelSize: Theme.type.label_m
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: Wallpapers.error
      }

      // ---- grade (3 linhas visiveis) + scrollbar fina ----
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
          model: ScriptModel {
            values: root.visible ? root.entries.map((_, i) => i) : []
          }
          delegate: WallpaperCell {
            required property int index
            width: GridView.view.cellWidth
            height: GridView.view.cellHeight
            entry: index < root.entries.length ? root.entries[index] : null
            visible: entry !== null && entry !== undefined
            selected: root.sel === index
            isCurrent: entry !== null && entry !== undefined && entry.t === "file" && root.shown.indexOf(entry.item.path) >= 0
            showDir: Wallpapers.dirMode === "all" && entry !== null && entry !== undefined && entry.t === "file"
            onActivated: entry => root.activateEntry(entry)
            onShowProperties: entry => root.showProps(entry)
            onHoverChanged: entry => root.onHover(entry)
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

        ColumnLayout {
          anchors.centerIn: parent
          width: Math.min(parent.width - 40, 420)
          spacing: Theme.space.sm
          visible: root.entries.length === 0 || Wallpapers.filtered.length === 0
          UiText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            color: Wallpapers.error !== "" ? Theme.error : Theme.outline
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: Wallpapers.error !== "" ? Wallpapers.error
              : Wallpapers.scanning ? "Varrendo a pasta…"
              : Wallpapers.filterActive ? "Nada encontrado com esses filtros."
              : "Nenhuma mídia nesta pasta."
          }
          Chip {
            Layout.alignment: Qt.AlignHCenter
            visible: Wallpapers.filterActive && !Wallpapers.scanning
            label: "Limpar filtros"
            onPicked: {
              Wallpapers.resetFilters();
              root.resetView();
              search.forceActiveFocus();
            }
          }
        }
      }

      // ---- rodape: atalhos + faixa de info do item ----
      RowLayout {
        Layout.fillWidth: true
        spacing: Theme.space.md
        UiText {
          color: Theme.outline
          font.pixelSize: Theme.type.label_m
          font.weight: Font.Medium
          text: "←↑↓→ navegar   Enter abrir   Alt+Enter info   Esc sair"
        }
        UiText {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignRight
          color: Theme.fgSurfaceVariant
          font.pixelSize: Theme.type.label_m
          elide: Text.ElideMiddle
          textFormat: Text.PlainText
          text: root.infoText()
        }
      }
    }

    // ---- divisoria: handle de colapso da sidebar (fixo, nao some ao fechar) ----
    Item {
      id: sideRail
      Layout.preferredWidth: 32
      Layout.fillHeight: true
      Layout.alignment: Qt.AlignTop

      Item {
        id: sideToggle
        width: 40
        height: 40
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top

        Rectangle {
          anchors.centerIn: parent
          width: 22
          height: 30
          radius: 11
          color: Theme.surfaceContainer
          StateLayer {
            hovered: sideToggleArea.containsMouse
            pressed: sideToggleArea.pressed
            tint: Theme.fgSurface
          }
          Glyph {
            anchors.centerIn: parent
            font.pixelSize: Theme.icon.xs
            text: ShellState.wallSidebar ? Icons.chevronRight : Icons.chevronLeft
          }
        }
        Rectangle {
          width: 5
          height: 5
          radius: 2.5
          color: Theme.primary
          visible: !ShellState.wallSidebar && Wallpapers.filterActive
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: 3
        }
        MouseArea {
          id: sideToggleArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: ShellState.wallSidebar = !ShellState.wallSidebar
        }
      }
    }

    // ---- opcoes (colapsavel) ----
    WallpaperSidebar {
      id: sidebar
      popup: root
      sideP: root.sideP
      visible: root.sideW > 0
      clip: true
      Layout.preferredWidth: root.sideW
      Layout.maximumWidth: root.sideW
      Layout.preferredHeight: mainCol.implicitHeight
      Layout.maximumHeight: mainCol.implicitHeight
      Layout.alignment: Qt.AlignTop
    }
  }

  overlay: WallpaperProperties {
    id: props
    onClosed: search.forceActiveFocus()
  }

  component IconButton: Item {
    id: iconButton
    property string glyph: ""
    property bool active: false
    property bool filled: false
    signal fired
    implicitWidth: 40
    implicitHeight: 40

    Rectangle {
      anchors.centerIn: parent
      width: 32
      height: 32
      radius: height / 2
      color: iconButton.active ? Theme.primary : (iconButton.filled ? Theme.surfaceContainer : "transparent")
      StateLayer {
        hovered: iconArea.containsMouse
        pressed: iconArea.pressed
        tint: iconButton.active ? Theme.fgPrimary : Theme.fgSurface
      }
      Glyph {
        anchors.centerIn: parent
        color: iconButton.active ? Theme.fgPrimary : Theme.primary
        font.pixelSize: Theme.icon.s
        text: iconButton.glyph
      }
    }
    MouseArea {
      id: iconArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: iconButton.fired()
    }
  }

  component ToolButton: Rectangle {
    id: button
    property string glyph: ""
    property string label: ""
    property bool active: false
    signal fired
    implicitWidth: buttonRow.implicitWidth + 24
    implicitHeight: 32
    radius: height / 2
    color: button.active ? Theme.primary : Theme.surfaceContainer
    StateLayer {
      hovered: buttonArea.containsMouse
      pressed: buttonArea.pressed
      tint: button.active ? Theme.fgPrimary : Theme.fgSurface
    }
    RowLayout {
      id: buttonRow
      anchors.centerIn: parent
      spacing: 6
      Glyph {
        visible: button.glyph !== ""
        color: button.active ? Theme.fgPrimary : Theme.primary
        font.pixelSize: Theme.icon.xs
        text: button.glyph
      }
      UiText {
        visible: button.label !== ""
        color: button.active ? Theme.fgPrimary : Theme.fgSurface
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
