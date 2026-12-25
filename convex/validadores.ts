import { v } from "convex/values";
import { ARQUIVOS, GRUPOS, LICENCAS, NECESSIDADES, TIPOS } from "./modelo";

const um = <T extends string>(opcoes: readonly T[]) =>
  v.union(...opcoes.map((o) => v.literal(o)));

export const vArquivo = um(ARQUIVOS);

/** Os campos simples de um efeito, como estão no contrato. */
export const vCampos = {
  id: v.string(),
  version: v.number(),
  minApp: v.number(),
  kind: um(TIPOS),
  group: um(GRUPOS),
  category: v.string(),
  name: v.string(),
  tags: v.array(v.string()),
  order: v.number(),
  needs: v.array(um(NECESSIDADES)),
  author: v.string(),
  license: um(LICENCAS),
  source: v.string(),
  bytes: v.number(),
};

const vAnexo = { asset: v.string(), sha256: v.string(), bytes: v.number() };

export const vEfeito = v.object({
  ...vCampos,
  cover: v.union(v.null(), v.object(vAnexo)),
  files: v.array(v.object({ name: vArquivo, ...vAnexo })),
});
