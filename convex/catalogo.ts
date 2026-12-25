// Tudo aqui é interno: só quem tem acesso ao projeto chama, pelo CLI.
// A única porta pública é GET /catalog, em http.ts.
import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import type { Doc, Id } from "./_generated/dataModel";
import { formatar, montarCatalogo, problemas } from "./modelo";
import type { Efeito } from "./modelo";
import { lerGuardado } from "./arquivos";
import { vEfeito } from "./validadores";

const MAX_POR_LOTE = 50;

async function lerRevisao(ctx: QueryCtx): Promise<number> {
  return (await ctx.db.query("meta").first())?.revision ?? 0;
}

async function subirRevisao(ctx: MutationCtx): Promise<number> {
  const meta = await ctx.db.query("meta").first();
  if (!meta) {
    await ctx.db.insert("meta", { revision: 1 });
    return 1;
  }
  await ctx.db.patch("meta", meta._id, { revision: meta.revision + 1 });
  return meta.revision + 1;
}

function buscar(ctx: QueryCtx, id: string) {
  return ctx.db
    .query("effects")
    .withIndex("by_effect_id", (q) => q.eq("id", id))
    .unique();
}

async function apagarArquivos(ctx: MutationCtx, effect: Id<"effects">) {
  const antigos = await ctx.db
    .query("files")
    .withIndex("by_effect", (q) => q.eq("effect", effect))
    .collect();
  for (const f of antigos) await ctx.db.delete("files", f._id);
}

/** Todos os efeitos, no formato do contrato. O catálogo é pequeno e inteiro por natureza. */
async function lerTudo(ctx: QueryCtx) {
  const [docs, files] = await Promise.all([
    ctx.db.query("effects").collect(),
    ctx.db.query("files").collect(),
  ]);
  const porEfeito = new Map<Id<"effects">, Doc<"files">[]>();
  for (const f of files) {
    const lista = porEfeito.get(f.effect);
    if (lista) lista.push(f);
    else porEfeito.set(f.effect, [f]);
  }
  return docs.map((d) => {
    const linhas = porEfeito.get(d._id) ?? [];
    const arquivos: Efeito["files"] = [];
    for (const { name, asset, sha256, bytes } of linhas)
      if (name !== "cover") arquivos.push({ name, asset, sha256, bytes });
    const cover = linhas.find((f) => f.name === "cover") ?? null;
    return { hidden: d.hidden, efeito: formatar({ ...d, cover, files: arquivos }) };
  });
}

export const revisao = internalQuery({
  args: {},
  handler: (ctx) => lerRevisao(ctx),
});

/** O que GET /catalog devolve: apenas os visíveis. */
export const visivel = internalQuery({
  args: {},
  handler: async (ctx) => {
    const tudo = await lerTudo(ctx);
    return montarCatalogo(
      await lerRevisao(ctx),
      tudo.filter((e) => !e.hidden).map((e) => e.efeito),
    );
  },
});

/** Estado completo, com os ocultos; usado por scripts/publicar.mjs. */
export const estado = internalQuery({
  args: {},
  handler: async (ctx) => {
    const tudo = await lerTudo(ctx);
    return {
      revision: await lerRevisao(ctx),
      hidden: tudo.filter((e) => e.hidden).map((e) => e.efeito.id),
      effects: tudo.map((e) => e.efeito),
    };
  },
});

/**
 * Cria ou substitui um lote de efeitos com seus arquivos, numa transação só.
 * `expectedRevision` impede que duas publicações ao mesmo tempo se misturem.
 * Um efeito oculto continua oculto.
 */
export const publicar = internalMutation({
  args: { expectedRevision: v.number(), effects: v.array(vEfeito) },
  handler: async (ctx, args) => {
    const atual = await lerRevisao(ctx);
    if (atual !== args.expectedRevision)
      throw new ConvexError(
        `A revisão no Convex é ${atual}, não ${args.expectedRevision}. Rode a publicação de novo.`,
      );
    if (args.effects.length === 0 || args.effects.length > MAX_POR_LOTE)
      throw new ConvexError(`Envie de 1 a ${MAX_POR_LOTE} efeitos por lote.`);
    if (new Set(args.effects.map((e) => e.id)).size !== args.effects.length)
      throw new ConvexError("O lote tem ids repetidos.");

    for (const efeito of args.effects) {
      const erros = problemas(efeito);
      if (erros.length > 0) throw new ConvexError(`${efeito.id}: ${erros.join("; ")}`);
      const { cover, files, ...campos } = efeito;
      for (const a of cover ? [...files, cover] : files) {
        const guardado = await lerGuardado(ctx, a.asset);
        if (guardado?.sha256 !== a.sha256 || guardado.bytes !== a.bytes)
          throw new ConvexError(`${efeito.id}: ${a.asset} ainda não está guardado no Convex.`);
      }
      const antigo = await buscar(ctx, efeito.id);
      if (antigo && antigo.version > efeito.version)
        throw new ConvexError(`${efeito.id}: a versão publicada (${antigo.version}) é maior.`);

      let effect: Id<"effects">;
      if (antigo) {
        effect = antigo._id;
        await ctx.db.replace("effects", effect, { ...campos, hidden: antigo.hidden });
        await apagarArquivos(ctx, effect);
      } else {
        effect = await ctx.db.insert("effects", { ...campos, hidden: false });
      }
      for (const f of files) await ctx.db.insert("files", { effect, ...f });
      if (cover) await ctx.db.insert("files", { effect, name: "cover", ...cover });
    }
    return await subirRevisao(ctx);
  },
});

/** Oculta (hidden: true) ou volta a mostrar (hidden: false) um efeito. */
export const ocultar = internalMutation({
  args: { id: v.string(), hidden: v.boolean() },
  handler: async (ctx, { id, hidden }) => {
    const efeito = await buscar(ctx, id);
    if (!efeito) throw new ConvexError(`${id} não está publicado.`);
    if (efeito.hidden === hidden) return await lerRevisao(ctx);
    await ctx.db.patch("effects", efeito._id, { hidden });
    return await subirRevisao(ctx);
  },
});

/** Tira o efeito do catálogo. Os bytes saem com arquivos:limpar; o GitHub não muda. */
export const remover = internalMutation({
  args: { id: v.string() },
  handler: async (ctx, { id }) => {
    const efeito = await buscar(ctx, id);
    if (!efeito) throw new ConvexError(`${id} não está publicado.`);
    await apagarArquivos(ctx, efeito._id);
    await ctx.db.delete("effects", efeito._id);
    return await subirRevisao(ctx);
  },
});
