import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// Monitores (SUPER+CTRL+T): desce da barra. Em cima o desenho das telas em escala
// (arrastar encosta num lado do outro, com snap no comeco, centro e fim); embaixo as
// opcoes do monitor escolhido em chips (setas: Cima/Baixo trocam a linha, Esquerda/
// Direita o valor). Aplicar entra na hora e abre 10 s para Manter; sem isso volta
// sozinho (services/Displays).
PopupBase {
  id: root

  panelWidth: 880
  padTop: Theme.space.lg
  padBottom: Theme.space.lg
  padX: Theme.space.lg
  spacing: Theme.space.sm

  function toggle() {
    open = !open;
  }

  Binding {
    target: Displays
    property: "watching"
    value: root.open || Displays.countdown > 0
  }
  // trocar a geometria das telas pode derrubar o foco e fechar o painel: enquanto espera
  // Manter, ele volta (fechar nao confirma; sem resposta, desfaz sozinho)
  Connections {
    target: Displays
    function onCountdownChanged() {
      if (Displays.countdown > 0 && !root.open)
        root.open = true;
    }
  }

  readonly property var cur: Displays.current
  readonly property int sel: Displays.sel
  readonly property bool canEdit: cur !== null && Displays.countdown === 0

  function hzLabel(hz) {
    return (Number.isInteger(hz) ? String(hz) : hz.toFixed(2).replace(".", ",")) + " Hz";
  }

  component Section: UiText {
    Layout.fillWidth: true
    color: Theme.fgSurfaceVariant
    font.pixelSize: Theme.type.label_m
    font.weight: Font.Bold
  }

  component Button: Rectangle {
    id: btn
    property string label: ""
    property bool main: false
    property bool active: true
    property bool navigable: visible && active
    property bool kbFocus: false
    signal fired
    function navActivate() {
      if (active)
        fired();
    }
    implicitWidth: btnText.implicitWidth + 2 * Theme.space.lg
    implicitHeight: 36
    radius: height / 2
    color: main ? Theme.primary : Theme.surfaceContainer
    opacity: active ? 1 : (Theme.stateAlpha.disabled_content ?? 0.38)
    StateLayer { hovered: btnArea.containsMouse && btn.active; pressed: btnArea.pressed && btn.active; focused: btn.kbFocus; tint: btn.main ? Theme.fgPrimary : Theme.fgSurface }
    UiText {
      id: btnText
      anchors.centerIn: parent
      color: btn.main ? Theme.fgPrimary : Theme.fgSurface
      font.pixelSize: Theme.type.body_m
      font.weight: Font.Bold
      text: btn.label
    }
    MouseArea {
      id: btnArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: btn.active ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: btn.navActivate()
    }
  }

  readonly property var scales: {
    const base = [1, 1.25, 1.5, 1.75, 2];
    const s = cur ? Math.round(cur.scale * 100) / 100 : 1;
    return base.indexOf(s) >= 0 ? base : base.concat([s]).sort((a, b) => a - b);
  }
  readonly property var resList: cur ? Displays.resolutions(cur) : []
  readonly property var hzList: cur ? Displays.rates(cur) : []
  readonly property var alignList: cur && !cur.disabled && !cur.mirror ? Displays.alignments(sel) : []
  readonly property var sideList: cur && !cur.disabled && !cur.mirror ? Displays.sides(sel) : []
  // espelhar: so a partir de monitor que nao espelha ninguem
  readonly property var mirrorList: cur ? [""].concat(Displays.draft.filter(m => m.name !== cur.name && !m.disabled && !m.mirror).map(m => m.name)) : []

  // esquerda: o desenho e a escolha do monitor; direita: as opcoes dele
  RowLayout {
    Layout.fillWidth: true
    spacing: Theme.space.xl

    ColumnLayout {
      Layout.preferredWidth: 360
      Layout.maximumWidth: 360
      Layout.fillHeight: true
      spacing: Theme.space.sm

      RowLayout {
        Layout.fillWidth: true
        Section {
          Layout.fillWidth: false
          text: "Monitores"
        }
        UiText {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignRight
          elide: Text.ElideLeft
          color: Theme.fgSurfaceVariant
          font.pixelSize: Theme.type.label_m
          textFormat: Text.PlainText
          text: root.cur ? root.cur.label + (root.cur.disabled ? " · desligado" : (root.cur.mirror ? " · espelhando " + root.cur.mirror : "")) : ""
        }
      }

      // ---- desenho: telas ativas em escala; a escala congela durante o arraste ----
      Rectangle {
        id: canvas
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 200
        radius: Theme.shape.md
        color: Theme.surfaceContainer

        readonly property var box: {
          const on = Displays.draft.filter(m => !m.disabled && !m.mirror);
          if (on.length === 0)
            return { x: 0, y: 0, w: 1, h: 1 };
          const xs = on.map(m => m.x), ys = on.map(m => m.y);
          const x2 = on.map(m => m.x + Displays.size(m).w), y2 = on.map(m => m.y + Displays.size(m).h);
          const x = Math.min(...xs), y = Math.min(...ys);
          return { x: x, y: y, w: Math.max(...x2) - x, h: Math.max(...y2) - y };
        }
        property bool dragging: false
        readonly property real pad: Theme.space.lg
        readonly property real fit: Math.min((width - 2 * pad) / box.w, (height - 2 * pad) / box.h)
        property real k: fit
        property real ox: (width - box.w * k) / 2 - box.x * k
        property real oy: (height - box.h * k) / 2 - box.y * k
        onFitChanged: {
          if (!dragging) {
            k = Qt.binding(() => fit);
            ox = Qt.binding(() => (width - box.w * k) / 2 - box.x * k);
            oy = Qt.binding(() => (height - box.h * k) / 2 - box.y * k);
          }
        }

        // modelo = posicoes (o delegate le Displays.draft[index])
        Repeater {
          model: Displays.draft.length
          delegate: Rectangle {
            id: mon
            required property int index
            readonly property var m: Displays.draft[index] ?? null
            readonly property var sz: m ? Displays.size(m) : ({ w: 0, h: 0 })
            readonly property bool selected: root.sel === index
            visible: m !== null && !m.disabled && !m.mirror
            width: sz.w * canvas.k
            height: sz.h * canvas.k
            radius: Theme.shape.sm
            color: selected ? Theme.primaryContainer : Theme.surfaceContainerHighest
            z: monArea.moved ? 2 : (selected ? 1 : 0)

            function bindPos() {
              x = Qt.binding(() => m ? canvas.ox + m.x * canvas.k : 0);
              y = Qt.binding(() => m ? canvas.oy + m.y * canvas.k : 0);
            }
            Component.onCompleted: bindPos()

            StateLayer { hovered: monArea.containsMouse; pressed: monArea.pressed; tint: mon.selected ? Theme.fgPrimaryContainer : Theme.fgSurface }
            Column {
              anchors.centerIn: parent
              width: parent.width - 2 * Theme.space.xs
              UiText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: mon.selected ? Theme.fgPrimaryContainer : Theme.fgSurface
                font.pixelSize: Theme.type.label_l
                font.weight: Font.Bold
                text: mon.m ? mon.m.name : ""
              }
              UiText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                visible: mon.height > 48
                color: mon.selected ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                font.pixelSize: Theme.type.label_s
                text: mon.m ? mon.m.w + "×" + mon.m.h : ""
              }
            }
            // encaixe ao vivo: a cada movimento o retangulo pula para onde ficaria
            // (lado do vizinho, snap de 16 px na tela no comeco/centro/fim)
            MouseArea {
              id: monArea
              property point grab
              property var spot: null
              property bool moved: false
              anchors.fill: parent
              hoverEnabled: true
              enabled: Displays.countdown === 0
              cursorShape: moved ? Qt.ClosedHandCursor : Qt.OpenHandCursor
              onPressed: mouse => {
                Displays.sel = mon.index;
                canvas.k = canvas.k;   // congela escala e origem ate soltar
                canvas.ox = canvas.ox;
                canvas.oy = canvas.oy;
                canvas.dragging = true;
                grab = Qt.point(mouse.x, mouse.y);
                moved = false;
                spot = null;
              }
              onPositionChanged: mouse => {
                if (!pressed || Displays.activeCount < 2)
                  return;
                if (!moved && Math.hypot(mouse.x - grab.x, mouse.y - grab.y) < 4)
                  return;
                moved = true;
                const p = mapToItem(canvas, mouse.x, mouse.y);
                spot = Displays.placeAt(mon.index, (p.x - grab.x - canvas.ox) / canvas.k, (p.y - grab.y - canvas.oy) / canvas.k, 16 / canvas.k);
                mon.x = canvas.ox + spot.x * canvas.k;
                mon.y = canvas.oy + spot.y * canvas.k;
              }
              onReleased: {
                if (moved && spot)
                  Displays.edit(mon.index, { x: spot.x, y: spot.y });
                moved = false;
                canvas.dragging = false;
                mon.bindPos();
                canvas.fitChanged();
              }
            }
          }
        }
      }

      // ---- escolha do monitor (inclui desligado e espelhado, que nao aparecem no desenho) ----
      OptionRow {
        title: "Monitor"
        labels: Displays.draft.map(m => m.name)
        current: root.sel
        onPicked: i => Displays.sel = i
      }

    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignTop
      spacing: Theme.space.xs

      MenuRow {
        popup: root
        keepOpen: true
        visible: root.cur !== null
        checkable: true
        checked: root.cur !== null && !root.cur.disabled
        label: root.cur && !root.cur.disabled && Displays.activeCount <= 1 && !root.cur.mirror ? "Ligado (é o único ligado)" : "Ligado"
        onFired: {
          if (!root.canEdit)
            return;
          if (!root.cur.disabled && !root.cur.mirror && Displays.activeCount <= 1)
            return;
          Displays.setEnabled(root.sel, root.cur.disabled);
        }
      }

      OptionRow {
        visible: root.cur !== null && !root.cur.disabled
        title: "Resolução"
        labels: root.resList.map(r => r.w + "×" + r.h)
        current: root.cur ? root.resList.findIndex(r => r.w === root.cur.w && r.h === root.cur.h) : -1
        onPicked: i => {
          if (root.canEdit)
            Displays.setResolution(root.sel, root.resList[i].w, root.resList[i].h);
        }
      }

      OptionRow {
        visible: root.cur !== null && !root.cur.disabled && root.hzList.length > 0
        title: "Taxa"
        labels: root.hzList.map(root.hzLabel)
        current: root.cur ? root.hzList.indexOf(root.cur.hz) : -1
        onPicked: i => {
          if (root.canEdit)
            Displays.edit(root.sel, { hz: root.hzList[i] });
        }
      }

      OptionRow {
        visible: root.cur !== null && !root.cur.disabled && !root.cur.mirror
        title: "Escala"
        labels: root.scales.map(s => String(s).replace(".", ",") + "×")
        current: root.cur ? root.scales.indexOf(Math.round(root.cur.scale * 100) / 100) : -1
        onPicked: i => {
          if (root.canEdit)
            Displays.edit(root.sel, { scale: root.scales[i] });
        }
      }

      OptionRow {
        visible: root.cur !== null && !root.cur.disabled && !root.cur.mirror
        title: "Rotação"
        labels: ["Normal", "90°", "180°", "270°"]
        current: root.cur && root.cur.transform < 4 ? root.cur.transform : -1
        onPicked: i => {
          if (root.canEdit)
            Displays.edit(root.sel, { transform: i });
        }
      }

      OptionRow {
        visible: root.sideList.length > 0
        title: "Posição"
        labels: root.sideList.map(s => s.label)
        current: root.sideList.findIndex(s => s.on)
        onPicked: i => {
          if (root.canEdit)
            Displays.edit(root.sel, { x: root.sideList[i].x, y: root.sideList[i].y });
        }
      }

      OptionRow {
        visible: root.alignList.length > 0
        title: "Alinhamento"
        labels: root.alignList.map(a => a.label)
        current: root.cur ? root.alignList.findIndex(a => a.x === root.cur.x && a.y === root.cur.y) : -1
        onPicked: i => {
          if (root.canEdit)
            Displays.edit(root.sel, { x: root.alignList[i].x, y: root.alignList[i].y });
        }
      }

      OptionRow {
        visible: root.cur !== null && !root.cur.disabled && root.mirrorList.length > 1
        title: "Espelhar"
        labels: root.mirrorList.map(n => n === "" ? "Não" : n)
        current: root.cur ? root.mirrorList.indexOf(root.cur.mirror) : -1
        onPicked: i => {
          if (!root.canEdit)
            return;
          // o ultimo ativo nao vira espelho (ficaria sem tela de verdade)
          if (root.mirrorList[i] !== "" && !root.cur.mirror && Displays.activeCount <= 1)
            return;
          Displays.setMirror(root.sel, root.mirrorList[i]);
        }
      }

      UiText {
        Layout.fillWidth: true
        visible: Displays.error !== ""
        wrapMode: Text.Wrap
        color: Theme.error
        font.pixelSize: Theme.type.body_m
        textFormat: Text.PlainText
        text: Displays.error
      }

    }
  }

  // ---- rodape: aplicar / confirmar ----
  RowLayout {
    Layout.fillWidth: true
    Layout.topMargin: Theme.space.sm
    spacing: Theme.space.sm

    UiText {
      Layout.fillWidth: true
      wrapMode: Text.Wrap
      color: Displays.countdown > 0 ? Theme.fgSurface : Theme.fgSurfaceVariant
      font.pixelSize: Theme.type.body_m
      text: Displays.countdown > 0 ? "Manter? Volta sozinho em " + Displays.countdown + " s" : (Displays.dirty ? "Alterações não aplicadas" : "")
    }
    Button {
      visible: Displays.countdown > 0
      label: "Desfazer"
      onFired: Displays.revert()
    }
    Button {
      visible: Displays.countdown > 0
      main: true
      label: "Manter"
      onFired: Displays.keep()
    }
    Button {
      visible: Displays.countdown === 0
      active: Displays.dirty
      label: "Descartar"
      onFired: Displays.reset()
    }
    Button {
      visible: Displays.countdown === 0
      main: true
      active: Displays.dirty
      label: "Aplicar"
      onFired: Displays.apply()
    }
  }
}
