// Testes rápidos da validação, em pastas temporárias. Não usa rede.
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { anexoValido, montarCatalogo } from "../convex/modelo.ts";
import { Recusado, conferirVersao, lerPacote } from "./pacote.mjs";

const ID = "nuvem.exemplo-bom";
const ORIGEM = {
  name: "Exemplo", group: "extra", order: 10, needs: [], author: "CapCraft BR",
  license: "AGPL-3.0-or-later", source: "original", notice: "", minApp: 1700, tags: ["exemplo"],
};
const toml = (id, version = 1) => `format = 2
[effect]
id = "${id}"
name = "Example"
version = ${version} # comentário
kind = "effect"
category = "Stylize"

[[param]]
key = "amount"
version = 99

[wgsl]
entry = "effect.wgsl"
`;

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

test("tema de demônio", (t) => {
  recusa(preparar(t, { id: "nuvem.asas-demonio" }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { name: "Máscara de Demônio" } }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { name: "Demo\u0302nio" } }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { tags: ["CAPETA"] } }).ler, /tema recusado/);
  recusa(preparar(t, { origem: { tags: ["diabo"] } }).ler, /tema recusado/);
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
