pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import "Displays.js" as L

// Monitores (painel menus/DisplayMenu, SUPER+CTRL+T). O painel edita `draft`; Aplicar
// manda as regras ao vivo (hyprctl eval, hl.monitor) e abre 10 s para confirmar: sem
// Manter, volta sozinho (tela preta ou taxa que o monitor nao aguenta). Manter grava
// ~/.local/state/eco/monitors.{json,lua}; o hypr/modules/monitors.lua carrega o .lua.
// Le o `hyprctl -j monitors all` so com o painel aberto (e ao (des)conectar um monitor).
Singleton {
  id: root

  property bool watching: false       // painel aberto
  property var live: []               // estado real
  property var draft: []              // editado no painel
  property int sel: 0
  property var before: null           // estado antes de aplicar (Desfazer)
  property int countdown: 0           // > 0 = esperando Manter
  property string error: ""
  readonly property bool dirty: !L.same(draft, live)
  readonly property var current: draft[sel] ?? null
  readonly property int activeCount: draft.filter(L.active).length

  readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/theme/"

  onWatchingChanged: {
    if (watching)
      refresh();
  }

  function refresh() {
    reader.running = false;
    reader.running = true;
  }

  function edit(i, patch) {
    const d = draft.slice();
    d[i] = Object.assign({}, d[i], patch);
    draft = d;
  }
  function setResolution(i, w, h) {
    const d = draft.slice();
    d[i] = L.withResolution(d[i], w, h);
    draft = d;
  }
  // monitor (re)ligado ou que deixou de espelhar: encosta nos outros
  function setEnabled(i, on) {
    edit(i, { disabled: !on, mirror: "" });
    if (on) {
      const p = L.place(draft, i, 1e6, 0);
      edit(i, { x: p.x, y: p.y });
    }
  }
  function setMirror(i, name) {
    edit(i, { mirror: name });
    if (name === "") {
      const p = L.place(draft, i, 1e6, 0);
      edit(i, { x: p.x, y: p.y });
    }
  }
  // arraste: onde o monitor encaixa se soltar em (x, y); thr = distancia do snap (px logicos)
  function placeAt(i, x, y, thr) {
    return L.place(draft, i, Math.round(x), Math.round(y), thr);
  }
  function sides(i) {
    return L.sides(draft, i);
  }
  function alignments(i) {
    return L.alignments(draft, i);
  }
  function size(m) {
    return L.size(m);
  }
  function resolutions(m) {
    return L.resolutions(m);
  }
  function rates(m) {
    return L.rates(m);
  }
  function reset() {
    draft = live;
  }

  function run(mons) {
    error = "";
    applier.command = ["hyprctl", "eval", L.script(mons)];
    applier.running = true;
  }
  function apply() {
    if (!dirty || countdown > 0)
      return;
    before = live;
    draft = L.normalize(draft);
    run(draft);
    countdown = 10;
    tick.restart();
  }
  function keep() {
    tick.stop();
    countdown = 0;
    before = null;
    let saved = {};
    try {
      saved = JSON.parse(json.text() || "{}");
    } catch (e) {}
    saved = L.merge(saved, draft);   // = live depois da releitura; Manter rapido nao grava o antigo
    json.setText(JSON.stringify(saved, null, 2) + "\n");
    lua.setText(L.luaFile(saved));
  }
  function revert() {
    tick.stop();
    countdown = 0;
    if (before)
      run(before);
    before = null;
  }

  Timer {
    id: tick
    interval: 1000
    repeat: true
    onTriggered: {
      root.countdown--;
      if (root.countdown <= 0)
        root.revert();
    }
  }

  Process {
    id: reader
    command: ["hyprctl", "-j", "monitors", "all"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          root.live = L.parse(JSON.parse(text));
          root.draft = root.live;
          root.sel = Math.min(root.sel, Math.max(0, root.draft.length - 1));
        } catch (e) {}
      }
    }
  }

  Process {
    id: applier
    stdout: StdioCollector {
      onStreamFinished: {
        const t = text.trim();
        if (t !== "" && t !== "ok")
          root.error = t.replace(/^error: /, "");
      }
    }
    onExited: settle.restart()
  }
  // o Hyprland ajusta (escala que nao divide, modo inexistente): le o resultado
  Timer {
    id: settle
    interval: 400
    onTriggered: root.refresh()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (root.watching && root.countdown === 0 && (event.name === "monitoraddedv2" || event.name === "monitorremovedv2" || event.name === "configreloaded"))
        settle.restart();
    }
  }

  FileView {
    id: json
    path: root.dir + "monitors.json"
    printErrors: false
    atomicWrites: true
  }
  FileView {
    id: lua
    path: root.dir + "monitors.lua"
    printErrors: false
    atomicWrites: true
  }
}
