// Monitores, sem QML: services/Displays.qml importa (`import "Displays.js" as L`) e o Node
// testa o mesmo arquivo (tests/displays-test.js). Um monitor e um objeto simples:
// {name, desc, label, modes:[{w,h,hz}], w, h, hz, x, y, scale, transform, disabled, mirror}
// x/y em pixels logicos (os do Hyprland); w/h/hz o modo; transform 0-7 (1/3/5/7 = de lado).

function round2(v) {
  return Math.round(v * 100) / 100;
}

// `hyprctl -j monitors all` -> lista de monitores. mirrorOf vem pelo id ("0"), nao pelo nome
function parse(json) {
  const byId = {};
  for (const m of json)
    byId[String(m.id)] = m.name;
  return json.map(m => {
    const modes = (m.availableModes || []).map(s => {
      const r = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(s);
      return r ? { w: +r[1], h: +r[2], hz: round2(+r[3]) } : null;
    }).filter(x => x);
    const first = modes[0] || { w: m.width, h: m.height, hz: round2(m.refreshRate) };
    const off = m.disabled || !(m.width > 0);
    return {
      name: m.name,
      desc: m.description || "",
      label: ((m.make || "") + " " + (m.model || "")).trim() || m.name,
      modes: modes,
      w: off ? first.w : m.width,
      h: off ? first.h : m.height,
      hz: off ? first.hz : round2(m.refreshRate),
      x: m.x,
      y: m.y,
      scale: m.scale > 0 ? m.scale : 1,
      transform: m.transform || 0,
      disabled: !!m.disabled,
      mirror: m.mirrorOf && m.mirrorOf !== "none" ? (byId[String(m.mirrorOf)] || m.mirrorOf) : ""
    };
  });
}

// aparece no desenho e entra no encaixe (espelhado ocupa o lugar do outro)
function active(m) {
  return !m.disabled && !m.mirror;
}

// tamanho logico: modo / escala, trocado quando gira de lado
function size(m) {
  const w = Math.round(m.w / m.scale), h = Math.round(m.h / m.scale);
  return m.transform % 2 === 1 ? { w: h, h: w } : { w: w, h: h };
}

// resolucoes sem repetir, da maior para a menor
function resolutions(m) {
  const seen = {}, out = [];
  for (const md of m.modes) {
    const k = md.w + "x" + md.h;
    if (!seen[k]) {
      seen[k] = true;
      out.push({ w: md.w, h: md.h, label: k });
    }
  }
  return out.sort((a, b) => b.w * b.h - a.w * a.h || b.w - a.w);
}

// taxas da resolucao atual, sem repetir, da maior para a menor
function rates(m) {
  const out = [];
  for (const md of m.modes) {
    if (md.w === m.w && md.h === m.h && out.indexOf(md.hz) < 0)
      out.push(md.hz);
  }
  return out.sort((a, b) => b - a);
}

// troca de resolucao: fica com a taxa mais alta dela
function withResolution(m, w, h) {
  const t = Object.assign({}, m, { w: w, h: h });
  const r = rates(t);
  t.hz = r.length > 0 ? r[0] : m.hz;
  return t;
}

function overlaps(a, sa, b, sb) {
  return a.x < b.x + sb.w && b.x < a.x + sa.w && a.y < b.y + sb.h && b.y < a.y + sa.h;
}

// Solto em (x, y): a posicao encostada num lado de outro monitor mais perto do ponto,
// sem sobrepor nenhum. Ao longo do lado alinha pelo comeco, centro ou fim quando passa
// perto (snap, em px logicos). Sem outro monitor ativo: (0, 0).
function place(mons, i, x, y, snap) {
  const s = size(mons[i]);
  const others = mons.filter((o, j) => j !== i && active(o));
  if (others.length === 0)
    return { x: 0, y: 0 };
  const thr = snap === undefined ? 64 : snap;
  const align = (v, start, len, own) => {
    const lo = start - own + 1, hi = start + len - 1;
    v = Math.max(lo, Math.min(hi, v));
    for (const c of [start, start + (len - own) / 2, start + len - own]) {
      if (Math.abs(v - c) <= thr)
        return Math.round(c);
    }
    return Math.round(v);
  };
  let best = null;
  for (const o of others) {
    const so = size(o);
    const cands = [
      { x: o.x - s.w, y: align(y, o.y, so.h, s.h) },
      { x: o.x + so.w, y: align(y, o.y, so.h, s.h) },
      { x: align(x, o.x, so.w, s.w), y: o.y - s.h },
      { x: align(x, o.x, so.w, s.w), y: o.y + so.h }
    ];
    for (const c of cands) {
      if (others.some(p => overlaps(c, s, p, size(p))))
        continue;
      const d = Math.hypot(c.x - x, c.y - y);
      if (!best || d < best.d)
        best = { x: c.x, y: c.y, d: d };
    }
  }
  return best ? { x: best.x, y: best.y } : { x: mons[i].x, y: mons[i].y };
}

// atalhos de posicao (teclado): dos 4 lados de cada outro monitor, alinhado no comeco;
// com um outro so, o rotulo nao repete o nome dele
function sides(mons, i) {
  // on = encosta nesse lado agora (qualquer alinhamento)
  const m = mons[i], s = size(m), out = [];
  const others = mons.filter((o, j) => j !== i && active(o));
  for (const o of others) {
    const so = size(o), of = others.length > 1 ? " de " + o.name : "";
    const ov = m.y < o.y + so.h && o.y < m.y + s.h, oh = m.x < o.x + so.w && o.x < m.x + s.w;
    out.push({ label: "Esquerda" + of, x: o.x - s.w, y: o.y, on: ov && m.x === o.x - s.w });
    out.push({ label: "Direita" + of, x: o.x + so.w, y: o.y, on: ov && m.x === o.x + so.w });
    out.push({ label: "Acima" + of, x: o.x, y: o.y - s.h, on: oh && m.y === o.y - s.h });
    out.push({ label: "Abaixo" + of, x: o.x, y: o.y + so.h, on: oh && m.y === o.y + so.h });
  }
  return out;
}

// alinhamento ao longo do lado que encosta no vizinho: comeco, centro, fim ([] se solto)
function alignments(mons, i) {
  const m = mons[i];
  if (!m || !active(m))
    return [];
  const s = size(m);
  for (const o of mons) {
    if (o === m || !active(o))
      continue;
    const so = size(o);
    const lr = m.x === o.x - s.w || m.x === o.x + so.w;
    const tb = m.y === o.y - s.h || m.y === o.y + so.h;
    if (lr && m.y < o.y + so.h && o.y < m.y + s.h)
      return [{ label: "Topo", x: m.x, y: o.y }, { label: "Centro", x: m.x, y: Math.round(o.y + (so.h - s.h) / 2) }, { label: "Base", x: m.x, y: o.y + so.h - s.h }];
    if (tb && m.x < o.x + so.w && o.x < m.x + s.w)
      return [{ label: "Esquerda", x: o.x, y: m.y }, { label: "Centro", x: Math.round(o.x + (so.w - s.w) / 2), y: m.y }, { label: "Direita", x: o.x + so.w - s.w, y: m.y }];
  }
  return [];
}

// canto de cima a esquerda em (0, 0): coordenada negativa confunde app do XWayland
function normalize(mons) {
  const on = mons.filter(active);
  if (on.length === 0)
    return mons;
  const dx = Math.min(...on.map(m => m.x)), dy = Math.min(...on.map(m => m.y));
  return mons.map(m => Object.assign({}, m, { x: m.x - dx, y: m.y - dy }));
}

// o que importa para saber se mudou (sem modos nem nomes)
function key(m) {
  return [m.name, m.w, m.h, m.hz, m.x, m.y, m.scale, m.transform, m.disabled, m.mirror].join("|");
}
function same(a, b) {
  return a.length === b.length && a.every((m, i) => key(m) === key(b[i]));
}

function luaStr(s) {
  return '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
}

// regra do Hyprland (hl.monitor) para um monitor; output = nome (ao vivo) ou "desc:..." (salvo).
// Ao vivo a regra nova se soma a anterior (campo omitido fica como estava): por isso
// disabled e mirror vao sempre explicitos (mirror = "" desfaz o espelho).
function rule(m, output) {
  if (m.disabled)
    return "hl.monitor({ output = " + luaStr(output) + ", disabled = true })";
  const p = ["output = " + luaStr(output), 'mode = "' + m.w + "x" + m.h + "@" + m.hz.toFixed(2) + '"', 'position = "' + m.x + "x" + m.y + '"', "scale = " + round2(m.scale), "transform = " + m.transform, "disabled = false", "mirror = " + luaStr(m.mirror || "")];
  return "hl.monitor({ " + p.join(", ") + " })";
}

// aplicar ao vivo (hyprctl eval): espelho por ultimo, depois do monitor que ele copia
function script(mons) {
  const order = mons.filter(m => !m.mirror).concat(mons.filter(m => m.mirror));
  return order.map(m => rule(m, m.name)).join("\n");
}

// chave salva: a descricao (segue o monitor em outra porta); sem ela, o nome
function savedKey(m) {
  return m.desc ? "desc:" + m.desc : m.name;
}

// junta o que esta conectado com o que ja estava salvo (monitor ausente nao se perde)
function merge(saved, mons) {
  const out = Object.assign({}, saved || {});
  for (const m of mons)
    out[savedKey(m)] = { name: m.name, w: m.w, h: m.h, hz: m.hz, x: m.x, y: m.y, scale: m.scale, transform: m.transform, disabled: m.disabled, mirror: m.mirror };
  return out;
}

// ~/.local/state/eco/monitors.lua, carregado pelo hypr/modules/monitors.lua
function luaFile(saved) {
  const lines = ["-- Gerado pelo painel de monitores da shell (SUPER+CTRL+T). Apagar = monitores no automatico.", "-- Dados em monitors.json, ao lado."];
  for (const k of Object.keys(saved).sort())
    lines.push(rule(saved[k], k));
  return lines.join("\n") + "\n";
}

if (typeof module !== "undefined")
  module.exports = { parse, active, size, resolutions, rates, withResolution, place, sides, alignments, normalize, same, rule, script, savedKey, merge, luaFile };
