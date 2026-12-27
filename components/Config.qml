pragma Singleton

import QtQuick
import Quickshell

// Programas externos chamados pela shell. Troque aqui, nao nos widgets.
Singleton {
  readonly property var terminal: ["kitty", "-e"]   // prefixo p/ rodar um comando em terminal
  readonly property var updater: terminal.concat(["paru"])
  readonly property string mixer: "pavucontrol"
  readonly property string connectionEditor: "nm-connection-editor"
  readonly property string bluetoothManager: "blueman-manager"
  readonly property string powerManager: "tlpui"
  // Apps graficos num scope systemd proprio (uwsm-app). Sem isso ficam no cgroup do
  // quickshell.service (KillMode=control-group) e um restart da shell mata tudo o que
  // ela abriu, inclusive o paru do updater no meio de uma atualizacao.
  function app(cmd) {
    return ["uwsm-app", "--"].concat(cmd);
  }
  readonly property int nightTemp: 4000                            // luz noturna (K); hyprsunset: 1000-20000
  readonly property var batteryWarn: [20, 10, 5]                   // % que avisam ao descer na bateria; <= 10 = critica
  readonly property int batterySaver: 5                            // % que liga a economia (perfil + brilho pela metade, services/Battery); 0 = desligado
  // protecao de volume (services/Audio): subir mais que isso (%) de uma vez, de fora da
  // shell, volta ao nivel anterior (as teclas sobem 5%); teto em %, 0 = sem teto (as
  // teclas vao ate 150: -l 1.5 no keybindings.lua; o teto vale p/ elas e p/ o mixer)
  readonly property int volumeGuardStep: 10
  readonly property int volumeGuardMax: 0
  readonly property int wsIcons: 3                                 // icones de app por workspace na barra (o resto vira +N)
  // seletor de wallpaper (SUPER+CTRL+W): pasta e o comando base de aplicar; transicao,
  // duracao, ajuste e tela vem das opcoes do seletor (ShellState.wall*)
  readonly property string wallpaperDir: Quickshell.env("WALLPAPER_DIR") || (Quickshell.env("HOME") + "/Pictures/Wallpapers")
  readonly property var wallpaperApply: ["awww", "img", "--transition-fps", "60"]
  // video: "mpvpaper" (VA-API pelo mpv: ~28% de 1 nucleo medido) ou "gslapper" (sem o
  // gst-plugin-va decodifica na CPU: ~68%)
  readonly property string wallpaperVideoPlayer: "mpvpaper"
}
