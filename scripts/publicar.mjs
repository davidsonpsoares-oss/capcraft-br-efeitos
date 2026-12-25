// Publica efeitos: valida, envia ao GitHub, guarda os bytes no Convex e, por último, grava o catálogo.
// Uso: node scripts/publicar.mjs <id>... | --tudo [--simular]
//      node scripts/publicar.mjs --sincronizar [--simular]
//      node scripts/publicar.mjs --modelo <arquivo> [--simular]   (só na release do GitHub)
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { MAX_GUARDADO, formatar, montarCatalogo, temaRecusado, tipoDoAnexo } from "../convex/modelo.ts";
import { Recusado, conferirVersao, lerPacote } from "./pacote.mjs";

const RAIZ = join(dirname(fileURLToPath(import.meta.url)), "..");
const REPO = "davidsonpsoares-oss/capcraft-br-efeitos";
const TAG = "fx-v1";
const SITE = "https://proper-emu-902.convex.site"; // produção
const CATALOGO_URL = `${SITE}/catalog`;
const CATALOGO = join(RAIZ, "catalog.json");
const MAX_EFEITOS_POR_LOTE = 25;
// O Windows aceita 32.767 caracteres por comando; as aspas do JSON viram \" e contam em dobro.
const MAX_ARGUMENTO = 24_000;

function rodar(programa, args) {
  const r = spawnSync(programa, args, { cwd: RAIZ, encoding: "utf8", maxBuffer: 1 << 28, windowsHide: true });
  if (r.error) throw r.error;
  if (r.status !== 0) throw new Error(`${programa} ${args[0]} ${args[1] ?? ""} falhou:\n${(r.stderr || r.stdout).trim()}`);
  return r.stdout;
}
const git = (...args) => rodar("git", args);

/** Chama o CLI pelo Node, sem npx.cmd nem shell, para o JSON chegar intacto. */
function convex(funcao, args) {
  const cli = join(RAIZ, "node_modules", "convex", "bin", "main.js");
  if (!existsSync(cli)) throw new Recusado("Falta o CLI do Convex. Rode: npm install");
  return JSON.parse(rodar(process.execPath, [cli, "run", "--prod", funcao, JSON.stringify(args)]));
}

const iguais = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const tamanhoEscapado = (valor) => JSON.stringify(JSON.stringify(valor)).length;

function dividirEmLotes(efeitos) {
  const lotes = [];
  let lote = [];
  for (const e of efeitos) {
    if (lote.length === MAX_EFEITOS_POR_LOTE || (lote.length > 0 && tamanhoEscapado([...lote, e]) > MAX_ARGUMENTO)) {
      lotes.push(lote);
      lote = [];
    }
    lote.push(e);
  }
  if (lote.length > 0) lotes.push(lote);
  return lotes;
}

/** Anexos já completos na release: nome -> tamanho e hash. */
function anexosPublicados() {
  const { id } = JSON.parse(rodar("gh", ["api", `repos/${REPO}/releases/tags/${TAG}`]));
  const paginas = JSON.parse(
    rodar("gh", ["api", "--paginate", "--slurp", `repos/${REPO}/releases/${id}/assets?per_page=100`]),
  );
  return new Map(paginas.flat().filter((a) => a.state === "uploaded").map((a) => [a.name, a]));
}

function faltando(anexos) {
  const publicados = anexosPublicados();
  return [...anexos.values()].filter((a) => {
    const p = publicados.get(a.asset);
    return !p || p.size !== a.bytes || (p.digest && p.digest !== `sha256:${a.sha256}`);
  });
}

function enviarAnexos(anexos, pasta = join(RAIZ, "arquivos")) {
  const falta = faltando(anexos);
  for (let i = 0; i < falta.length; i += 20) {
    const caminhos = falta.slice(i, i + 20).map((a) => join(pasta, a.asset));
    // --clobber só alcança os que faltam ou ficaram incompletos.
    rodar("gh", ["release", "upload", TAG, "--repo", REPO, "--clobber", ...caminhos]);
  }
  const ainda = falta.length > 0 ? faltando(anexos) : [];
  if (ainda.length > 0) throw new Error(`Anexos não confirmados na release: ${ainda.map((a) => a.asset).join(", ")}`);
  console.log(`Release ${TAG}: ${falta.length} enviados, ${anexos.size - falta.length} já estavam lá.`);
}

const emMB = (bytes) => `${(bytes / 1e6).toFixed(2)} MB`;

/** Os anexos que ainda não estão no Convex. Recusa se o total passar do teto. */
function planejarGuarda(anexos) {
  const guardados = convex("arquivos:listar", {});
  const jaTem = new Set(guardados.map((g) => g.asset));
  const falta = [...anexos.values()].filter((a) => !jaTem.has(a.asset));
  const total = [...guardados, ...falta].reduce((s, a) => s + a.bytes, 0);
  if (total > MAX_GUARDADO)
    throw new Recusado(`O Convex passaria a guardar ${emMB(total)}; o teto é ${emMB(MAX_GUARDADO)}. Nada foi publicado.`);
  console.log(`Convex: ${falta.length} arquivos a guardar; total de ${emMB(total)} de ${emMB(MAX_GUARDADO)}.`);
  return falta;
}

async function guardar(falta, conteudos) {
  for (let i = 0; i < falta.length; i += 50) {
    const lote = falta.slice(i, i + 50);
    const urls = convex("arquivos:gerarEnvios", { quantos: lote.length });
    const enviados = [];
    for (const [n, { asset, sha256, bytes }] of lote.entries()) {
      const r = await fetch(urls[n], {
        method: "POST",
        headers: { "Content-Type": tipoDoAnexo(asset) },
        body: conteudos.get(asset),
      });
      if (!r.ok) throw new Error(`O envio de ${asset} ao Convex respondeu ${r.status}`);
      enviados.push({ asset, sha256, bytes, storageId: (await r.json()).storageId });
    }
    convex("arquivos:registrar", { anexos: enviados });
  }
}

/** Modelos de corpo e mãos: só na release do GitHub, nunca no Convex. */
function enviarModelo(caminho, simular) {
  if (!existsSync(caminho)) throw new Recusado(`${caminho} não existe.`);
  const nome = basename(caminho);
  if (!/^[a-z0-9][a-z0-9._-]{0,79}$/.test(nome) || temaRecusado([nome]))
    throw new Recusado(`Nome de modelo inválido: "${nome}" (use minúsculas, números, ponto, hífen e _).`);
  const dados = readFileSync(caminho);
  if (dados.length === 0) throw new Recusado(`${caminho} está vazio.`);
  const sha256 = createHash("sha256").update(dados).digest("hex");
  const modelo = { asset: `${sha256.slice(0, 16)}-${nome}`, sha256, bytes: dados.length };
  if (simular) {
    console.log(`${JSON.stringify(modelo, null, 1)}\nSimulação: nada foi enviado.`);
    return;
  }
  const pasta = mkdtempSync(join(tmpdir(), "fx-modelo-"));
  try {
    writeFileSync(join(pasta, modelo.asset), dados);
    enviarAnexos(new Map([[modelo.asset, modelo]]), pasta);
  } finally {
    rmSync(pasta, { recursive: true, force: true });
  }
  console.log(JSON.stringify(modelo, null, 1));
}

/** Commita somente os caminhos dados, sem levar nada que outra pessoa tenha preparado. */
function enviarCommit(caminhos, mensagem) {
  if (git("branch", "--show-current").trim() !== "main") throw new Recusado("Publique a partir da branch main.");
  // A lista vai por arquivo: com muitos efeitos ela não caberia no comando.
  const lista = join(RAIZ, ".git", "publicar-caminhos");
  writeFileSync(lista, caminhos.map((c) => `:(literal)${c}`).join("\0"));
  const deArquivo = [`--pathspec-from-file=${lista}`, "--pathspec-file-nul"];
  git("add", ...deArquivo);
  const mudou = git("diff", "--cached", "--name-only", "--no-renames", "-z")
    .split("\0")
    .some((m) => caminhos.some((c) => m === c || m.startsWith(`${c}/`)));
  if (mudou) git("commit", "-q", "-m", mensagem, "--only", ...deArquivo);
  git("push", "-q", "origin", "main");
  console.log(mudou ? "GitHub: commit enviado." : "GitHub: nada novo para commitar.");
}

async function conferirCatalogo(esperado) {
  const r = await fetch(CATALOGO_URL, { cache: "no-store", headers: { "Cache-Control": "no-cache" } });
  if (!r.ok) throw new Error(`${CATALOGO_URL} respondeu ${r.status}`);
  const recebido = await r.json();
  if (!iguais(recebido, esperado))
    throw new Error(`O catálogo publicado (revisão ${recebido.revision}) difere do catalog.json (revisão ${esperado.revision}).`);
  console.log(`Catálogo no ar e igual ao catalog.json: revisão ${recebido.revision}, ${recebido.effects.length} efeitos.`);
}

async function principal() {
  let opcoes;
  try {
    opcoes = parseArgs({
      allowPositionals: true,
      options: { tudo: { type: "boolean" }, simular: { type: "boolean" }, sincronizar: { type: "boolean" }, modelo: { type: "string" } },
    });
  } catch (e) {
    throw new Recusado(e.message);
  }
  const { values, positionals } = opcoes;
  if (values.modelo !== undefined) {
    if (values.tudo || values.sincronizar || positionals.length > 0)
      throw new Recusado("Use --modelo <arquivo> sozinho ou com --simular.");
    return enviarModelo(values.modelo, values.simular);
  }
  if ([values.tudo, values.sincronizar, positionals.length > 0].filter(Boolean).length !== 1)
    throw new Recusado("Uso: node scripts/publicar.mjs <id>... | --tudo | --sincronizar  [--simular]\n     node scripts/publicar.mjs --modelo <arquivo>  [--simular]");

  const ids = values.tudo
    ? readdirSync(join(RAIZ, "pacotes"), { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name)
    : [...new Set(positionals)];

  // 1. Valida tudo antes de mudar qualquer coisa.
  const local = existsSync(CATALOGO) ? JSON.parse(readFileSync(CATALOGO, "utf8")) : { effects: [] };
  const remoto = convex("catalogo:estado", {});
  const noConvex = new Map(remoto.effects.map((e) => [e.id, formatar(e)]));
  const noCatalogo = new Map(local.effects.map((e) => [e.id, e]));
  const pacotes = [];
  const recusas = [];
  for (const id of ids) {
    try {
      const pacote = lerPacote(RAIZ, id);
      conferirVersao(pacote.efeito, noCatalogo.get(id));
      conferirVersao(pacote.efeito, noConvex.get(id));
      pacotes.push(pacote);
    } catch (e) {
      if (!(e instanceof Recusado)) throw e;
      recusas.push(e.message);
    }
  }
  if (recusas.length > 0) throw new Recusado(`Nada foi publicado. Corrija:\n${recusas.join("\n")}`);

  // 2. Calcula o catálogo final. Cada lote gravado no Convex sobe a revisão em 1.
  const mudancas = pacotes.map((p) => p.efeito).filter((e) => !iguais(e, noConvex.get(e.id)));
  const lotes = dividirEmLotes(mudancas);
  const ocultos = new Set(remoto.hidden);
  const finais = new Map([...noConvex, ...pacotes.map((p) => [p.efeito.id, p.efeito])]);
  const catalogo = montarCatalogo(
    remoto.revision + lotes.length,
    [...finais.values()].filter((e) => !ocultos.has(e.id)),
  );
  const conteudos = new Map(pacotes.flatMap((p) => [...p.conteudos]));
  const anexos = new Map(
    pacotes.flatMap(({ efeito }) => [...efeito.files, ...(efeito.cover ? [efeito.cover] : [])]).map((a) => [a.asset, a]),
  );

  console.log(`${pacotes.length} pacotes válidos, ${mudancas.length} novos ou alterados, ${anexos.size} anexos.`);
  for (const e of mudancas) console.log(`  ${noConvex.has(e.id) ? "altera" : "novo  "} ${e.id} v${e.version}${e.cover ? "" : " (sem capa)"}`);
  const falta = planejarGuarda(anexos);
  if (values.simular) {
    console.log(`Simulação: nada foi enviado. A revisão iria de ${remoto.revision} para ${catalogo.revision}.`);
    return;
  }

  // 3. GitHub primeiro: o catálogo do Convex nunca cita um arquivo que ainda não existe.
  mkdirSync(join(RAIZ, "arquivos"), { recursive: true });
  for (const [asset, dados] of conteudos) writeFileSync(join(RAIZ, "arquivos", asset), dados);
  writeFileSync(CATALOGO, `${JSON.stringify(catalogo, null, 1)}\n`);
  if (anexos.size > 0) enviarAnexos(anexos);
  const caminhos = [
    "catalog.json",
    ...[...anexos.keys()].map((a) => `arquivos/${a}`),
    ...pacotes.map((p) => `pacotes/${p.efeito.id}`),
    ...pacotes.filter((p) => p.efeito.cover).map((p) => `capas/${p.efeito.id}.webp`),
  ];
  enviarCommit(caminhos, `Catálogo: revisão ${catalogo.revision}`);

  // 4. Os bytes no Convex e, por último, o catálogo.
  await guardar(falta, conteudos);
  let revisao = remoto.revision;
  for (const lote of lotes) {
    revisao = convex("catalogo:publicar", { expectedRevision: revisao, effects: lote });
    console.log(`Convex: ${lote.length} efeitos gravados, revisão ${revisao}.`);
  }
  await conferirCatalogo(catalogo);
  const { apagados, total } = convex("arquivos:limpar", {});
  console.log(`Convex: ${apagados} arquivos sem uso apagados; ${emMB(total)} guardados.`);
}

principal().catch((e) => {
  console.error(e instanceof Recusado ? e.message : `Erro: ${e.message}\nCorrija a causa e rode o mesmo comando de novo; ele continua de onde parou.`);
  process.exitCode = 1;
});
