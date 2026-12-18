pragma Singleton

import QtQuick
import Quickshell

// Registro dos popups (PopupBase) para varios abertos ao mesmo tempo, um por monitor:
// abrir um fecha so os interativos do mesmo monitor, e o focus grab de um popup que
// acabou de abrir noutro monitor nao fecha os outros (o Hyprland so mantem um grab).
Singleton {
  property var all: []
  property real lastArmed: 0     // Date.now() do ultimo grab armado

  function add(p) {
    all = all.concat([p]);
  }
  function remove(p) {
    all = all.filter(x => x !== p);
  }
  // abriu `p`: fecha os outros interativos na mesma tela
  function opened(p) {
    for (const x of all) {
      if (x !== p && x.open && x.interactive && x.screen === p.screen)
        x.close();
    }
  }
}
