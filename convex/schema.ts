import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";
import { vArquivo, vCampos } from "./validadores";

export default defineSchema({
  effects: defineTable({ ...vCampos, hidden: v.boolean() }).index("by_effect_id", ["id"]),
  // Os arquivos do pacote (effect.toml...) e a capa, uma linha por anexo.
  files: defineTable({
    effect: v.id("effects"),
    name: v.union(vArquivo, v.literal("cover")),
    asset: v.string(),
    sha256: v.string(),
    bytes: v.number(),
  })
    .index("by_effect", ["effect"])
    .index("by_asset", ["asset"]),
  // Os bytes de cada anexo, no armazenamento do Convex. Efeitos podem dividir um anexo.
  stored: defineTable({
    asset: v.string(),
    sha256: v.string(),
    bytes: v.number(),
    storageId: v.id("_storage"),
  }).index("by_asset", ["asset"]),
  // Uma linha só. A revisão sobe a cada mudança visível no catálogo.
  meta: defineTable({ revision: v.number() }),
});
