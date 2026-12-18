import QtQuick

// Chip de opcao (DESIGN.md: pill, cheio = escolhido). Usado pelo OptionRow.
Rectangle {
  id: chip
  property string label: ""
  property bool on: false
  signal picked
  implicitWidth: chipText.implicitWidth + 2 * Theme.space.md
  implicitHeight: 28
  radius: height / 2
  color: on ? Theme.primary : Theme.surfaceContainer
  Behavior on color {
    ColorAnimation { duration: Theme.animNormal }
  }
  scale: chipArea.pressed ? 0.97 : 1
  Behavior on scale {
    NumberAnimation { duration: Theme.animFast }
  }
  StateLayer { hovered: chipArea.containsMouse; pressed: chipArea.pressed; tint: chip.on ? Theme.fgPrimary : Theme.fgSurface }
  UiText {
    id: chipText
    anchors.centerIn: parent
    color: chip.on ? Theme.fgPrimary : Theme.fgSurface
    Behavior on color {
      ColorAnimation { duration: Theme.animNormal }
    }
    font.pixelSize: Theme.type.label_l
    text: chip.label
  }
  MouseArea {
    id: chipArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: chip.picked()
  }
}
