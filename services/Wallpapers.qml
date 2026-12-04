pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.components

// Wallpapers p/ o seletor: imagens e videos de Config.wallpaperDir com miniatura
// em cache (scripts/wall-thumbs.sh, so roda quando o seletor abre).
// - Imagem: Config.wallpaperApply (awww); o awww-daemon restaura no boot sozinho.
// - Video: Config.wallpaperVideoPlayer via scripts/wall-video.sh numa unidade
//   transiente do systemd (qs-wallvideo): sobrevive a reload da shell, fica
//   salvo no ShellState e volta quando a shell inicia.
// Aplicar um para o outro. Caminhos vao como argumento (nunca dentro do sh -c).
// Na bateria o video pausa no quadro atual (se ShellState.wallpaperPauseOnBattery,
// "Pausar na bateria" no seletor) e retoma na tomada: pelo socket de controle
// do player (wall-video.sh pause|resume), sem matar o processo.
// Opcoes do seletor (ShellState.wall*): transicao, duracao e ajuste das imagens, uma
// tela so ou todas (imagem: awww -o; video: um por vez, nas telas escolhidas) e a troca
// automatica (imagem aleatoria por tela a cada N min; para enquanto toca video).
Singleton {
  id: root

  property var items: []            // {path, name, thumb, video}
  property var images: ({})         // tela -> imagem do awww (awww query + o que aplicamos)
  property string image: ""         // ultima imagem aplicada (de onde o tema Wallpaper tira as cores)
  readonly property string video: ShellState.wallpaperVideo
  // telas do video agora ([] salvo = todas)
  readonly property var videoOutputs: video === "" ? [] : (ShellState.wallpaperVideoOutputs.length > 0 ? ShellState.wallpaperVideoOutputs : screenNames())
  readonly property string current: video !== "" ? video : image

  function screenNames() {
    return Quickshell.screens.map(s => s.name);
  }
  // o que aparece numa tela ("" = em qualquer uma: para marcar na grade com "Todas")
  function shownOn(output) {
    if (output === "")
      return Object.values(images).concat(video !== "" ? [video] : []);
    return [videoOutputs.indexOf(output) >= 0 ? video : (images[output] ?? "")];
  }
  readonly property bool pauseOnBattery: ShellState.wallpaperPauseOnBattery
  readonly property bool paused: video !== "" && pauseOnBattery && Battery.onBattery
  readonly property bool audio: ShellState.wallpaperVideoAudio   // atalho "Som do video"
  // imagem de onde o eco tira as cores no tema Wallpaper (video: a miniatura do cache;
  // so conhecida depois que o seletor listou os arquivos)
  readonly property string colorSource: video === "" ? image : ((items.find(i => i.path === video) ?? {}).thumb ?? "").replace(/^file:\/\//, "")
  signal applied   // escolhido no seletor (o Eco regenera as cores se o tema for Wallpaper)

  // mpvpaper troca ao vivo (trilha aid pelo socket); gslapper nao tem comando de
  // audio: reinicia o player (o video recomeca)
  function toggleAudio() {
    ShellState.wallpaperVideoAudio = !ShellState.wallpaperVideoAudio;
    if (video === "")
      return;
    if (Config.wallpaperVideoPlayer === "mpvpaper")
      Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/wall-video.sh"), "audio", ShellState.wallpaperVideoAudio ? "on" : "off"]);
    else
      startVideo(video, true);
  }

  onPausedChanged: sendPause()
  function sendPause() {
    Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/wall-video.sh"), paused ? "pause" : "resume"]);
  }
  function togglePauseOnBattery() {
    ShellState.wallpaperPauseOnBattery = !ShellState.wallpaperPauseOnBattery;
  }
  // video novo comecando ja na bateria: o socket do player demora a aparecer
  Timer {
    id: pauseLater
    interval: 2000
    onTriggered: {
      if (root.paused)
        root.sendPause();
    }
  }
  readonly property bool loading: listProc.running
  readonly property string unit: "qs-wallvideo"

  property var pending: []
  property bool primed: false       // ja listou 1x (depois, a grade so troca no fim)
  property bool restored: false

  function refresh() {
    pending = [];
    listProc.running = false;
    listProc.running = true;
    queryProc.running = false;
    queryProc.running = true;
  }

  // output "" = todas as telas
  function apply(it, output) {
    output = output ?? "";
    const outs = output === "" ? [] : [output];
    if (it.video) {
      ShellState.wallpaperVideo = it.path;
      ShellState.wallpaperVideoOutputs = outs;
      startVideo(it.path, true);
      applied();
      return;
    }
    // imagem numa tela que tinha video: o video segue so nas outras
    const left = video === "" ? [] : videoOutputs.filter(o => output !== "" && o !== output);
    if (video !== "" && left.length === 0) {
      ShellState.wallpaperVideo = "";
      ShellState.wallpaperVideoOutputs = [];
      Quickshell.execDetached(["systemctl", "--user", "stop", unit]);
    } else if (video !== "" && left.length !== videoOutputs.length) {
      ShellState.wallpaperVideoOutputs = left;
      startVideo(video, true);
    }
    awwwImg(it.path, outs);
    image = it.path;
    applied();
  }

  function awwwImg(path, outs) {
    const cmd = Config.wallpaperApply.concat(["--transition-type", ShellState.wallTransition, "--transition-duration", String(ShellState.wallDuration), "--resize", ShellState.wallResize, "--fill-color", String(Theme.surface).replace("#", "").slice(-6) + "ff"]);
    if (outs.length > 0)
      cmd.push("-o", outs.join(","));
    Quickshell.execDetached(cmd.concat([path]));
    const m = Object.assign({}, images);
    for (const o of outs.length > 0 ? outs : screenNames())
      m[o] = path;
    images = m;
  }

  // imagem aleatoria (diferente da atual) em cada tela escolhida
  function random(output) {
    const pool = items.filter(i => !i.video);
    if (pool.length === 0)
      return;
    const outs = (output ?? "") === "" ? screenNames() : [output];
    if (video !== "" && videoOutputs.some(o => outs.indexOf(o) >= 0)) {
      ShellState.wallpaperVideo = "";
      ShellState.wallpaperVideoOutputs = [];
      Quickshell.execDetached(["systemctl", "--user", "stop", unit]);
    }
    for (const o of outs) {
      const others = pool.filter(i => i.path !== images[o]);
      const pick = (others.length > 0 ? others : pool)[Math.floor(Math.random() * (others.length > 0 ? others.length : pool.length))];
      awwwImg(pick.path, [o]);
      image = pick.path;
    }
    applied();
  }

  // troca automatica: so com imagem (video tocando = parada)
  Timer {
    id: slideshow
    interval: Math.max(1, ShellState.wallSlideshow) * 60000
    repeat: true
    running: ShellState.ready && ShellState.wallSlideshow > 0 && root.video === ""
    onRunningChanged: {
      if (running && !root.primed && !listProc.running)
        root.refresh();
    }
    onTriggered: root.random("")
  }

  // replace: troca o que estiver tocando; senao (partida) so sobe se nao houver nada.
  // Um player por tela ($0 = script, depois player, arquivo, som 0|1 e as saidas).
  function startVideo(path, replace) {
    const pre = replace ? "systemctl --user stop " + unit + " 2>/dev/null; " : "systemctl --user is-active --quiet " + unit + " && exit 0; ";
    const run = "exec systemd-run --user --unit=" + unit + " --collect --quiet sh \"$0\" \"$@\"";
    const outs = ShellState.wallpaperVideoOutputs.length > 0 ? ShellState.wallpaperVideoOutputs.filter(o => screenNames().indexOf(o) >= 0) : screenNames();
    Quickshell.execDetached(["sh", "-c", pre + run, Quickshell.shellPath("scripts/wall-video.sh"), Config.wallpaperVideoPlayer, path, audio ? "1" : "0"].concat(outs.length > 0 ? outs : screenNames()));
    pauseLater.restart();
  }

  // partida: o video salvo volta (espera o state.json ser lido)
  function restore() {
    if (restored || !ShellState.ready)
      return;
    restored = true;
    if (video !== "")
      startVideo(video, false);
  }
  Connections {
    target: ShellState
    function onReadyChanged() {
      root.restore();
    }
  }
  Component.onCompleted: restore()

  Process {
    id: listProc
    command: ["sh", Quickshell.shellPath("scripts/wall-thumbs.sh"), Config.wallpaperDir]
    stdout: SplitParser {
      // caminho<TAB>miniatura<TAB>image|video
      onRead: line => {
        const f = line.split("\t");
        if (f.length < 3)
          return;
        root.pending.push({
          path: f[0],
          name: f[0].slice(f[0].lastIndexOf("/") + 1).replace(/\.[^.]+$/, ""),
          thumb: "file://" + f[1],
          video: f[2] === "video"
        });
        // 1a vez (miniaturas sendo geradas): a grade enche conforme saem
        if (!root.primed)
          root.items = root.pending.slice();
      }
    }
    // depois, a lista nova (com remocoes) entra inteira no fim: reabrir nao pisca vazio
    onExited: {
      root.items = root.pending.slice();
      root.primed = true;
    }
  }

  // a imagem atual ja na partida: a 1a abertura ja seleciona e rola ate ela
  Process {
    id: queryProc
    command: ["awww", "query"]
    running: true
    stdout: StdioCollector {
      // ": eDP-1: 1366x768, scale: 1, currently displaying: image: /caminho.jpg" (uma por tela)
      onStreamFinished: {
        const m = {};
        for (const l of text.split("\n")) {
          const r = /^: ([^:]+): .*image: (.+)$/.exec(l);
          if (r)
            m[r[1]] = r[2].trim();
        }
        root.images = m;
        if (root.image === "")
          root.image = Object.values(m)[0] ?? "";
      }
    }
  }
}
