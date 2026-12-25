// Os bytes dos anexos. As funções são internas: enviar só pelo CLI do projeto.
// A leitura pública é GET /arquivo/<anexo>, em http.ts.
import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { QueryCtx } from "./_generated/server";
import { MAX_GUARDADO, MAX_PACOTE, anexoValido } from "./modelo";

const UMA_HORA = 60 * 60 * 1000;

export function lerGuardado(ctx: QueryCtx, asset: string) {
  return ctx.db
    .query("stored")
    .withIndex("by_asset", (q) => q.eq("asset", asset))
    .unique();
}

async function emUso(ctx: QueryCtx, asset: string): Promise<boolean> {
  const uso = await ctx.db
    .query("files")
    .withIndex("by_asset", (q) => q.eq("asset", asset))
    .first();
  return uso !== null;
}

/** O Convex documenta sha256 em base16; aceita também base64, usado em versões anteriores. */
function emHex(hash: string): string {
  if (/^[0-9a-f]{64}$/i.test(hash)) return hash.toLowerCase();
  return Array.from(atob(hash), (c) => c.charCodeAt(0).toString(16).padStart(2, "0")).join("");
}

/** Um anexo citado por algum efeito, ou null. */
export const abrir = internalQuery({
  args: { asset: v.string() },
  handler: async (ctx, { asset }) => {
    const guardado = await lerGuardado(ctx, asset);
    if (!guardado || !(await emUso(ctx, asset))) return null;
    return { storageId: guardado.storageId, bytes: guardado.bytes };
  },
});

export const listar = internalQuery({
  args: {},
  handler: async (ctx) =>
    (await ctx.db.query("stored").collect()).map(({ asset, sha256, bytes }) => ({ asset, sha256, bytes })),
});

/** Endereços de envio, válidos por uma hora. */
export const gerarEnvios = internalMutation({
  args: { quantos: v.number() },
  handler: async (ctx, { quantos }) => {
    if (!Number.isInteger(quantos) || quantos < 1 || quantos > 100)
      throw new ConvexError("Peça de 1 a 100 endereços.");
    const urls: string[] = [];
    for (let i = 0; i < quantos; i++) urls.push(await ctx.storage.generateUploadUrl());
    return urls;
  },
});

/** Liga os arquivos enviados aos nomes, conferindo hash, tamanho e o teto total. */
export const registrar = internalMutation({
  args: {
    anexos: v.array(
      v.object({ asset: v.string(), sha256: v.string(), bytes: v.number(), storageId: v.id("_storage") }),
    ),
  },
  handler: async (ctx, { anexos }) => {
    let total = (await ctx.db.query("stored").collect()).reduce((s, g) => s + g.bytes, 0);
    for (const a of anexos) {
      if (!anexoValido(a.asset) || !a.asset.startsWith(`${a.sha256.slice(0, 16)}-`) || a.bytes > MAX_PACOTE)
        throw new ConvexError(`${a.asset}: anexo inválido.`);
      const real = await ctx.db.system.get("_storage", a.storageId);
      if (!real || real.size !== a.bytes || emHex(real.sha256) !== a.sha256)
        throw new ConvexError(`${a.asset}: os bytes recebidos não conferem.`);
      if (await lerGuardado(ctx, a.asset)) {
        await ctx.storage.delete(a.storageId);
        continue;
      }
      total += a.bytes;
      if (total > MAX_GUARDADO) throw new ConvexError(`Passaria do teto de ${MAX_GUARDADO} bytes.`);
      await ctx.db.insert("stored", a);
    }
    return total;
  },
});

/**
 * Apaga o que nenhum efeito cita e envios abandonados, ambos com mais de uma hora:
 * antes disso, podem ser de outra publicação que ainda não terminou.
 */
export const limpar = internalMutation({
  args: {},
  handler: async (ctx) => {
    const limite = Date.now() - UMA_HORA;
    let apagados = 0;
    let total = 0;
    const registrados = new Set<string>();
    for (const g of await ctx.db.query("stored").collect()) {
      registrados.add(g.storageId);
      if (g._creationTime >= limite || (await emUso(ctx, g.asset))) {
        total += g.bytes;
        continue;
      }
      await ctx.storage.delete(g.storageId);
      await ctx.db.delete("stored", g._id);
      apagados++;
    }
    for (const f of await ctx.db.system.query("_storage").collect()) {
      if (registrados.has(f._id)) continue;
      if (f._creationTime < limite) {
        await ctx.storage.delete(f._id);
        apagados++;
      } else total += f.size;
    }
    return { apagados, total };
  },
});
