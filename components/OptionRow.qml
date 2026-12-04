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
      Layout.preferredWidth: 96
      Layout.alignment: Qt.AlignTop
      Layout.topMargin: 6
      color: Theme.fgSurfaceVariant
      font.pixelSize: Theme.type.label_m
      text: opt.title
    }
    Flow {
      Layout.fillWidth: true
      spacing: Theme.space.xs
      Repeater {
        model: opt.labels
        Chip {
          required property string modelData
          required property int index
          label: modelData
          on: index === opt.current
          onPicked: opt.picked(index)
        }
      }
    }
  }
}
