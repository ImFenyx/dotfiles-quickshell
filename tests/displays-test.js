// Monitores (services/Displays.js). Cada teste diz a regressao que pega. Roda com: node --test tests/
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../services/Displays.js");

// o que o `hyprctl -j monitors all` devolve (notebook + HDMI a esquerda)
const RAW = [
  { name: "eDP-1", description: "AU Optronics 0x81EC", make: "AU Optronics", model: "0x81EC", width: 1366, height: 768, refreshRate: 60.059, x: 0, y: 0, scale: 1, transform: 0, disabled: false, mirrorOf: "none", availableModes: ["1366x768@60.06Hz"] },
  { name: "HDMI-A-1", description: 'Lenovo "S22e" 0x42', make: "Lenovo", model: "S22e", width: 1920, height: 1080, refreshRate: 60.0, x: -1920, y: 0, scale: 1, transform: 0, disabled: false, mirrorOf: "none", availableModes: ["1920x1080@60.00Hz", "1920x1080@74.97Hz", "1920x1080@60.00Hz", "1280x720@60.00Hz", "1680x1050@59.88Hz"] }
];
const mons = () => L.parse(RAW);

test("parse: modo atual com a taxa no formato dos modos (2 casas)", () => {
  // pega: 60.059 cru no mode do hl.monitor ("@60.059" nao casa com nenhum modo)
  const [e] = mons();
  assert.equal(e.hz, 60.06);
  assert.equal(L.rule(e, e.name), 'hl.monitor({ output = "eDP-1", mode = "1366x768@60.06", position = "0x0", scale = 1, transform = 0, disabled = false, mirror = "" })');
});

test("parse: mirrorOf chega pelo id e vira o nome", () => {
  // pega: mirror = "0" salvo (o painel nao reconhecia o espelho e nao deixava sair)
  const raw = [Object.assign({ id: 0 }, RAW[0]), Object.assign({ id: 1 }, RAW[1], { mirrorOf: "0" })];
  assert.equal(L.parse(raw)[1].mirror, "eDP-1");
});

test("rule: sem espelho e ligado vao explicitos (regra ao vivo se soma a anterior)", () => {
  // pega: tirar o espelho ou religar e o Hyprland manter o estado velho
  const h = mons()[1];
  assert.match(L.rule(h, h.name), /disabled = false, mirror = ""/);
  h.mirror = "eDP-1";
  assert.match(L.rule(h, h.name), /mirror = "eDP-1"/);
});

test("parse: desligado usa o 1o modo (o hyprctl manda 0x0)", () => {
  // pega: religar um monitor com mode "0x0@0"
  const raw = [Object.assign({}, RAW[1], { disabled: true, width: 0, height: 0, refreshRate: 0 })];
  const [h] = L.parse(raw);
  assert.deepEqual([h.w, h.h, h.hz, h.disabled], [1920, 1080, 60, true]);
});

test("resolucoes sem repetir, da maior; taxas da resolucao atual, da maior", () => {
  // pega: modo repetido do EDID virando dois chips; taxa de outra resolucao na lista
  const h = mons()[1];
  assert.deepEqual(L.resolutions(h).map(r => r.label), ["1920x1080", "1680x1050", "1280x720"]);
  assert.deepEqual(L.rates(h), [74.97, 60]);
  assert.equal(L.withResolution(h, 1680, 1050).hz, 59.88);
});

test("tamanho logico: escala divide, girar de lado troca", () => {
  // pega: encaixe calculado com o tamanho fisico (monitor 2x parece o dobro)
  const h = Object.assign(mons()[1], { scale: 2, transform: 1 });
  assert.deepEqual(L.size(h), { w: 540, h: 960 });
});

test("place: solto perto encosta no lado mais proximo, sem vao nem sobreposicao", () => {
  // pega: monitor solto no meio de outro (sobreposto) ou com vao (o mouse nao passa)
  const m = mons();
  assert.deepEqual(L.place(m, 1, -1900, 30), { x: -1920, y: 0 });     // esquerda, alinhado em cima
  assert.deepEqual(L.place(m, 1, 1300, -200), { x: 1366, y: -156 });  // direita, centralizado (snap)
  assert.deepEqual(L.place(m, 1, 1300, -400), { x: 1366, y: -400 });  // direita, solto onde caiu
  assert.deepEqual(L.place(m, 1, -250, -1000), { x: -277, y: -1080 }); // acima, centralizado (snap)
  assert.deepEqual(L.place(m, 1, 30, -1000), { x: 0, y: -1080 });     // acima, alinhado a esquerda
  const p = L.place(m, 1, -500, 400);                                  // em cima do outro: vai p/ fora
  const s = L.size(m[1]), e = L.size(m[0]);
  assert.ok(p.x + s.w <= m[0].x || p.x >= e.w || p.y + s.h <= 0 || p.y >= e.h);
});

test("place: sem outro monitor ativo vai para (0, 0)", () => {
  const m = mons();
  m[0].disabled = true;
  assert.deepEqual(L.place(m, 1, 500, 500), { x: 0, y: 0 });
});

test("sides e alignments: lado encostado em qualquer alinhamento; centro exato", () => {
  // pega: chip de Posicao apagado com o monitor centralizado; centro que nao bate com o snap
  const m = mons();
  m[1].x = -277;
  m[1].y = -1080; // acima do notebook, centralizado
  assert.deepEqual(L.sides(m, 1).filter(s => s.on).map(s => s.label), ["Acima"]);
  const a = L.alignments(m, 1);
  assert.deepEqual(a.map(x => x.label), ["Esquerda", "Centro", "Direita"]);
  assert.deepEqual([a[1].x, a[1].y], [-277, -1080]);
  assert.deepEqual(L.place(m, 1, a[1].x + 5, a[1].y, 64), { x: -277, y: -1080 });
  m[1].x = -1920;
  m[1].y = 0; // a esquerda: alinhar em cima/centro/baixo
  assert.deepEqual(L.alignments(m, 1).map(x => [x.label, x.y]), [["Topo", 0], ["Centro", -156], ["Base", -312]]);
  m[1].x = -5000; // solto: sem alinhamento
  assert.deepEqual(L.alignments(m, 1), []);
});

test("normalize: canto de cima a esquerda em (0, 0), espelho e desligado fora da conta", () => {
  // pega: coordenada negativa salva (XWayland) ou deslocada por monitor desligado
  const m = mons();
  m.push(Object.assign({}, m[0], { name: "DP-1", x: -9000, y: -9000, disabled: true }));
  const n = L.normalize(m);
  assert.deepEqual(n.map(x => [x.x, x.y]).slice(0, 2), [[1920, 0], [0, 0]]);
});

test("script: espelho aplicado depois do monitor que ele copia", () => {
  // pega: espelhar antes de a origem existir com o modo novo
  const m = mons();
  m[0].mirror = "HDMI-A-1";
  const lines = L.script(m).split("\n");
  assert.match(lines[0], /HDMI-A-1", mode/);
  assert.match(lines[1], /mirror = "HDMI-A-1"/);
});

test("salvo: chave pela descricao, aspas escapadas, monitor ausente continua", () => {
  // pega: salvar so com o notebook apagar a posicao do HDMI; aspas quebrando o Lua
  const m = mons();
  const all = L.merge({}, m);
  const later = L.merge(all, [Object.assign({}, m[0], { scale: 1.25 })]);
  assert.equal(Object.keys(later).length, 2);
  assert.equal(later["desc:AU Optronics 0x81EC"].scale, 1.25);
  const lua = L.luaFile(later);
  assert.match(lua, /output = "desc:Lenovo \\"S22e\\" 0x42"/);
  assert.match(lua, /scale = 1.25/);
});

test("same: so o que muda a tela conta", () => {
  // pega: botao Aplicar aceso sem mudanca (ou apagado com mudanca de taxa)
  assert.ok(L.same(mons(), mons()));
  const m = mons();
  m[1].hz = 74.97;
  assert.ok(!L.same(mons(), m));
});
