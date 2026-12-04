// Logica pura do navegador de wallpapers. Regressao principal: o seletor antigo
// montava nome/tipo no QML e nao tinha dimensao; agora cada linha do scan vira
// um Item completo, com caminho absoluto e thumb em file://.
const test = require("node:test");
const assert = require("node:assert/strict");
const M = require("../services/WallpaperModel.js");

const root = "/mnt/dados/wallpapers";

test("parseLine: imagem com espaco e unicode", () => {
  const line = [
    "coração 日本.jpg",
    "/home/fenyx/.cache/quickshell/wallthumbs/v2/abc-123-456.jpg",
    "image",
    "1700000000",
    "2048",
    "1920",
    "1080",
    "",
    "",
    "",
    "",
  ].join("\t");

  assert.deepEqual(M.parseLine(line, root), {
    path: "/mnt/dados/wallpapers/coração 日本.jpg",
    rel: "coração 日本.jpg",
    name: "coração 日本",
    dir: "",
    thumb: "file:///home/fenyx/.cache/quickshell/wallthumbs/v2/abc-123-456.jpg",
    video: false,
    kind: "image",
    w: 1920,
    h: 1080,
    mtime: 1700000000,
    bytes: 2048,
    duration: null,
    codec: null,
    fps: null,
    bitrate: null,
  });
});

test("parseLine: video com metadados e N/A", () => {
  const line = [
    "sub/深い/clip 1.mp4",
    "/cache/clip.jpg",
    "video",
    "1700000001",
    "5000000",
    "1920",
    "1080",
    "30.5",
    "h264",
    "60000/1001",
    "4500000",
  ].join("\t");

  assert.deepEqual(M.parseLine(line, root), {
    path: "/mnt/dados/wallpapers/sub/深い/clip 1.mp4",
    rel: "sub/深い/clip 1.mp4",
    name: "clip 1",
    dir: "sub/深い",
    thumb: "file:///cache/clip.jpg",
    video: true,
    kind: "video",
    w: 1920,
    h: 1080,
    mtime: 1700000001,
    bytes: 5000000,
    duration: 30.5,
    codec: "h264",
    fps: 59.94,
    bitrate: 4500000,
  });

  const na = ["v.mp4", "/cache/v.jpg", "video", "1", "2", "N/A", "N/A", "N/A", "N/A", "0/0", "N/A"].join("\t");
  const it = M.parseLine(na, root);
  assert.equal(it.w, null);
  assert.equal(it.h, null);
  assert.equal(it.duration, null);
  assert.equal(it.codec, null);
  assert.equal(it.fps, null);
  assert.equal(it.bitrate, null);
});

test("parseLine: linha invalida devolve null", () => {
  assert.equal(M.parseLine("", root), null);
  assert.equal(M.parseLine("a.jpg\t/c.jpg", root), null);
  assert.equal(M.parseLine("a.jpg\t/c.jpg\taudio\t1\t2\t3\t4", root), null);
  assert.equal(M.parseLine("a.jpg\t/c.jpg\timage\tx\t2\t3\t4", root), null);
});

test("parseFps", () => {
  assert.equal(M.parseFps("60000/1001"), 59.94);
  assert.equal(M.parseFps("30000/1001"), 29.97);
  assert.equal(M.parseFps("30/1"), 30);
  assert.equal(M.parseFps("60"), 60);
  assert.equal(M.parseFps("0/0"), null);
  assert.equal(M.parseFps("N/A"), null);
  assert.equal(M.parseFps(""), null);
});

test("encodePath: # e % nao quebram a URL", () => {
  assert.equal(M.encodePath("/tmp/a#b 100%.jpg"), "file:///tmp/a%23b%20100%25.jpg");
  assert.equal(M.encodePath("file:///ja/ok.jpg"), "file:///ja/ok.jpg");
});

test("fold: acento e caixa nao importam", () => {
  assert.equal(M.fold("Coração"), "coracao");
  assert.equal(M.fold("ÁÉÍÓÚ Ç"), "aeiou c");
});

test("naturalCompare: img2 antes de img10", () => {
  const names = ["img10.jpg", "img2.jpg", "IMG1.jpg", "img1.jpg", "a 10.webp", "a 2.webp"];
  assert.deepEqual(names.slice().sort(M.naturalCompare), [
    "a 2.webp",
    "a 10.webp",
    "IMG1.jpg",
    "img1.jpg",
    "img2.jpg",
    "img10.jpg",
  ]);
  assert.ok(M.naturalCompare("img2", "img10") < 0);
  assert.equal(M.naturalCompare("img2", "img2"), 0);
  assert.ok(M.naturalCompare("Coração", "coracao") < 0);
});

function it(rel, extra) {
  const dir = rel.includes("/") ? rel.slice(0, rel.lastIndexOf("/")) : "";
  const base = rel.split("/").pop();
  return Object.assign({
    path: "/r/" + rel,
    rel: rel,
    name: base.replace(/\.[^.]+$/, ""),
    dir: dir,
    thumb: "file:///c/" + rel,
    video: false,
    kind: "image",
    w: 1920,
    h: 1080,
  }, extra || {});
}

test("buildIndex: arvore, children e descendants", () => {
  const items = [
    it("b.jpg"),
    it("a10.jpg"),
    it("a2.jpg"),
    it("sub/c.jpg"),
    it("sub/deep/d.webp"),
    it("sub/deep/e.mp4", { video: true, kind: "video", duration: 1 }),
    it("outro/f.png"),
  ];
  const idx = M.buildIndex(items);

  assert.deepEqual(Object.keys(idx).sort(), ["", "outro", "sub", "sub/deep"]);

  const root = M.children(idx, "");
  assert.deepEqual(root.folders.map(f => f.rel), ["outro", "sub"]);
  assert.deepEqual(root.files.map(f => f.rel), ["a2.jpg", "a10.jpg", "b.jpg"]);
  assert.equal(root.folders[1].name, "sub");

  const sub = M.children(idx, "sub");
  assert.deepEqual(sub.folders.map(f => f.rel), ["sub/deep"]);
  assert.deepEqual(sub.files.map(f => f.rel), ["sub/c.jpg"]);

  const deep = M.children(idx, "sub/deep");
  assert.deepEqual(deep.folders, []);
  assert.deepEqual(deep.files.map(f => f.rel), ["sub/deep/d.webp", "sub/deep/e.mp4"]);

  assert.deepEqual(M.descendants(idx, "sub").map(i => i.rel), [
    "sub/c.jpg",
    "sub/deep/d.webp",
    "sub/deep/e.mp4",
  ]);
  assert.equal(M.descendants(idx, "").length, 7);
  assert.deepEqual(M.children(idx, "nope"), { folders: [], files: [] });
});

test("parentRel", () => {
  assert.equal(M.parentRel("a/b/c.jpg"), "a/b");
  assert.equal(M.parentRel("sub/a.jpg"), "sub");
  assert.equal(M.parentRel("a.jpg"), "");
  assert.equal(M.parentRel(""), "");
});

test("parseResolution: so LxA valido", () => {
  assert.deepEqual(M.parseResolution("1366x768"), { w: 1366, h: 768, key: "1366x768" });
  assert.deepEqual(M.parseResolution(" 1366 X 768 "), { w: 1366, h: 768, key: "1366x768" });
  assert.deepEqual(M.parseResolution("1366*768"), { w: 1366, h: 768, key: "1366x768" });
  assert.deepEqual(M.parseResolution("1366×768"), { w: 1366, h: 768, key: "1366x768" });
  assert.equal(M.parseResolution("1366"), null);
  assert.equal(M.parseResolution("0x768"), null);
  assert.equal(M.parseResolution("-1x768"), null);
  assert.equal(M.parseResolution("12x"), null);
  assert.equal(M.parseResolution("x12"), null);
  assert.equal(M.parseResolution("1366.5x768"), null);
  assert.equal(M.parseResolution("20000x768"), null);
  assert.equal(M.parseResolution(""), null);
});

const sample = [
  it("a.jpg", { w: 1920, h: 1080 }),
  it("sub/b.png", { w: 1366, h: 768 }),
  it("sub/video/c.mp4", { w: 1366, h: 768, kind: "video", video: true }),
  it("outro/d.webp", { w: 3840, h: 2160 }),
  it("outro/Coração.jpg", { w: 1366, h: 768 }),
];

test("filterItems: tipo, busca sem acento e uniao de resolucoes", () => {
  assert.deepEqual(M.filterItems(sample, { kind: "all", query: "", resolutions: [] }).map(i => i.rel), [
    "a.jpg", "outro/Coração.jpg", "outro/d.webp", "sub/b.png", "sub/video/c.mp4",
  ]);
  assert.deepEqual(M.filterItems(sample, { kind: "video", query: "", resolutions: [] }).map(i => i.rel), [
    "sub/video/c.mp4",
  ]);
  assert.deepEqual(M.filterItems(sample, { kind: "all", query: "CORACAO", resolutions: [] }).map(i => i.rel), [
    "outro/Coração.jpg",
  ]);
  assert.deepEqual(M.filterItems(sample, { kind: "all", query: "outro/", resolutions: [] }).map(i => i.rel), [
    "outro/Coração.jpg", "outro/d.webp",
  ]);
  assert.deepEqual(M.filterItems(sample, { kind: "all", query: "", resolutions: ["1366x768"] }).map(i => i.rel), [
    "outro/Coração.jpg", "sub/b.png", "sub/video/c.mp4",
  ]);
  assert.deepEqual(M.filterItems(sample, { kind: "image", query: "", resolutions: ["1366x768", "3840x2160"] }).map(i => i.rel), [
    "outro/Coração.jpg", "outro/d.webp", "sub/b.png",
  ]);
});

test("resolutionOptions: conta o escopo e mantem a selecionada", () => {
  const scope = M.filterItems(sample, { kind: "all", query: "", resolutions: [] });
  assert.deepEqual(M.resolutionOptions(scope, []), [
    { key: "1366x768", w: 1366, h: 768, count: 3 },
    { key: "1920x1080", w: 1920, h: 1080, count: 1 },
    { key: "3840x2160", w: 3840, h: 2160, count: 1 },
  ]);
  assert.deepEqual(M.resolutionOptions(scope, ["2560x1440"]), [
    { key: "1366x768", w: 1366, h: 768, count: 3 },
    { key: "1920x1080", w: 1920, h: 1080, count: 1 },
    { key: "2560x1440", w: 2560, h: 1440, count: 0 },
    { key: "3840x2160", w: 3840, h: 2160, count: 1 },
  ]);
});

test("mosaic: ate 4 descendentes na ordem natural", () => {
  const idx = M.buildIndex(M.filterItems(sample, { kind: "all", query: "", resolutions: [] }));
  assert.deepEqual(M.mosaic(idx, "sub").map(i => i.rel), ["sub/b.png", "sub/video/c.mp4"]);
  assert.deepEqual(M.mosaic(idx, "sub", 1).map(i => i.rel), ["sub/b.png"]);
  assert.deepEqual(M.mosaic(idx, "").map(i => i.rel), [
    "a.jpg", "outro/Coração.jpg", "outro/d.webp", "sub/b.png",
  ]);
  assert.deepEqual(M.mosaic(idx, "nope"), []);
});

test("results: modo pastas mostra pastas e arquivos do nivel", () => {
  const idx = M.buildIndex(sample);
  const root = M.results(idx, { cwd: "", mode: "folders" });
  assert.deepEqual(root.map(e => e.t), ["folder", "folder", "file"]);
  assert.deepEqual(root.filter(e => e.t === "folder").map(e => [e.rel, e.name, e.count]), [
    ["outro", "outro", 2],
    ["sub", "sub", 2],
  ]);
  assert.deepEqual(root[0].mosaic, ["file:///c/outro/Coração.jpg", "file:///c/outro/d.webp"]);
  assert.equal(root[2].item.rel, "a.jpg");

  const sub = M.results(idx, { cwd: "sub", mode: "folders" });
  assert.deepEqual(sub.map(e => e.t), ["back", "folder", "file"]);
  assert.deepEqual(sub[1].rel, "sub/video");
  assert.equal(sub[2].item.rel, "sub/b.png");

  const ghost = M.results(idx, { cwd: "ghost", mode: "folders" });
  assert.deepEqual(ghost.map(e => e.t), ["back"]);
});

test("results: modo tudo ignora cwd e os filtros valem", () => {
  const idx = M.buildIndex(sample);
  const all = M.results(idx, { cwd: "sub", mode: "all" });
  assert.deepEqual(all.map(e => e.t), ["file", "file", "file", "file", "file"]);
  assert.deepEqual(all.map(e => e.item.rel), [
    "a.jpg", "outro/Coração.jpg", "outro/d.webp", "sub/b.png", "sub/video/c.mp4",
  ]);

  const videos = M.results(idx, { cwd: "", mode: "folders", kind: "video" });
  assert.deepEqual(videos.map(e => e.t), ["folder"]);
  assert.deepEqual([videos[0].rel, videos[0].count, videos[0].mosaic.length], ["sub", 1, 1]);

  const empty = M.results(idx, { cwd: "", mode: "folders", query: "zzz" });
  assert.deepEqual(empty, []);
});

test("scopeItems: pastas usa a subarvore do cwd, tudo usa a raiz", () => {
  const idx = M.buildIndex(sample);
  assert.deepEqual(M.scopeItems(idx, { cwd: "sub", mode: "folders" }).map(i => i.rel), [
    "sub/b.png", "sub/video/c.mp4",
  ]);
  assert.deepEqual(M.scopeItems(idx, { cwd: "sub", mode: "all" }).map(i => i.rel), [
    "a.jpg", "outro/Coração.jpg", "outro/d.webp", "sub/b.png", "sub/video/c.mp4",
  ]);
});

test("formatBytes e formatDuration", () => {
  assert.equal(M.formatBytes(0), "0 B");
  assert.equal(M.formatBytes(1023), "1023 B");
  assert.equal(M.formatBytes(1536), "1,5 KB");
  assert.equal(M.formatBytes(20 * 1024 * 1024), "20 MB");
  assert.equal(M.formatBytes(3.4 * 1024 * 1024 * 1024), "3,4 GB");
  assert.equal(M.formatBytes(null), "—");
  assert.equal(M.formatDuration(30), "0:30");
  assert.equal(M.formatDuration(65.9), "1:05");
  assert.equal(M.formatDuration(3661), "1:01:01");
  assert.equal(M.formatDuration(null), "—");
});
