//@ pragma IconTheme MacTahoe-purple-dark
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.components
import qs.services
import qs.bar
import qs.menus
import qs.overlays

// Barra quickshell, replica ~/.config/waybar (style.css + config.jsonc).
// Numeros em Rubik, icones em Nerd Font (sem fallback misturado).
// Hyprland com IPC lua: dispatchs usam a forma hl.dsp.*.
//
// Este arquivo so compoe. Onde esta cada coisa:
//   components/  tema, icones, pills, popups (PopupBase), tooltip, moldura
//   services/    estado compartilhado (singletons): audio, wifi, updates...
//   bar/         widgets da barra
//   menus/       popups de clique (rede, tray, energia, centro de notificacoes)
//   overlays/    launcher, OSD e toasts (instancia unica, seguem o monitor focado)
//   scripts/     helpers de shell
//
// Multi-monitor: barra + moldura + exclusoes + tooltip + menus sao per-screen
// (Variants model: Quickshell.screens). Launcher, OSD, centro e os outros paineis sao
// instancia unica: abrem no monitor focado (o centro no do sino clicado) e ficam nele
// (PopupBase.wantScreen/pinnedScreen). Paineis diferentes podem ficar abertos em
// monitores diferentes; abrir um fecha so os do mesmo monitor (components/Popups).
ShellRoot {
  id: root

  // tela do monitor focado: launcher + OSD aparecem onde voce esta
  property var focusedScreen: {
    const f = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
    const ss = Quickshell.screens;
    for (let i = 0; i < ss.length; ++i) {
      if (ss[i] && ss[i].name === f)
        return ss[i];
    }
    return ss.length > 0 ? ss[0] : null;
  }

  // monitor do sino que abriu o centro (null = o focado, p.ex. via IPC)
  property var centerScreen: null
  // monitor de onde o mixer/Bluetooth foi aberto (barra ou centro)
  property var menuScreen: null

  // atalho do centro (clique direito em Mudo/Mic/Bluetooth): o centro fecha e o
  // menu desce da barra do mesmo monitor
  function openFromCenter(menu) {
    root.menuScreen = root.centerScreen ?? root.focusedScreen;
    notifCenter.close();
    menu.open = true;
  }

  // ---- per-screen: barra + moldura + tooltip + menus + exclusoes ----
  Variants {
    model: Quickshell.screens
    delegate: Component {
      Scope {
        id: scr
        required property var modelData

        // painel pedido pelo teclado: so o monitor focado abre
        Connections {
          target: root
          function onPanelRequested(name) {
            if (scr.modelData !== root.focusedScreen)
              return;
            const menu = { audio: audioMenu, bluetooth: btMenu, network: netMenu, displays: displayMenu }[name];
            scr.closeMenusExcept(menu);
            if (menu === audioMenu || menu === btMenu || menu === displayMenu)
              root.menuScreen = scr.modelData;
            menu.toggle();
          }
        }

        // um popup por vez: abrir um fecha os outros (e o tooltip)
        // so os desta tela: o outro monitor pode ter o seu painel aberto
        function closeMenusExcept(keep) {
          hoverTip.hide();
          for (const m of [notifCenter, netMenu, trayMenu, audioMenu, btMenu, displayMenu]) {
            if (m !== keep && m.screen === scr.modelData)
              m.close();
          }
        }

        Bar {
          screen: scr.modelData
          tip: hoverTip
          onTrayMenuRequested: (item, pos) => {
            scr.closeMenusExcept(trayMenu);
            trayMenu.show(item, pos);
          }
          onNetMenuRequested: {
            scr.closeMenusExcept(netMenu);
            netMenu.toggle();
          }
          onPowerMenuRequested: {
            scr.closeMenusExcept(null);
            session.toggle();
          }
          onNotifCenterRequested: {
            scr.closeMenusExcept(null);
            root.centerScreen = scr.modelData;
            notifCenter.toggle();
          }
          onAudioMenuRequested: {
            scr.closeMenusExcept(audioMenu);
            root.menuScreen = scr.modelData;
            audioMenu.toggle();
          }
        }

        // Moldura de janela unica: filetes + dobras inferiores num so Shape.
        EdgeFrame {
          screen: scr.modelData
        }

        TipWindow {
          id: hoverTip
          screen: scr.modelData
        }

        NetMenu {
          id: netMenu
          screen: scr.modelData
        }
        TrayMenu {
          id: trayMenu
          screen: scr.modelData
        }

        EdgeExclusions {
          screen: scr.modelData
        }
      }
    }
  }

  // tela de bloqueio: uma superficie por monitor (IPC "lock")
  Lock {
    id: lock
  }

  // agente polkit (pedidos de senha do sistema) no monitor focado
  PolkitDialog {
    wantScreen: root.focusedScreen
  }

  // seletor de wallpaper (atalho "wallpaper") no monitor focado
  WallpaperPicker {
    id: wallpaperPicker
    wantScreen: root.focusedScreen
  }

  // cheatsheet (atalho "cheatsheet", SUPER+F1) no monitor focado
  Cheatsheet {
    id: cheatsheet
    wantScreen: root.focusedScreen
  }

  // overview dos workspaces (atalho "overview", SUPER+A) no monitor focado
  Overview {
    id: overview
    wantScreen: root.focusedScreen
  }

  // captura e gravacao (atalhos "capture", "capture-screen", "record"; Print)
  Capture {
    id: capture
    screen: root.focusedScreen
  }

  // tela de sessao (atalho "session", SUPER+CTRL+P; botao de energia da barra)
  Session {
    id: session
    screen: root.focusedScreen
  }

  // mini-player no canto inferior esquerdo (atalho "media", SUPER+CTRL+M)
  MediaPlayer {
    id: mediaPlayer
    screen: root.focusedScreen
  }

  // ---- single-instance (segue o foco): launcher + OSD + notificacoes ----
  Launcher {
    id: launcher
    wantScreen: root.focusedScreen
  }

  Osd {
    id: osd
    wantScreen: root.focusedScreen
  }

  NotifCenter {
    id: notifCenter
    wantScreen: root.centerScreen ?? root.focusedScreen
    onAudioRequested: root.openFromCenter(audioMenu)
    onBluetoothRequested: root.openFromCenter(btMenu)
  }

  // mixer e Bluetooth: instancia unica, no monitor de onde foram abertos
  AudioMenu {
    id: audioMenu
    wantScreen: root.menuScreen ?? root.focusedScreen
  }
  BtMenu {
    id: btMenu
    wantScreen: root.menuScreen ?? root.focusedScreen
  }
  DisplayMenu {
    id: displayMenu
    wantScreen: root.menuScreen ?? root.focusedScreen
  }

  // com o centro aberto os toasts somem (ele ja mostra tudo)
  NotifToasts {
    id: toasts
    screen: root.focusedScreen
    suppress: notifCenter.open
  }

  // eventos de audio/brilho -> OSD (a mesma janela serve os tres)
  Connections {
    target: Audio
    function onSinkShown(pct, muted, icon) {
      osd.show(pct, muted, icon);
    }
    function onSourceShown(pct, muted, icon) {
      osd.show(pct, muted, icon);
    }
  }
  Connections {
    target: Brightness
    function onShown(pct, icon) {
      osd.show(pct, false, icon);
    }
  }
  // Caps/Num/Fn Lock -> OSD no modo tecla
  Connections {
    target: LockKeys
    function onToggled(key, on) {
      if (key === "caps")
        osd.showKey(Icons.capsLock, "Caps Lock", on);
      else if (key === "num")
        osd.showKey(Icons.numLock, "Num Lock", on);
      else
        osd.showKey(Icons.fnLock, "Fn Lock", on);
    }
  }

  // Atalhos do Hyprland: hl.dsp.global("quickshell:<name>") no keybindings.lua.
  // Sem processo por tecla (o exec de `qs ipc call` abria um) e da acesso ao
  // soltar a tecla (onReleased). O IPC abaixo fica p/ scripts e hypridle.
  GlobalShortcut {
    name: "launcher"
    description: "Launcher: apps"
    onPressed: launcher.toggle("")
  }
  GlobalShortcut {
    name: "clipboard"
    description: "Launcher: clipboard"
    onPressed: launcher.toggle("#")
  }
  GlobalShortcut {
    name: "emoji"
    description: "Launcher: emoji"
    onPressed: launcher.toggle(":")
  }
  GlobalShortcut {
    name: "kaomoji"
    description: "Launcher: kaomoji"
    onPressed: launcher.toggle(";")
  }
  GlobalShortcut {
    name: "notifs"
    description: "Centro de notificacoes"
    onPressed: {
      root.centerScreen = null;
      notifCenter.toggle();
    }
  }
  GlobalShortcut {
    name: "lock"
    description: "Bloquear a tela"
    onPressed: lock.lock()
  }
  GlobalShortcut {
    name: "media"
    description: "Player de midia"
    onPressed: mediaPlayer.toggle()
  }
  GlobalShortcut {
    name: "overview"
    description: "Overview dos workspaces"
    onPressed: overview.toggle()
  }
  GlobalShortcut {
    name: "cheatsheet"
    description: "Atalhos"
    onPressed: cheatsheet.toggle()
  }
  GlobalShortcut {
    name: "wallpaper"
    description: "Seletor de wallpaper"
    onPressed: wallpaperPicker.toggle()
  }
  // Paineis da barra (SUPER+CTRL+A/B/I/T): o Scope do monitor focado abre
  signal panelRequested(string name)
  GlobalShortcut {
    name: "audio"
    description: "Mixer de audio"
    onPressed: root.panelRequested("audio")
  }
  GlobalShortcut {
    name: "bluetooth"
    description: "Bluetooth"
    onPressed: root.panelRequested("bluetooth")
  }
  GlobalShortcut {
    name: "network"
    description: "Rede"
    onPressed: root.panelRequested("network")
  }
  GlobalShortcut {
    name: "displays"
    description: "Monitores"
    onPressed: root.panelRequested("displays")
  }
  GlobalShortcut {
    name: "capture"
    description: "Captura: escolher regiao, janela ou tela"
    onPressed: capture.start("shot")
  }
  GlobalShortcut {
    name: "capture-screen"
    description: "Captura: tela inteira na hora"
    onPressed: capture.quick()
  }
  GlobalShortcut {
    name: "record"
    description: "Gravar tela (de novo, para)"
    onPressed: Recorder.replaying ? Recorder.saveReplay() : (Recorder.recording ? Recorder.stop() : capture.start("record"))
  }
  GlobalShortcut {
    name: "record-pause"
    description: "Pausar/retomar gravacao"
    onPressed: Recorder.togglePause()
  }
  GlobalShortcut {
    name: "session"
    description: "Sessao (bloquear, dormir, desligar...)"
    onPressed: session.toggle()
  }

  // Notificacoes pelo teclado (SUPER+, e SUPER+SHIFT+,)
  GlobalShortcut {
    name: "notif-last"
    description: "Abrir ou dispensar a ultima notificacao"
    onPressed: {
      const n = Notifs.popups[0] ?? Notifs.history[0];
      if (!n)
        return;
      if (n.defaultAction)
        n.activate();
      else
        n.dismiss();
    }
  }
  GlobalShortcut {
    name: "notif-clear"
    description: "Limpar todas as notificacoes"
    onPressed: Notifs.clearAll()
  }

  // Sistema (SUPER+CTRL no Hyprland, ou `eco toggle <x>` pelo IPC "system"): alterna e
  // mostra no OSD, como o Fn Lock. Atalho e IPC chamam as mesmas funcoes.
  function toggleDnd() {
    Notifs.toggleDnd();
    osd.showKey(Notifs.dnd ? Icons.bellSlash : Icons.bell, "Não perturbe", Notifs.dnd);
    return Notifs.dnd;
  }
  function toggleCaffeine() {
    Caffeine.toggle();
    osd.showKey(Icons.coffee, "Cafeína", Caffeine.on);
    return Caffeine.on;
  }
  function toggleNightLight() {
    const next = !NightLight.on; // o hyprsunset responde assincrono
    NightLight.toggle();
    osd.showKey(Icons.moon, "Luz noturna", next);
    return next;
  }
  GlobalShortcut {
    name: "dnd"
    description: "Nao perturbe"
    onPressed: root.toggleDnd()
  }
  GlobalShortcut {
    name: "caffeine"
    description: "Cafeina"
    onPressed: root.toggleCaffeine()
  }
  GlobalShortcut {
    name: "nightlight"
    description: "Luz noturna"
    onPressed: root.toggleNightLight()
  }
  // Volume, mic, brilho e midia (teclas XF86 no keybindings.lua, repetindo e com a tela
  // travada): a shell muda direto (PipeWire, MPRIS; brilho pelo brightnessctl), sem o
  // sh + wpctl/playerctl + qs ipc que cada repeticao da tecla abria.
  GlobalShortcut {
    name: "volume-up"
    description: "Volume +"
    onPressed: Audio.stepSink(5)
  }
  GlobalShortcut {
    name: "volume-down"
    description: "Volume -"
    onPressed: Audio.stepSink(-5)
  }
  GlobalShortcut {
    name: "volume-mute"
    description: "Mudo"
    onPressed: Audio.toggleSinkMute()
  }
  GlobalShortcut {
    name: "mic-up"
    description: "Microfone +"
    onPressed: Audio.stepSource(5)
  }
  GlobalShortcut {
    name: "mic-down"
    description: "Microfone -"
    onPressed: Audio.stepSource(-5)
  }
  GlobalShortcut {
    name: "mic-mute"
    description: "Microfone mudo"
    onPressed: Audio.toggleSourceMute()
  }
  GlobalShortcut {
    name: "brightness-up"
    description: "Brilho +"
    onPressed: Brightness.step("5%+")
  }
  GlobalShortcut {
    name: "brightness-down"
    description: "Brilho -"
    onPressed: Brightness.step("5%-")
  }
  GlobalShortcut {
    name: "brightness-max"
    description: "Brilho maximo"
    onPressed: Brightness.step("100%")
  }
  GlobalShortcut {
    name: "brightness-min"
    description: "Brilho minimo"
    onPressed: Brightness.step("1%")
  }
  GlobalShortcut {
    name: "media-play"
    description: "Tocar/pausar"
    onPressed: Media.togglePlaying()
  }
  GlobalShortcut {
    name: "media-next"
    description: "Proxima"
    onPressed: Media.next()
  }
  GlobalShortcut {
    name: "media-prev"
    description: "Anterior"
    onPressed: Media.previous()
  }

  // bind em Caps_Lock/Num_Lock sem consumir a tecla: so avisa p/ reler os LEDs.
  // O bind e `release = true`: o Hyprland manda o global como *released*, nao pressed.
  GlobalShortcut {
    name: "lockkeys"
    description: "OSD de Caps/Num Lock"
    onReleased: LockKeys.check()
  }

  // Scripts chamam:  eco shell <target> <funcao>   (~/eco/bin/eco-shell; nunca `qs ipc` direto)
  // eco shell launcher toggle | calc | emoji | kaomoji | clip | windows (abre ja no modo)
  IpcHandler {
    target: "launcher"
    function toggle(): void {
      launcher.toggle("");
    }
    function calc(): void {
      launcher.toggle("=");
    }
    function emoji(): void {
      launcher.toggle(":");
    }
    function kaomoji(): void {
      launcher.toggle(";");
    }
    function clip(): void {
      launcher.toggle("#");
    }
    function windows(): void {
      launcher.toggle("@");
    }
  }

  // eco shell notifs toggle | clear | dnd | sound
  IpcHandler {
    target: "notifs"
    function toggle(): void {
      root.centerScreen = null;
      notifCenter.toggle();
    }
    function clear(): void {
      Notifs.clearAll();
    }
    function dnd(): void {
      Notifs.toggleDnd();
    }
    function sound(): void {
      Notifs.toggleSound();
    }
  }

  IpcHandler {
    target: "osd"
    function showBright(): void {
      Brightness.showOsd();
    }
    function showMic(): void {
      Audio.showMic();
    }
  }

  // eco toggle dnd|caffeine|nightlight -> devolve o estado novo
  IpcHandler {
    target: "system"
    function dnd(): bool {
      return root.toggleDnd();
    }
    function caffeine(): bool {
      return root.toggleCaffeine();
    }
    function nightlight(): bool {
      return root.toggleNightLight();
    }
  }

  // eco shell time sync: after_sleep_cmd do hypridle (relogio parado apos suspend)
  IpcHandler {
    target: "time"
    function sync(): void {
      Time.sync();
    }
  }
}
