import { httpRouter } from "convex/server";
import { internal } from "./_generated/api";
import { httpAction } from "./_generated/server";
import type { Id } from "./_generated/dataModel";
import { anexoValido, montarCatalogo, tipoDoAnexo } from "./modelo";
import type { Catalogo } from "./modelo";

const etag = (revision: number) => `"fx-${revision}"`;

const http = httpRouter();

http.route({
  path: "/catalog",
  method: "GET",
  handler: httpAction(async (ctx, request) => {
    const cabecalhos = (revision: number) => ({
      "Cache-Control": "public, max-age=300",
      ETag: etag(revision),
    });

    const pedido = request.headers.get("If-None-Match");
    if (pedido) {
      const revision: number = await ctx.runQuery(internal.catalogo.revisao, {});
      // O servidor da frente acrescenta "-gzip" ao ETag quando comprime.
      const aceitos = pedido.split(",").map((t) => t.trim().replace(/^W\//, "").replace(/-gzip"$/, '"'));
      if (aceitos.includes("*") || aceitos.includes(etag(revision)))
        return new Response(null, { status: 304, headers: cabecalhos(revision) });
    }

    const lido: Catalogo = await ctx.runQuery(internal.catalogo.visivel, {});
    // Remonta para manter a ordem dos campos, que o Convex não garante no transporte.
    const catalogo = montarCatalogo(lido.revision, lido.effects);
    return new Response(JSON.stringify(catalogo), {
      headers: {
        ...cabecalhos(catalogo.revision),
        "Content-Type": "application/json; charset=utf-8",
      },
    });
  }),
});

const naoExiste = () =>
  new Response("Arquivo não encontrado.", {
    status: 404,
    headers: { "Cache-Control": "no-store", "Content-Type": "text/plain; charset=utf-8" },
  });

http.route({
  pathPrefix: "/arquivo/",
  method: "GET",
  handler: httpAction(async (ctx, request) => {
    const asset = new URL(request.url).pathname.slice("/arquivo/".length);
    if (!anexoValido(asset)) return naoExiste();
    const achado: { storageId: Id<"_storage">; bytes: number } | null = await ctx.runQuery(
      internal.arquivos.abrir,
      { asset },
    );
    if (!achado) return naoExiste();

    const { bytes } = achado;
    // Só "bytes=N-", para retomar um download; outras formas recebem o arquivo inteiro.
    const pedido = request.headers.get("Range")?.match(/^bytes=(\d+)-$/);
    const inicio = pedido ? Number(pedido[1]) : 0;
    if (pedido && inicio >= bytes)
      return new Response(null, {
        status: 416,
        headers: { "Accept-Ranges": "bytes", "Cache-Control": "no-store", "Content-Range": `bytes */${bytes}` },
      });

    const blob = await ctx.storage.get(achado.storageId);
    if (!blob) return naoExiste();
    const headers = new Headers({
      "Accept-Ranges": "bytes",
      "Cache-Control": "public, max-age=31536000, immutable",
      "Content-Length": String(bytes - inicio),
      "Content-Type": tipoDoAnexo(asset),
      "X-Content-Type-Options": "nosniff",
    });
    if (pedido) headers.set("Content-Range", `bytes ${inicio}-${bytes - 1}/${bytes}`);
    return new Response(pedido ? blob.slice(inicio) : blob, { status: pedido ? 206 : 200, headers });
  }),
});

export default http;
