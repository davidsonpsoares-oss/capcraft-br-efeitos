// Confere a biblioteca publicada, como o app a baixa. Só lê: nada é enviado nem mudado.
// Uso: node scripts/conferir-nuvem.mjs
//   Convex: catálogo e todos os arquivos pelo endereço público.
//   GitHub: catalog.json, anexos da release e pasta arquivos/, sem usar nada do Convex.
// Sai com código 1 se houver qualquer falha.
import { createHash } from "node:crypto";
import { readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { MAX_CAPA, REVISAO_DO_FORMATO, problemas, temaRecusado } from "../convex/modelo.ts";

const RAIZ = join(dirname(fileURLToPath(import.meta.url)), "..");
const REPO = "davidsonpsoares-oss/capcraft-br-efeitos";
// Os endereços só mudam para testar o script contra um servidor local.
const { values: endereco } = parseArgs({
  options: {
    convex: { type: "string", default: "https://proper-emu-902.convex.site" },
    release: { type: "string", default: `https://github.com/${REPO}/releases/download/fx-v1` },
    raw: { type: "string", default: `https://raw.githubusercontent.com/${REPO}/main` },
  },
});

/** Modelos que o app baixa da release; o nome, o tamanho e o hash estão fixos no app. */
const MODELOS = [
  {
    asset: "9d89c599319a18fb-pose_estimation_mediapipe_2023mar.onnx",
    sha256: "9d89c599319a18fb7d2e28451a883476164543182bafca5f09eb2cf767ed2f3f",
    bytes: 5_557_238,
  },
];

const AO_MESMO_TEMPO = 8; // por origem
const TENTATIVAS = 3;
const LIMITE_POR_PEDIDO = 20_000;
const fim = AbortSignal.timeout(90_000);

const falhas = [];
const falhar = (onde, texto) => falhas.push(`${onde}: ${texto}`);
const emMB = (bytes) => `${(bytes / 1e6).toFixed(2)} MB`;
const pausa = (ms) => new Promise((ok) => setTimeout(ok, ms));

async function baixar(url) {
  for (let vez = 1; ; vez++) {
    let motivo;
    let definitivo = false;
    try {
      const r = await fetch(url, { cache: "no-store", signal: AbortSignal.any([fim, AbortSignal.timeout(LIMITE_POR_PEDIDO)]) });
      if (r.ok) return Buffer.from(await r.arrayBuffer());
      await r.body?.cancel();
      motivo = `HTTP ${r.status}`;
      definitivo = r.status < 500 && r.status !== 429 && r.status !== 408;
    } catch (e) {
      motivo = fim.aborted ? "o tempo total de 90 s acabou" : (e.cause?.message ?? e.message);
    }
    if (definitivo || fim.aborted || vez === TENTATIVAS) throw new Error(motivo);
    await pausa(500 * 2 ** vez);
  }
}

async function lerCatalogo(onde, url) {
  try {
    const catalogo = JSON.parse((await baixar(url)).toString("utf8"));
    if (catalogo.version !== REVISAO_DO_FORMATO || !Array.isArray(catalogo.effects)) throw new Error("formato desconhecido");
    if (catalogo.effects.length === 0) falhar(onde, "o catálogo está vazio");
    const ids = catalogo.effects.map((e) => e.id);
    if (new Set(ids).size !== ids.length) falhar(onde, "o catálogo repete um id");
    for (const e of catalogo.effects) {
      for (const p of problemas(e)) falhar(onde, `${e.id}: ${p}`);
      if (!e.cover) falhar(onde, `${e.id}: sem capa (limite ${MAX_CAPA} bytes)`);
    }
    return catalogo;
  } catch (e) {
    falhar(onde, `catálogo: ${e.message}`);
    return null;
  }
}

const anexosDe = (catalogo) => [
  ...new Map(
    (catalogo?.effects ?? []).flatMap((e) => [...e.files, ...(e.cover ? [e.cover] : [])]).map((a) => [a.asset, a]),
  ).values(),
];

/** Baixa todos os anexos de uma pasta pública e confere tamanho, hash e tema. */
async function conferirArquivos(onde, pasta, anexos) {
  const inicio = performance.now();
  const fila = [...anexos];
  let certos = 0;
  let bytes = 0;
  const trabalhar = async () => {
    for (let a; (a = fila.shift()); ) {
      try {
        const dados = await baixar(`${pasta}/${a.asset}`);
        if (dados.length !== a.bytes) throw new Error(`${dados.length} bytes; o catálogo diz ${a.bytes}`);
        if (createHash("sha256").update(dados).digest("hex") !== a.sha256) throw new Error("o sha256 não confere");
        const linha = /\.(toml|wgsl)$/.test(a.asset) && temaRecusado(dados.toString("utf8").split("\n"));
        if (linha) throw new Error(`tema recusado: "${linha.trim()}"`);
        certos++;
        bytes += dados.length;
      } catch (e) {
        falhar(onde, `${a.asset}: ${e.message}`);
      }
    }
  };
  await Promise.all(Array.from({ length: AO_MESMO_TEMPO }, trabalhar));
  const segundos = ((performance.now() - inicio) / 1000).toFixed(1);
  console.log(`${onde}: ${certos} de ${anexos.length} arquivos certos, ${emMB(bytes)}, ${segundos} s.`);
}

const comeco = performance.now();
const [doConvex, doGitHub] = await Promise.all([
  lerCatalogo("Convex", `${endereco.convex}/catalog`),
  lerCatalogo("GitHub", `${endereco.raw}/catalog.json`),
]);
for (const [onde, c] of [["Convex", doConvex], ["GitHub", doGitHub]])
  if (c) console.log(`${onde}: revisão ${c.revision}, ${c.effects.length} efeitos.`);
if (doConvex && doGitHub && JSON.stringify(doConvex) !== JSON.stringify(doGitHub))
  falhar("Catálogos", `o do Convex (revisão ${doConvex.revision}) difere do GitHub (revisão ${doGitHub.revision}); o GitHub pode levar 5 minutos para atualizar`);

const noAr = new Set(doConvex?.effects.map((e) => e.id));
const foraDoAr = readdirSync(join(RAIZ, "pacotes")).filter((id) => !noAr.has(id));
if (doConvex && foraDoAr.length > 0) falhar("Convex", `${foraDoAr.length} pacotes desta pasta não estão no catálogo: ${foraDoAr.join(", ")}`);

const doGit = anexosDe(doGitHub);
await Promise.all([
  conferirArquivos("Convex, /arquivo", `${endereco.convex}/arquivo`, anexosDe(doConvex)),
  conferirArquivos("GitHub, release", endereco.release, [...MODELOS, ...doGit]),
  conferirArquivos("GitHub, arquivos/", `${endereco.raw}/arquivos`, doGit),
]);

const temas = falhas.filter((f) => f.includes("tema recusado")).length;
console.log(`Tema de demônio: ${temas === 0 ? "nada encontrado no que foi baixado" : `${temas} casos`}.`);
console.log(`Terminou em ${((performance.now() - comeco) / 1000).toFixed(1)} s.`);
if (falhas.length > 0) {
  console.error(`${falhas.length} falhas:\n${falhas.map((f) => `  - ${f}`).join("\n")}`);
  process.exitCode = 1;
} else console.log("Tudo certo.");
