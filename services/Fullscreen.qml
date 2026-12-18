pragma Singleton

import Quickshell
import Quickshell.Wayland
import QtQuick

// Barra coberta (tela cheia de verdade)? So muda o formato do OSD (pill solta x notch).
// Estado do protocolo wlr-foreign-toplevel, ao vivo e sem processo: o Hyprland manda
// "fullscreen" so nos modos 2 e 3 (maximizar chega como "maximized"), o mesmo corte do
// antigo "fullscreen > 1" do hyprctl. Antes: um "hyprctl -j activewindow" a cada janela
// nova focada (tests/idle-spawn.sh pegou).
Singleton {
  readonly property bool barHidden: ToplevelManager.activeToplevel?.fullscreen ?? false
}
