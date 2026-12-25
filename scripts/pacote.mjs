// Leitura e validação de um pacote local, conforme CONTRATO.md.
import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { ARQUIVOS, MAX_CAPA, MAX_PACOTE, NECESSIDADES, formatar, idValido, problemas } from "../convex/modelo.ts";

const CAMPOS_ORIGEM = {
  name: "texto",
  group: "texto",
  order: "número",
  needs: "lista",
  author: "texto",
  license: "texto",
  source: "texto",
  notice: "texto",
  minApp: "número",
  tags: "lista",
};

export class Recusado extends Error {}

const sha256 = (dados) => createHash("sha256").update(dados).digest("hex");

function anexo(nome, dados) {
  const hash = sha256(dados);
  return { asset: `${hash.slice(0, 16)}-${nome}`, sha256: hash, bytes: dados.length };
}

/** O que o app reconhece em `needs` do effect.toml; "hands" só existe no catálogo. */
const NEEDS_DO_APP = ["face", "person", "body"];
/** O maior lado de texture.png que o app aceita. */
const MAX_IMAGEM = 1024;

/** Lê só o que a validação usa do effect.toml: `format` e as tabelas abaixo. Listas, só numa linha. */
export function lerToml(texto) {
  const lido = { format: undefined, effect: {}, wgsl: {}, transition: {}, picture: {} };
  let tabela = "";
  for (const linha of texto.split(/\r?\n/)) {
    const cabecalho = linha.match(/^\s*(\[\[?)\s*([^\]]+?)\s*\]\]?\s*(#.*)?$/);
    if (cabecalho) {
      tabela = cabecalho[1] === "[" ? cabecalho[2] : `lista:${cabecalho[2]}`;
      continue;
    }
    const alvo = tabela === "" ? lido : ["effect", "wgsl", "transition", "picture"].includes(tabela) ? lido[tabela] : null;
    const par = alvo && linha.match(/^\s*([A-Za-z_]+)\s*=\s*("(?:[^"\\]|\\.)*"|'[^']*'|\[[^\]]*\]|\d+)\s*(#.*)?$/);
    if (!par || (tabela === "" && par[1] !== "format")) continue;
    const [, chave, bruto] = par;
    if (alvo[chave] !== undefined) throw new Error(`"${chave}" aparece duas vezes`);
    if (bruto[0] === "[") alvo[chave] = [...bruto.matchAll(/"([^"]*)"|'([^']*)'/g)].map((m) => m[1] ?? m[2]);
    else alvo[chave] = bruto[0] === '"' ? JSON.parse(bruto) : bruto[0] === "'" ? bruto.slice(1, -1) : Number(bruto);
  }
  return lido;
}

/** Largura e altura de um WebP, ou null se não for um. */
export function medidasWebp(b) {
  if (b.length < 30 || b.toString("latin1", 0, 4) !== "RIFF" || b.toString("latin1", 8, 12) !== "WEBP")
    return null;
  const tipo = b.toString("latin1", 12, 16);
  if (tipo === "VP8X") return [b.readUIntLE(24, 3) + 1, b.readUIntLE(27, 3) + 1];
  if (tipo === "VP8 ") return [b.readUInt16LE(26) & 0x3fff, b.readUInt16LE(28) & 0x3fff];
  if (tipo === "VP8L") {
    const n = b.readUInt32LE(21);
    return [(n & 0x3fff) + 1, ((n >>> 14) & 0x3fff) + 1];
  }
  return null;
}

/**
 * Lê e valida um pacote. Devolve a entrada do catálogo e os bytes de cada anexo.
 * Lança Recusado com todos os problemas encontrados.
 */
export function lerPacote(raiz, id) {
  const erros = [];
  const recusar = () => {
    throw new Recusado(`${id}:\n${erros.map((e) => `  - ${e}`).join("\n")}`);
  };
  if (!idValido(id)) {
    erros.push("id inválido (use nuvem.<minúsculas, números e hífen>)");
    recusar();
  }
  const pasta = join(raiz, "pacotes", id);
  if (!existsSync(pasta) || !statSync(pasta).isDirectory()) {
    erros.push(`a pasta pacotes/${id} não existe`);
    recusar();
  }

  const dados = {};
  for (const item of readdirSync(pasta, { withFileTypes: true })) {
    if (!item.isFile() || !(item.name === "origem.json" || ARQUIVOS.includes(item.name))) {
      erros.push(`"${item.name}" não é permitido no pacote`);
      continue;
    }
    if (statSync(join(pasta, item.name)).size > MAX_PACOTE) {
      erros.push(`${item.name} passa do limite de ${MAX_PACOTE} bytes`);
      continue;
    }
    dados[item.name] = readFileSync(join(pasta, item.name));
  }
  for (const nome of ["origem.json", "effect.toml", "effect.wgsl"])
    if (!dados[nome]) erros.push(`falta ${nome}`);
  if (erros.length > 0) recusar();

  let origem = {};
  try {
    origem = JSON.parse(dados["origem.json"].toString("utf8"));
    if (origem === null || typeof origem !== "object" || Array.isArray(origem)) throw new Error("não é um objeto");
  } catch (e) {
    erros.push(`origem.json: ${e.message}`);
    recusar();
  }
  for (const [campo, tipo] of Object.entries(CAMPOS_ORIGEM)) {
    const valor = origem[campo];
    const certo =
      tipo === "texto" ? typeof valor === "string"
      : tipo === "número" ? Number.isSafeInteger(valor)
      : Array.isArray(valor) && valor.every((t) => typeof t === "string");
    if (!certo) erros.push(`origem.json: "${campo}" deve ser ${tipo}`);
  }
  for (const campo of Object.keys(origem))
    if (!(campo in CAMPOS_ORIGEM)) erros.push(`origem.json: campo desconhecido "${campo}"`);

  let toml = { effect: {}, wgsl: {}, transition: {}, picture: {} };
  try {
    toml = lerToml(dados["effect.toml"].toString("utf8"));
  } catch (e) {
    erros.push(`effect.toml: ${e.message}`);
  }
  const { effect } = toml;
  if (toml.format !== 2) erros.push("effect.toml: format deve ser 2");
  if (effect.id !== id) erros.push(`effect.toml: id "${effect.id}" difere da pasta`);
  if (!Number.isSafeInteger(effect.version)) erros.push("effect.toml: falta version");
  for (const campo of ["kind", "category"])
    if (typeof effect[campo] !== "string") erros.push(`effect.toml: falta ${campo}`);
  const motor = effect.kind === "transition" ? "transition" : "wgsl";
  if (toml[motor].entry !== "effect.wgsl") erros.push(`effect.toml: [${motor}] entry deve ser "effect.wgsl"`);

  const needs = effect.needs ?? [];
  if (!Array.isArray(needs) || !needs.every((n) => NEEDS_DO_APP.includes(n)))
    erros.push(`effect.toml: needs aceita apenas ${NEEDS_DO_APP.join(", ")}`);
  else {
    if (needs.length > 0 && motor !== "wgsl") erros.push("effect.toml: needs não vale para transição");
    const doCatalogo = Array.isArray(origem.needs) ? origem.needs : [];
    // Um nome desconhecido em origem.json é recusado mais adiante, com a lista completa.
    const conhecidos = doCatalogo.every((n) => NECESSIDADES.includes(n));
    if (conhecidos && [...needs].sort().join() !== doCatalogo.filter((n) => n !== "hands").sort().join())
      erros.push("needs do effect.toml difere do origem.json");
  }

  const png = dados["texture.png"];
  if (png) {
    if (png.length < 24 || png.toString("latin1", 0, 8) !== "\x89PNG\r\n\x1a\n") erros.push("texture.png não é um PNG");
    else if (Math.max(png.readUInt32BE(16), png.readUInt32BE(20)) > MAX_IMAGEM)
      erros.push(`texture.png passa de ${MAX_IMAGEM} de lado`);
  }
  if (toml.picture.file !== (png ? "texture.png" : undefined))
    erros.push('texture.png e a tabela [picture] (file = "texture.png") andam juntas');
  for (const nome of ["origem.json", "effect.toml", "effect.wgsl", "fixtures.toml"]) {
    const achado = dados[nome]?.toString("utf8").match(/shadertoy|lygia/i);
    if (achado) erros.push(`${nome} cita "${achado[0]}"; código dessa origem não entra`);
  }
  if (erros.length > 0) recusar();
  if (origem.source !== "original" && origem.notice.trim() === "")
    erros.push("origem.json: notice é obrigatório quando source não é \"original\"");

  const conteudos = new Map();
  const files = ARQUIVOS.filter((nome) => dados[nome]).map((nome) => {
    const a = anexo(nome, dados[nome]);
    conteudos.set(a.asset, dados[nome]);
    return { name: nome, ...a };
  });

  let cover = null;
  const caminhoCapa = join(raiz, "capas", `${id}.webp`);
  if (existsSync(caminhoCapa)) {
    const capa = readFileSync(caminhoCapa);
    const medidas = medidasWebp(capa);
    if (!medidas) erros.push("a capa não é um WebP");
    else if (medidas[0] !== 512 || medidas[1] !== 512)
      erros.push(`a capa tem ${medidas.join("x")}; precisa ser 512x512`);
    if (capa.length > MAX_CAPA) erros.push(`a capa tem ${capa.length} bytes; o limite é ${MAX_CAPA}`);
    cover = anexo(`${id}.webp`, capa);
    conteudos.set(cover.asset, capa);
  }

  const { notice, ...campos } = origem;
  const efeito = formatar({
    ...campos,
    id,
    version: effect.version,
    kind: effect.kind,
    category: effect.category,
    bytes: files.reduce((s, f) => s + f.bytes, 0),
    cover,
    files,
  });
  erros.push(...problemas(efeito));
  if (erros.length > 0) recusar();
  return { efeito, conteudos };
}

/** Recusa arquivos do pacote alterados sem subir a versão. Capa e origem.json podem mudar. */
export function conferirVersao(novo, publicado) {
  if (!publicado) return;
  const hashes = (e) => e.files.map((f) => `${f.name}:${f.sha256}`).join();
  const mudou = hashes(novo) !== hashes(publicado);
  if (novo.version < publicado.version || (mudou && novo.version === publicado.version))
    throw new Recusado(
      `${novo.id}:\n  - ${mudou ? "os arquivos mudaram, mas a" : "a"} version do effect.toml é ${novo.version}` +
        ` e a publicada é ${publicado.version}. Aumente para ${publicado.version + 1} ou mais.`,
    );
}
