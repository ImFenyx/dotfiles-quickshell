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
  StateLayer { hovered: chipArea.containsMouse; pressed: chipArea.pressed; tint: chip.on ? Theme.fgPrimary : Theme.fgSurface }
  UiText {
    id: chipText
    anchors.centerIn: parent
    color: chip.on ? Theme.fgPrimary : Theme.fgSurface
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
