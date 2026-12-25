// Regras e formato do catálogo (CONTRATO.md). Sem importações de propósito:
// o Convex e os scripts do Node usam este mesmo arquivo.

export const REVISAO_DO_FORMATO = 1;

/**
 * Entra no ETag de GET /catalog. Suba quando formatar, comparar ou montarCatalogo
 * passarem a devolver outro texto para os mesmos efeitos: sem isso, quem tem a
 * lista antiga recebe 304 até a próxima publicação.
 */
export const REVISAO_DA_MONTAGEM = 1;

export function etagDoCatalogo(revision: number): string {
  return `"fx-${REVISAO_DO_FORMATO}.${REVISAO_DA_MONTAGEM}-${revision}"`;
}

/** Na ordem em que os grupos aparecem no catálogo. */
export const GRUPOS = ["face", "body", "hands", "phone", "transition", "extra"] as const;
export const TIPOS = ["effect", "filter", "transition", "generator"] as const;
export const NECESSIDADES = ["face", "person", "body", "hands"] as const;
export const LICENCAS = [
  "AGPL-3.0-or-later",
  "MIT",
  "Apache-2.0",
  "BSD-2-Clause",
  "BSD-3-Clause",
  "CC0-1.0",
] as const;
/** Na ordem em que os arquivos aparecem no catálogo. */
export const ARQUIVOS = ["effect.toml", "effect.wgsl", "fixtures.toml", "texture.png"] as const;

export const MAX_PACOTE = 1_000_000;
export const MAX_CAPA = 300_000;
/** Teto do que guardamos no Convex; o plano grátis inclui 1 GB. */
export const MAX_GUARDADO = 100_000_000;

export type Capa = { asset: string; sha256: string; bytes: number };
export type Arquivo = Capa & { name: (typeof ARQUIVOS)[number] };
export type Efeito = {
  id: string;
  version: number;
  minApp: number;
  kind: (typeof TIPOS)[number];
  group: (typeof GRUPOS)[number];
  category: string;
  name: string;
  tags: string[];
  order: number;
  needs: (typeof NECESSIDADES)[number][];
  author: string;
  license: (typeof LICENCAS)[number];
  source: string;
  bytes: number;
  cover: Capa | null;
  files: Arquivo[];
};
export type Catalogo = { version: number; revision: number; effects: Efeito[] };

const ID = /^nuvem\.[a-z0-9]+(-[a-z0-9]+)*$/;

export function idValido(id: string): boolean {
  return ID.test(id) && id.length <= 64;
}

const ANEXO =
  /^[0-9a-f]{16}-(effect\.toml|effect\.wgsl|fixtures\.toml|texture\.png|nuvem\.[a-z0-9]+(-[a-z0-9]+)*\.webp)$/;

export function anexoValido(asset: string): boolean {
  return asset.length <= 100 && ANEXO.test(asset);
}

export function tipoDoAnexo(asset: string): string {
  if (asset.endsWith(".webp")) return "image/webp";
  if (asset.endsWith(".png")) return "image/png";
  return "text/plain; charset=utf-8";
}

/** Temas que não entram na biblioteca, com ou sem acento. */
export function temaRecusado(textos: string[]): string | null {
  for (const t of textos) {
    const achado = t.normalize("NFD").replace(/\p{M}/gu, "").match(/demoni|\bdemons?\b|devil|capeta|diabo/i);
    if (achado) return t;
  }
  return null;
}

/** Deixa só os campos do contrato, sempre na mesma ordem. */
export function formatar(e: Efeito): Efeito {
  const posicao = (a: Arquivo) => ARQUIVOS.indexOf(a.name);
  return {
    id: e.id,
    version: e.version,
    minApp: e.minApp,
    kind: e.kind,
    group: e.group,
    category: e.category,
    name: e.name,
    tags: [...e.tags],
    order: e.order,
    needs: [...e.needs],
    author: e.author,
    license: e.license,
    source: e.source,
    bytes: e.bytes,
    cover: e.cover && { asset: e.cover.asset, sha256: e.cover.sha256, bytes: e.cover.bytes },
    files: [...e.files]
      .sort((a, b) => posicao(a) - posicao(b))
      .map((f) => ({ name: f.name, asset: f.asset, sha256: f.sha256, bytes: f.bytes })),
  };
}

export function comparar(a: Efeito, b: Efeito): number {
  return (
    GRUPOS.indexOf(a.group) - GRUPOS.indexOf(b.group) ||
    a.order - b.order ||
    (a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
  );
}

export function montarCatalogo(revision: number, efeitos: Efeito[]): Catalogo {
  return {
    version: REVISAO_DO_FORMATO,
    revision,
    effects: efeitos.map(formatar).sort(comparar),
  };
}

/** Lista os problemas de uma entrada do catálogo; vazia quando está tudo certo. */
export function problemas(e: Efeito): string[] {
  const p: string[] = [];
  const inteiro = (n: number, min: number) => Number.isSafeInteger(n) && n >= min;
  const texto = (s: string, max: number) => s.trim() === s && s.length > 0 && s.length <= max;
  const repetido = (l: string[]) => new Set(l).size !== l.length;

  if (!idValido(e.id)) p.push(`id inválido: "${e.id}" (use nuvem.<minúsculas, números e hífen>)`);
  const tema = temaRecusado([e.id, e.name, ...e.tags]);
  if (tema !== null) p.push(`tema recusado: "${tema}" (nada de demônio na biblioteca)`);
  if (!inteiro(e.version, 1)) p.push("version deve ser um inteiro a partir de 1");
  if (!inteiro(e.minApp, 1)) p.push("minApp deve ser um inteiro a partir de 1");
  if (!inteiro(e.order, 0)) p.push("order deve ser um inteiro a partir de 0");
  if (!(GRUPOS as readonly string[]).includes(e.group)) p.push(`group inválido: "${e.group}"`);
  if (!(TIPOS as readonly string[]).includes(e.kind)) p.push(`kind inválido: "${e.kind}"`);
  if (!(LICENCAS as readonly string[]).includes(e.license))
    p.push(`licença não permitida: "${e.license}"`);
  if (!texto(e.name, 60)) p.push("name vazio, com espaço sobrando ou acima de 60 caracteres");
  if (!texto(e.category, 40)) p.push("category vazia ou acima de 40 caracteres");
  if (!texto(e.author, 120)) p.push("author vazio ou acima de 120 caracteres");
  if (e.source !== "original" && !/^https:\/\/[^\s]{3,300}$/.test(e.source))
    p.push('source deve ser "original" ou um endereço https');
  if (e.tags.length > 20 || repetido(e.tags) || !e.tags.every((t) => texto(t, 40)))
    p.push("tags: até 20, sem repetir, cada uma com 1 a 40 caracteres");
  if (repetido(e.needs) || !e.needs.every((n) => (NECESSIDADES as readonly string[]).includes(n)))
    p.push(`needs aceita apenas ${NECESSIDADES.join(", ")}, sem repetir`);

  const anexo = (a: Capa, nome: string) => {
    if (!/^[0-9a-f]{64}$/.test(a.sha256)) p.push(`${nome}: sha256 inválido`);
    if (a.asset !== `${a.sha256.slice(0, 16)}-${nome}`) p.push(`${nome}: nome do anexo inválido`);
    if (!inteiro(a.bytes, 1)) p.push(`${nome}: tamanho inválido`);
  };
  for (const f of e.files) anexo(f, f.name);
  const nomes: string[] = e.files.map((f) => f.name);
  if (repetido(nomes)) p.push("arquivo repetido");
  if (!nomes.every((n) => (ARQUIVOS as readonly string[]).includes(n)))
    p.push("arquivo com nome não permitido");
  for (const n of ["effect.toml", "effect.wgsl"]) if (!nomes.includes(n)) p.push(`falta ${n}`);
  if (e.bytes !== e.files.reduce((s, f) => s + f.bytes, 0))
    p.push("bytes não é a soma dos arquivos");
  if (e.bytes > MAX_PACOTE) p.push(`pacote com ${e.bytes} bytes; o limite é ${MAX_PACOTE}`);
  if (e.cover) {
    anexo(e.cover, `${e.id}.webp`);
    if (e.cover.bytes > MAX_CAPA)
      p.push(`capa com ${e.cover.bytes} bytes; o limite é ${MAX_CAPA}`);
  }
  return p;
}
