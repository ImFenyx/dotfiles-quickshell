pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.components

// Brilho via sysfs com FileView: `brightness` e vigiado por inotify (escrever
// pelo brightnessctl/logind gera MODIFY; `actual_brightness` nao), entao o valor
// e ao vivo e sem processo. OSD so pelas teclas (step) ou pelo IPC (osd.showBright),
// p/ nao pipocar quando o hypridle escurece a tela.
Singleton {
  id: root

  property string dir: ""           // /sys/class/backlight/<dev>/ ("" = sem backlight)
  readonly property int pct: {
    const b = parseInt(cur.text(), 10), m = parseInt(max.text(), 10);
    return (dir === "" || isNaN(b) || !(m > 0)) ? -1 : Math.round(100 * b / m);
  }
  readonly property string text: pct < 0 ? "--" : pct + "%"
  readonly property string icon: pct < 0 ? "" : Icons.level(pct, Icons.backlight)

  signal shown(int pct, string icon)

  // chamado pelo atalho de brilho (IPC): le na hora (o inotify pode chegar
  // depois) e mostra o OSD
  function showOsd() {
    cur.reload();
    if (pct >= 0)
      shown(pct, icon || Icons.backlightDefault);
  }

  // teclas de brilho (atalho global no shell.qml): o brightnessctl direto (sem sh nem qs
  // ipc; sem o grupo video o sysfs nao e gravavel e ele passa pelo logind) e o OSD quando o
  // `brightness` mudar (ou em 300 ms, se nada mudar: no maximo/minimo).
  // arg: "5%+", "5%-", "100%", "1%"
  property bool osdPending: false
  function step(arg) {
    osdPending = true;
    osdFallback.restart();
    Quickshell.execDetached(["brightnessctl", "-q", "set", arg]);
  }
  Timer {
    id: osdFallback
    interval: 300
    onTriggered: {
      if (root.osdPending) {
        root.osdPending = false;
        root.showOsd();
      }
    }
  }

  // 1o dispositivo de /sys/class/backlight (so o glob do sh, sem ls/cut)
  Process {
    command: ["sh", "-c", "set -- /sys/class/backlight/*/; [ -d \"$1\" ] && printf %s \"$1\""]
    running: true
    stdout: StdioCollector {
      onStreamFinished: root.dir = text
    }
  }

  FileView {
    id: max
    path: root.dir === "" ? "" : root.dir + "max_brightness"
    blockLoading: true
  }
  FileView {
    id: cur
    path: root.dir === "" ? "" : root.dir + "brightness"
    blockLoading: true
    watchChanges: true
    onFileChanged: {
      reload();
      if (root.osdPending) {
        root.osdPending = false;
        osdFallback.stop();
        root.showOsd();
      }
    }
  }
}
