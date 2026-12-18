// Logica pura do navegador de wallpapers. Sem QML: roda no Node (tests/) e no
// Qt QML (services/Wallpapers.qml). Teste: tests/wallpaper-model-test.js.

function numOrNull(s) {
  if (s === undefined || s === null)
    return null;
  const t = String(s).trim();
  if (t === "" || t === "N/A")
    return null;
  const n = Number(t);
  return Number.isFinite(n) ? n : null;
}

function intOrNull(s) {
  const n = numOrNull(s);
  return n === null ? null : Math.trunc(n);
}

function encodePath(p) {
  if (p.indexOf("file://") === 0)
    return p;
  return "file://" + p.split("/").map((seg, i) => i === 0 ? "" : encodeURIComponent(seg)).join("/");
}

function fold(s) {
  return String(s).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}

function naturalCompare(a, b) {
  const sa = String(a);
  const sb = String(b);
  const ca = sa.match(/\d+|\D+/g) || [];
  const cb = sb.match(/\d+|\D+/g) || [];
  const n = Math.min(ca.length, cb.length);
  for (let i = 0; i < n; i++) {
    const x = ca[i];
    const y = cb[i];
    if (/^\d+$/.test(x) && /^\d+$/.test(y)) {
      const nx = Number(x);
      const ny = Number(y);
      if (nx !== ny)
        return nx < ny ? -1 : 1;
    } else {
      const fx = fold(x);
      const fy = fold(y);
      if (fx !== fy)
        return fx < fy ? -1 : 1;
    }
  }
  if (ca.length !== cb.length)
    return ca.length < cb.length ? -1 : 1;
  return sa < sb ? -1 : sa > sb ? 1 : 0;
}

function parseFps(s) {
  if (s === undefined || s === null)
    return null;
  const t = String(s).trim();
  if (t === "" || t === "N/A")
    return null;
  const m = /^(\d+)\/(\d+)$/.exec(t);
  let v;
  if (m) {
    const d = Number(m[2]);
    if (d === 0)
      return null;
    v = Number(m[1]) / d;
  } else {
    v = Number(t);
  }
  if (!Number.isFinite(v) || v < 0)
    return null;
  return Math.round(v * 100) / 100;
}

function parentRel(rel) {
  const i = rel.lastIndexOf("/");
  return i < 0 ? "" : rel.slice(0, i);
}

function ensureFolder(index, rel) {
  if (index[rel])
    return index[rel];
  const node = { rel: rel, name: rel === "" ? "" : rel.slice(rel.lastIndexOf("/") + 1), folders: [], files: [] };
  index[rel] = node;
  if (rel !== "")
    ensureFolder(index, parentRel(rel)).folders.push(rel);
  return node;
}

function buildIndex(items) {
  const index = {};
  ensureFolder(index, "");
  for (const item of items)
    ensureFolder(index, item.dir).files.push(item);
  for (const rel of Object.keys(index)) {
    index[rel].folders.sort(naturalCompare);
    index[rel].files.sort((a, b) => naturalCompare(a.name, b.name));
  }
  return index;
}

function children(index, rel) {
  const node = index[rel];
  if (!node)
    return { folders: [], files: [] };
  return { folders: node.folders.map(r => index[r]), files: node.files.slice() };
}

function descendants(index, rel) {
  const node = index[rel];
  if (!node)
    return [];
  const out = node.files.slice();
  for (const f of node.folders) {
    for (const item of descendants(index, f))
      out.push(item);
  }
  out.sort((a, b) => naturalCompare(a.rel, b.rel));
  return out;
}

function mosaic(index, rel, n) {
  return descendants(index, rel).slice(0, n === undefined ? 4 : n);
}

function results(index, opts) {
  const o = opts || {};
  const mode = o.mode === "all" ? "all" : "folders";
  const cwd = o.cwd || "";
  const matches = filterItems(descendants(index, ""), o);
  if (mode === "all")
    return matches.map(item => ({ t: "file", item: item }));

  const matchIndex = buildIndex(matches);
  const level = children(matchIndex, cwd);
  const out = cwd === "" ? [] : [{ t: "back" }];
  for (const folder of level.folders) {
    const sub = descendants(matchIndex, folder.rel);
    out.push({
      t: "folder",
      rel: folder.rel,
      name: folder.name,
      count: sub.length,
      mosaic: sub.slice(0, 4).map(item => item.thumb),
    });
  }
  for (const item of level.files)
    out.push({ t: "file", item: item });
  return out;
}

function parseResolution(text) {
  const t = String(text === undefined || text === null ? "" : text).trim().replace(/[×*]/g, "x").replace(/\s+/g, "");
  const m = /^(\d+)x(\d+)$/i.exec(t);
  if (!m)
    return null;
  const w = Number(m[1]);
  const h = Number(m[2]);
  if (!Number.isInteger(w) || !Number.isInteger(h) || w <= 0 || h <= 0 || w > 16384 || h > 16384)
    return null;
  return { w: w, h: h, key: w + "x" + h };
}

function resolutionKey(item) {
  return item.w && item.h ? item.w + "x" + item.h : null;
}

function scopeItems(index, opts) {
  const o = opts || {};
  return descendants(index, o.mode === "all" ? "" : (o.cwd || ""));
}

function filterItems(items, opts) {
  const o = opts || {};
  const kind = o.kind || "all";
  const query = fold(o.query || "").trim();
  const keys = new Set((o.resolutions || []).map(r => typeof r === "string" ? r : r && r.key).filter(Boolean));
  return items.filter(item => {
    if (kind !== "all" && item.kind !== kind)
      return false;
    if (query !== "" && fold(item.rel).indexOf(query) < 0)
      return false;
    if (keys.size > 0 && !keys.has(resolutionKey(item)))
      return false;
    return true;
  }).sort((a, b) => naturalCompare(a.rel, b.rel));
}

function resolutionOptions(items, selected) {
  const counts = {};
  for (const item of items) {
    const key = resolutionKey(item);
    if (key)
      counts[key] = (counts[key] || 0) + 1;
  }
  for (const key of selected || []) {
    if (counts[key] === undefined)
      counts[key] = 0;
  }
  return Object.keys(counts).map(key => {
    const parts = key.split("x");
    return { key: key, w: Number(parts[0]), h: Number(parts[1]), count: counts[key] };
  }).sort((a, b) => b.count - a.count || a.w - b.w || a.h - b.h);
}

function formatBytes(n) {
  if (n === null || n === undefined || !Number.isFinite(Number(n)))
    return "—";
  let v = Number(n);
  if (v < 1024)
    return Math.round(v) + " B";
  const units = ["KB", "MB", "GB", "TB"];
  let u = -1;
  do {
    v /= 1024;
    u++;
  } while (v >= 1024 && u < units.length - 1);
  const text = v < 10 ? v.toFixed(1).replace(".", ",") : String(Math.round(v));
  return text + " " + units[u];
}

function formatDuration(s) {
  if (s === null || s === undefined || !Number.isFinite(Number(s)) || Number(s) < 0)
    return "—";
  const total = Math.floor(Number(s));
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const sec = total % 60;
  const pad = v => (v < 10 ? "0" + v : String(v));
  return h > 0 ? h + ":" + pad(m) + ":" + pad(sec) : m + ":" + pad(sec);
}

// rel \t thumb \t kind \t mtime \t bytes \t w \t h \t duration \t codec \t fps \t bitrate
function parseLine(line, root) {
  const f = String(line).split("\t");
  if (f.length < 7)
    return null;
  const rel = f[0];
  const kind = f[2];
  if (rel === "" || f[1] === "" || (kind !== "image" && kind !== "video"))
    return null;
  const mtime = intOrNull(f[3]);
  const bytes = intOrNull(f[4]);
  if (mtime === null || bytes === null)
    return null;

  const slash = rel.lastIndexOf("/");
  const base = slash >= 0 ? rel.slice(slash + 1) : rel;
  const dot = base.lastIndexOf(".");
  const rootClean = String(root).replace(/\/+$/, "");

  return {
    path: rootClean + "/" + rel,
    rel: rel,
    name: dot > 0 ? base.slice(0, dot) : base,
    dir: slash >= 0 ? rel.slice(0, slash) : "",
    thumb: encodePath(f[1]),
    video: kind === "video",
    kind: kind,
    w: intOrNull(f[5]),
    h: intOrNull(f[6]),
    mtime: mtime,
    bytes: bytes,
    duration: numOrNull(f[7]),
    codec: f[8] !== undefined && f[8] !== "" && f[8] !== "N/A" ? f[8] : null,
    fps: parseFps(f[9]),
    bitrate: intOrNull(f[10]),
  };
}

if (typeof module !== "undefined")
  module.exports = { parseLine, parseFps, encodePath, fold, naturalCompare, buildIndex, children, descendants, mosaic, results, parentRel, scopeItems, filterItems, resolutionOptions, parseResolution, resolutionKey, formatBytes, formatDuration, numOrNull, intOrNull };
