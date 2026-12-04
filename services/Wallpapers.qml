pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.components
import "WallpaperModel.js" as Model

// Wallpapers p/ o navegador: varredura recursiva de Config.wallpaperDir (ou da raiz
// escolhida) com miniatura em cache (scripts/wall-scan.sh). A arvore e os filtros sao
// logica pura em WallpaperModel.js.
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
//
// Navegacao: rootDir/dirMode/sidebar persistem; cwd e filtros sao da sessao. Em
// "folders" o escopo e a subarvore do cwd; em "all" e a raiz inteira. Filtros valem
// para a grade, para os chips de resolucao e para o aleatorio.
Singleton {
  id: root

  // ---- navegacao e filtros ----
  property string rootDir: ShellState.wallRoot !== "" ? ShellState.wallRoot : Config.wallpaperDir
  property string cwd: ""           // relativo a rootDir ("" = raiz)
  property string dirMode: "folders" // folders | all
  property string kind: "all"       // all | image | video
  property var resolutions: []      // chaves "1366x768" (uniao)
  property string query: ""
  property var items: []            // Item[] da ultima varredura
  property var index: ({})          // arvore construida a partir de items
  property var pendingItems: []
  property string scanRoot: ""
  property bool scanning: false
  property string error: ""
  property bool primed: false       // ja terminou 1 varredura (depois, a grade so troca no fim)
  property bool restartPending: false
  property int lineBatch: 0

  readonly property var filtered: Model.filterItems(scopeItems(), { kind: kind, query: query, resolutions: resolutions })
  readonly property var resolutionOptions: Model.resolutionOptions(
    Model.filterItems(scopeItems(), { kind: kind, query: query }), resolutions)
  readonly property var results: Model.results(index, {
    cwd: cwd, mode: dirMode, kind: kind, query: query, resolutions: resolutions
  })
  readonly property int total: items.length
  readonly property bool filterActive: kind !== "all" || query !== "" || resolutions.length > 0

  function scopeItems() {
    return Model.scopeItems(index, { cwd: cwd, mode: dirMode });
  }
  function resetFilters() {
    kind = "all";
    resolutions = [];
    query = "";
  }
  function setRoot(path) {
    const clean = String(path).replace(/\/+$/, "") || "/";
    if (clean === rootDir)
      return;
    ShellState.wallRoot = clean;
    rootDir = clean;
    cwd = "";
    resetFilters();
    error = "";
    items = [];
    index = ({});
    pendingItems = [];
    primed = false;
    refresh();
  }
  function enter(rel) {
    if (index[rel])
      cwd = rel;
  }
  function up() {
    cwd = Model.parentRel(cwd);
  }
  function setMode(m) {
    dirMode = m === "all" ? "all" : "folders";
    ShellState.wallMode = dirMode;
  }
  function toggleResolution(key) {
    resolutions = resolutions.indexOf(key) >= 0 ? resolutions.filter(k => k !== key) : resolutions.concat([key]);
  }
  function addResolution(text) {
    const r = Model.parseResolution(text);
    if (!r)
      return false;
    if (resolutions.indexOf(r.key) < 0)
      resolutions = resolutions.concat([r.key]);
    return true;
  }
  function clearResolutions() {
    resolutions = [];
  }
  function bytesText(n) {
    return Model.formatBytes(n);
  }
  function durationText(n) {
    return Model.formatDuration(n);
  }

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
  readonly property bool loading: scanning
  readonly property string unit: "qs-wallvideo"

  property bool restored: false

  function startScan() {
    pendingItems = [];
    lineBatch = 0;
    scanRoot = rootDir;
    error = "";
    scanning = true;
    listProc.command = ["bash", Quickshell.shellPath("scripts/wall-scan.sh"), "-j", "4", rootDir];
    listProc.running = true;
    queryProc.running = false;
    queryProc.running = true;
  }
  function refresh() {
    if (restartPending)
      return;
    if (listProc.running) {
      restartPending = true;
      listProc.running = false;
    } else {
      startScan();
    }
  }
  function publish() {
    items = pendingItems.slice().sort((a, b) => Model.naturalCompare(a.rel, b.rel));
    index = Model.buildIndex(items);
  }
  // linha: rel thumb kind mtime bytes w h duration codec fps bitrate
  function addLine(line) {
    if (scanRoot !== rootDir)
      return;
    const it = Model.parseLine(line, scanRoot);
    if (!it)
      return;
    pendingItems.push(it);
    if (!primed && ++lineBatch >= 25) {
      lineBatch = 0;
      items = pendingItems.slice();
      index = Model.buildIndex(items);
    }
  }
  function finishScan(code) {
    scanning = false;
    if (scanRoot !== rootDir)
      return;
    // raiz sumiu: volta para a pasta padrao (se ela tambem sumiu, so avisa)
    if (code === 2) {
      const missing = scanRoot;
      error = "Pasta não encontrada: " + missing;
      if (rootDir !== Config.wallpaperDir) {
        setRoot(Config.wallpaperDir);
        error = "Pasta não encontrada: " + missing;
      }
      return;
    }
    if (code === 3) {
      error = "Faltam magick, ffmpeg ou ffprobe para gerar as miniaturas.";
      return;
    }
    publish();
    primed = true;
    if (cwd !== "" && !index[cwd])
      cwd = "";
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

  // imagem aleatoria (diferente da atual) em cada tela escolhida; respeita os filtros
  function random(output) {
    const pool = filtered.filter(i => !i.video);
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

  Process {
    id: listProc
    stdout: SplitParser {
      onRead: line => root.addLine(line)
    }
    onExited: code => {
      if (root.restartPending) {
        root.restartPending = false;
        root.startScan();
        return;
      }
      root.finishScan(code);
    }
  }

  // Estado persistido chega depois do Component.onCompleted: aplica uma vez.
  property bool stateApplied: false
  function applyState() {
    if (stateApplied || !ShellState.ready)
      return;
    stateApplied = true;
    rootDir = ShellState.wallRoot !== "" ? ShellState.wallRoot : Config.wallpaperDir;
    dirMode = ShellState.wallMode === "all" ? "all" : "folders";
    restore();
  }
  Connections {
    target: ShellState
    function onReadyChanged() { root.applyState(); }
  }
  Component.onCompleted: applyState()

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
