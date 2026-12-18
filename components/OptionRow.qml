import QtQuick
import QtQuick.Layouts

// Linha de opcoes dos paineis (monitores, wallpaper): titulo a esquerda e chips. Com
// `navigable` o PopupBase anda pelas linhas (Cima/Baixo) e Esquerda/Direita troca o valor.
Item {
  id: opt
  property string title: ""
  property int titleWidth: 96
  property var labels: []
  property int current: -1
  property bool slideAccent: false
  property int layoutTick: 0
  signal picked(int i)
  property bool navigable: visible && labels.length > 0
  property bool kbFocus: false
  function navStep(d) {
    const n = labels.length;
    if (n > 0)
      picked(current < 0 ? (d > 0 ? 0 : n - 1) : (current + d + n) % n);
  }
  Layout.fillWidth: true
  implicitHeight: optCol.implicitHeight + 2 * Theme.space.xs

  Rectangle {
    anchors.fill: parent
    radius: Theme.shape.sm
    color: "transparent"
    StateLayer { focused: opt.kbFocus }
  }
  RowLayout {
    id: optCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Theme.space.xs
    anchors.rightMargin: Theme.space.xs
    spacing: Theme.space.sm
    UiText {
      Layout.preferredWidth: opt.titleWidth
      Layout.alignment: Qt.AlignTop
      Layout.topMargin: 6
      color: Theme.fgSurfaceVariant
      font.pixelSize: Theme.type.label_m
      elide: Text.ElideRight
      text: opt.title
    }
    Item {
      id: chipBox
      Layout.fillWidth: true
      implicitHeight: flow.implicitHeight

      // Indicador do accent: so nos grupos de linha unica com slideAccent. A pill
      // anda e muda de largura junto com o chip escolhido.
      Rectangle {
        visible: opt.slideAccent && opt.current >= 0
        readonly property var selected: {
          opt.layoutTick;
          return rep.itemAt(opt.current);
        }
        x: selected ? selected.x : 0
        y: selected ? selected.y : 0
        width: selected ? selected.width : 0
        height: selected ? selected.height : 0
        radius: height / 2
        color: Theme.primary
        Behavior on x {
          enabled: !Theme.reduceMotion
          NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic }
        }
        Behavior on y {
          enabled: !Theme.reduceMotion
          NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic }
        }
        Behavior on width {
          enabled: !Theme.reduceMotion
          NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic }
        }
        Behavior on height {
          enabled: !Theme.reduceMotion
          NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic }
        }
      }

      Flow {
        id: flow
        anchors.fill: parent
        spacing: Theme.space.xs
        Repeater {
          id: rep
          model: opt.labels
          onCountChanged: opt.layoutTick++
          Chip {
            required property string modelData
            required property int index
            label: modelData
            on: index === opt.current
            color: opt.slideAccent ? "transparent" : (on ? Theme.primary : Theme.surfaceContainer)
            onPicked: opt.picked(index)
          }
        }
      }
      Connections {
        target: flow
        function onChildrenRectChanged() {
          opt.layoutTick++;
        }
      }
    }
  }
}
