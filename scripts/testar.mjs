// Testes rápidos da validação, em pastas temporárias. Não usa rede.
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { anexoValido, etagDoCatalogo, montarCatalogo } from "../convex/modelo.ts";
import { Recusado, conferirVersao, lerPacote } from "./pacote.mjs";

const ID = "nuvem.exemplo-bom";
const ORIGEM = {
  name: "Exemplo", group: "extra", order: 10, needs: [], author: "CapCraft BR",
  license: "AGPL-3.0-or-later", source: "original", notice: "", minApp: 1700, tags: ["exemplo"],
};
const toml = (id, version = 1, needs = "", fim = "") => `format = 2
[effect]
id = "${id}"
name = "Example"
version = ${version} # comentário
kind = "effect"
category = "Stylize"
${needs}

[[param]]
key = "amount"
version = 99

[wgsl]
entry = "effect.wgsl"
${fim}`;

function webp(lado) {
  const b = Buffer.alloc(40);
  b.write("RIFF", 0, "latin1");
  b.write("WEBPVP8X", 8, "latin1");
  b.writeUIntLE(lado - 1, 24, 3);
  b.writeUIntLE(lado - 1, 27, 3);
  return b;
}

/** Cria um pacote numa raiz temporária e devolve uma função que o lê. */
function preparar(t, { id = ID, origem = {}, arquivos = {}, capa } = {}) {
  const raiz = mkdtempSync(join(tmpdir(), "fx-"));
  t.after(() => rmSync(raiz, { recursive: true, force: true }));
  const pasta = join(raiz, "pacotes", id);
  mkdirSync(pasta, { recursive: true });
  mkdirSync(join(raiz, "capas"));
  const todos = {
    "origem.json": JSON.stringify({ ...ORIGEM, ...origem }),
    "effect.toml": toml(id),
    "effect.wgsl": "fn effect() {}\n",
    ...arquivos,
  };
  for (const [nome, dados] of Object.entries(todos)) writeFileSync(join(pasta, nome), dados);
  if (capa) writeFileSync(join(raiz, "capas", `${id}.webp`), capa);
  return { ler: () => lerPacote(raiz, id), pasta };
}

const recusa = (ler, motivo) =>
  assert.throws(ler, (e) => e instanceof Recusado && motivo.test(e.message));

test("pacote bom, sem capa", (t) => {
  const { efeito, conteudos } = preparar(t).ler();
  assert.equal(efeito.version, 1);
  assert.equal(efeito.cover, null);
  assert.deepEqual(efeito.files.map((f) => f.name), ["effect.toml", "effect.wgsl"]);
  assert.equal(efeito.files[0].asset, `${efeito.files[0].sha256.slice(0, 16)}-effect.toml`);
  assert.equal(conteudos.size, 2);
  assert.ok(!("notice" in efeito));
});

test("capa: aceita 512x512 e recusa o resto", (t) => {
  assert.match(preparar(t, { capa: webp(512) }).ler().efeito.cover.asset, /^[0-9a-f]{16}-nuvem\.exemplo-bom\.webp$/);
  recusa(preparar(t, { capa: webp(256) }).ler, /512x512/);
  recusa(preparar(t, { capa: Buffer.from("não é imagem") }).ler, /não é um WebP/);
  recusa(preparar(t, { capa: Buffer.concat([webp(512), Buffer.alloc(300_000)]) }).ler, /limite é 300000/);
});

test("id ruim", (t) => {
  recusa(preparar(t, { id: "nuvem.Exemplo_Ruim" }).ler, /id inválido/);
  recusa(() => lerPacote(tmpdir(), "../fora"), /id inválido/);
  recusa(preparar(t, { arquivos: { "effect.toml": toml("nuvem.outro") } }).ler, /difere da pasta/);
});

test("licença e origem", (t) => {
  recusa(preparar(t, { origem: { license: "CC-BY-NC-4.0" } }).ler, /licença não permitida/);
  recusa(preparar(t, { origem: { source: "https://github.com/a/b" } }).ler, /notice é obrigatório/);
  recusa(preparar(t, { origem: { needs: ["mente"] } }).ler, /needs aceita/);
  recusa(preparar(t, { origem: { extra: 1 } }).ler, /campo desconhecido/);
  recusa(preparar(t, { arquivos: { "effect.wgsl": "// from Shadertoy" } }).ler, /cita/);
});

test("needs: person, body, face e hands", (t) => {
  const com = (origem, linha) => preparar(t, { origem: { needs: origem }, arquivos: { "effect.toml": toml(ID, 1, linha) } }).ler;
  assert.deepEqual(com(["person", "body"], 'needs = ["person", "body"]')().efeito.needs, ["person", "body"]);
  assert.deepEqual(com(["face"], 'needs = ["face"]')().efeito.needs, ["face"]);
  assert.deepEqual(com(["body", "hands"], 'needs = ["body"]')().efeito.needs, ["body", "hands"]);
  recusa(com(["hands"], 'needs = ["hands"]'), /needs aceita apenas face, person, body/);
  recusa(com(["person"], ""), /difere do origem/);
  recusa(com([], 'needs = ["person"]'), /difere do origem/);
});

test("texture.png e [picture]", (t) => {
  const png = (lado) => {
    const b = Buffer.alloc(33);
    b.write("\x89PNG\r\n\x1a\n", 0, "latin1");
    b.writeUInt32BE(lado, 16);
    b.writeUInt32BE(lado, 20);
    return b;
  };
  const tabela = toml(ID, 1, "", '[picture]\nfile = "texture.png"\n');
  preparar(t, { arquivos: { "effect.toml": tabela, "texture.png": png(1024) } }).ler();
  recusa(preparar(t, { arquivos: { "effect.toml": tabela, "texture.png": png(1025) } }).ler, /passa de 1024/);
  recusa(preparar(t, { arquivos: { "texture.png": png(64) } }).ler, /andam juntas/);
  recusa(preparar(t, { arquivos: { "effect.toml": tabela } }).ler, /andam juntas/);
});

test("tema de demônio", (t) => {
  recusa(preparar(t, { id: "nuvem.asas-demonio" }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { name: "Máscara de Demônio" } }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { name: "Demo\u0302nio" } }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { tags: ["CAPETA"] } }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { tags: ["diabo"] } }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { name: "Demon Wings" } }).ler, /tema recusado/);
  recusa(preparar(t, { id: "nuvem.devil-eyes" }).ler, /tema recusado/);
  preparar(t, { origem: { tags: ["demonstração"] } }).ler();
});

test("nome de anexo na rota pública", () => {
  assert.ok(anexoValido("0123456789abcdef-nuvem.olhos-laser.webp"));
  for (const ruim of ["effect.toml", "0123456789abcdef-outro.txt", "0123456789abcdef-../effect.toml", "0123456789ABCDEF-effect.toml"])
    assert.ok(!anexoValido(ruim));
});

test("tamanho e nomes de arquivo", (t) => {
  recusa(preparar(t, { arquivos: { "effect.wgsl": Buffer.alloc(1_000_001, 32) } }).ler, /passa do limite/);
  const meio = Buffer.alloc(600_000, 32);
  recusa(preparar(t, { arquivos: { "effect.wgsl": meio, "fixtures.toml": meio } }).ler, /o limite é 1000000/);
  recusa(preparar(t, { arquivos: { "leia.txt": "oi" } }).ler, /não é permitido/);
});

test("mudança sem subir a versão", (t) => {
  const { ler, pasta } = preparar(t);
  const publicado = ler().efeito;
  conferirVersao(ler().efeito, publicado);
  writeFileSync(join(pasta, "origem.json"), JSON.stringify({ ...ORIGEM, name: "Novo nome" }));
  conferirVersao(ler().efeito, publicado);
  writeFileSync(join(pasta, "effect.wgsl"), "fn effect() { }\n");
  recusa(() => conferirVersao(ler().efeito, publicado), /Aumente para 2/);
  writeFileSync(join(pasta, "effect.toml"), toml(ID, 2));
  conferirVersao(ler().efeito, publicado);
  recusa(() => conferirVersao(publicado, ler().efeito), /a publicada é 2/);
});

test("ordem do catálogo: grupo, order, id", (t) => {
  const { efeito } = preparar(t).ler();
  const e = (id, group, order) => ({ ...efeito, id, group, order });
  const c = montarCatalogo(3, [e("d", "extra", 1), e("c", "face", 2), e("b", "face", 1), e("a", "face", 2)]);
  assert.deepEqual(c.effects.map((x) => x.id), ["b", "a", "c", "d"]);
});

test("ETag do catálogo", () => {
  assert.match(etagDoCatalogo(7), /^"fx-[\d.]+-7"$/);
  assert.notEqual(etagDoCatalogo(7), etagDoCatalogo(8));
});

/** Os argumentos de cada chamada de `nome` no WGSL, com a linha. */
function chamadas(fonte, nome) {
  const texto = fonte.replace(/\/\/.*|\/\*[\s\S]*?\*\//g, (c) => c.replace(/[^\n]/g, " "));
  return [...texto.matchAll(new RegExp(`\\b${nome}\\s*\\(`, "g"))].map((m) => {
    const args = [""];
    let fundo = 0;
    for (let i = m.index + m[0].length; i < texto.length; i++) {
      const c = texto[i];
      if (c === ")" && fundo === 0) break;
      if ("([{".includes(c)) fundo++;
      if (")]}".includes(c)) fundo--;
      if (c === "," && fundo === 0) args.push("");
      else args[args.length - 1] += c;
    }
    return { linha: texto.slice(0, m.index).split("\n").length, args: args.map((a) => a.trim()) };
  });
}

/** O que o WGSL deixa indefinido e cada GPU resolve a seu modo. */
function indefinidos(fonte) {
  const numero = (s) => (/^-?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?[fh]?$/i.test(s) ? parseFloat(s) : NaN);
  return [
    ...chamadas(fonte, "smoothstep")
      .filter(({ args }) => numero(args[0]) >= numero(args[1]))
      .map(({ linha, args }) => `linha ${linha}: smoothstep(${args[0]}, ${args[1]}, ...) tem as bordas invertidas; use 1.0 - smoothstep(menor, maior, x)`),
    ...chamadas(fonte, "pow")
      .filter(({ args }) => numero(args[1]) === 2)
      .map(({ linha }) => `linha ${linha}: pow(x, 2.0) é indefinido com x negativo; multiplique x por x`),
  ];
}

test("WGSL indefinido: acha as duas formas", () => {
  assert.equal(indefinidos("let a = smoothstep(0.5, 0.1, f(x, y));").length, 1);
  assert.equal(indefinidos("smoothstep(0.1, 0.1, x)\nsmoothstep(0.0, -0.2, x)").length, 2);
  assert.equal(indefinidos("exp(-pow((x - 0.2) * max(a, b), 2.0))").length, 1);
  assert.equal(indefinidos("max(smoothstep(\n  1.0,\n  0.0,\n  pow(x, 2)), 0.0)").length, 2);
  assert.deepEqual(indefinidos("// pow(x, 2.0)\nsmoothstep(-0.2, 0.1, x) + pow(x, 2.2) + smoothstep(a, b, x)"), []);
});

test("WGSL dos pacotes: nada indefinido", () => {
  const raiz = fileURLToPath(new URL("../pacotes", import.meta.url));
  const achados = readdirSync(raiz).flatMap((id) =>
    indefinidos(readFileSync(join(raiz, id, "effect.wgsl"), "utf8")).map((a) => `${id}, ${a}`),
  );
  assert.deepEqual(achados, []);
});

test("os pacotes deste repositório", () => {
  const raiz = fileURLToPath(new URL("..", import.meta.url));
  const efeitos = readdirSync(join(raiz, "pacotes")).map((id) => lerPacote(raiz, id).efeito);
  const vistos = new Map();
  for (const e of efeitos) {
    assert.ok(e.cover, `${e.id} está sem capa`);
    assert.ok(e.minApp >= 1700, `${e.id}: minApp ${e.minApp}`);
    for (const chave of [`${e.group}, ordem ${e.order}`, `nome ${e.name}`]) {
      assert.ok(!vistos.has(chave), `${e.id} e ${vistos.get(chave)} repetem: ${chave}`);
      vistos.set(chave, e.id);
    }
  }
});
