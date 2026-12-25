# Contrato da biblioteca de efeitos

## Pacote (`pacotes/<id>/`)
- `id` = `nuvem.<nome>` (minúsculas, números e hífen). A pasta tem o mesmo nome do id.
- `effect.toml` + `effect.wgsl`, formato 2 do CapCraft; opcional `fixtures.toml` e uma imagem `texture.png`.
- `origem.json`: `{"name":"Nome em PT-BR","group":"face|body|hands|phone|transition|extra","order":10,"needs":[],"author":"","license":"AGPL-3.0-or-later|MIT|Apache-2.0|BSD-2-Clause|BSD-3-Clause|CC0-1.0","source":"URL ou 'original'","notice":"texto de copyright a manter","minApp":1700,"tags":["palavras de busca"]}`
- Limite: 1 MB por pacote. Sem marcas, sem código do Shadertoy, sem LYGIA. Nada com tema de demônio (id, nome ou tags).

## Capa (`capas/<id>.webp`)
Quadrada, 512x512, até 300 KB; parada ou animada.

## Arquivos publicados
Cada arquivo vira um anexo com nome pelo conteúdo: `<16 primeiros hex do sha256>-<nome>`.
O app tenta, nesta ordem:
1. `https://proper-emu-902.convex.site/arquivo/<anexo>` (aceita `Range: bytes=N-`)
2. `https://github.com/davidsonpsoares-oss/capcraft-br-efeitos/releases/download/fx-v1/<anexo>`
3. `https://raw.githubusercontent.com/davidsonpsoares-oss/capcraft-br-efeitos/main/arquivos/<anexo>`

Os modelos de corpo e mãos ficam só na release do GitHub (item 2), com o mesmo formato de nome.

## Catálogo (`GET https://proper-emu-902.convex.site/catalog`, cópia em `catalog.json` na raiz do repositório)
```json
{"version":1,"revision":12,"effects":[{
  "id":"nuvem.olhos-laser","version":1,"minApp":1700,"kind":"effect","group":"face","category":"Face",
  "name":"Olhos laser","tags":["laser"],"order":10,"needs":["face"],
  "author":"CapCraft BR","license":"AGPL-3.0-or-later","source":"original",
  "bytes":12345,
  "cover":{"asset":"0123456789abcdef-nuvem.olhos-laser.webp","sha256":"<64 hex>","bytes":40000},
  "files":[{"name":"effect.toml","asset":"…-effect.toml","sha256":"<64 hex>","bytes":900}]
}]}
```
`cover` pode ser `null`. `name` em `files` é um destes: effect.toml, effect.wgsl, fixtures.toml, texture.png.
O app ignora itens com `minApp` maior que o dele, licença fora da lista, ou dados inválidos.
