# Contrato da biblioteca de efeitos

## Pacote (`pacotes/<id>/`)
- `id` = `nuvem.<nome>` (minúsculas, números e hífen). A pasta tem o mesmo nome do id.
- `effect.toml` + `effect.wgsl`, formato 2 do CapCraft; opcional `fixtures.toml` e uma imagem `texture.png` (PNG de até 1024 de lado).
- `origem.json`: `{"name":"Nome em PT-BR","group":"face|body|hands|phone|transition|extra","order":10,"needs":[],"author":"","license":"AGPL-3.0-or-later|MIT|Apache-2.0|BSD-2-Clause|BSD-3-Clause|CC0-1.0","source":"URL ou 'original'","notice":"texto de copyright a manter","minApp":1700,"tags":["palavras de busca"]}`
- Limite: 1.000.000 bytes por pacote. Sem marcas, sem código do Shadertoy, sem LYGIA. Nada com tema de demônio (id, nome ou tags).

## O que o efeito pede da imagem (`needs`)
| `needs` | O app entrega |
|---|---|
| `face` | O rosto principal: olhos, boca e pose |
| `person` | O recorte da pessoa, em `person(uv)`, mais `figure` e `drift` |
| `body` | As articulações: mãos, peito, cabeça e a direção para cima. Usa o modelo de pose, baixado na primeira vez |
| `hands` | Reservado: só vale em `origem.json` e no catálogo |

- A lista vai em `needs` na tabela `[effect]` do `effect.toml` e se repete em `origem.json`. As duas precisam ser iguais; só `hands` pode ficar apenas em `origem.json`, porque o app recusa um `effect.toml` com `hands`.
- Efeitos de mãos usam `needs = ["body"]` e `group` `hands`. Quem precisa do recorte e das articulações pede `["person", "body"]`.
- `needs` só vale com a tabela `[wgsl]`, nunca em transição.
- Comece o id por `nuvem.rosto-`, `nuvem.corpo-` ou `nuvem.maos-`: é assim que o app reconhece um efeito que ainda não foi baixado.
- Onde nada do que foi pedido aparece, o quadro fica sem o efeito.

### Campos em `Params`
Declare em `Params` só os campos que usar, com estes nomes. Eles não são parâmetros do `effect.toml`; o app os preenche a cada quadro. "Alturas" são alturas da imagem, e `uv` tem y para baixo.

| Campo | Pede | Conteúdo |
|---|---|---|
| `eye_a`, `eye_b`: vec4 | `face` | Lugar do olho (xy, uv), meia largura em alturas (z), presença de 0 a 1 (w) |
| `face`: vec4 | `face` | Direção para cima do rosto (xy, vetor unitário) e movimento para a direita e para cima dele (zw), em distâncias entre os olhos por segundo |
| `mouth`: vec4 | `face` | Meio da boca (xy, uv), meia largura em alturas (z), abertura em larguras da boca (w) |
| `pose`: vec4 | `face` | Giro para o lado em radianos (x), distância entre os cantos externos dos olhos em alturas (y), presença (z) |
| `figure`: vec4 | `person` | Meio da parte visível da pessoa (xy, uv) e alcance na horizontal e na vertical, em alturas (zw) |
| `drift`: vec2 | `person` | Movimento da pessoa na tela, em alturas por segundo, y para baixo |
| `hand_a`, `hand_b`: vec4 | `body` | Palma (xy, uv), tamanho da mão em alturas (z), presença (w). `hand_a` é a mão direita da pessoa |
| `chest`: vec4 | `body` | Meio dos ombros (xy, uv), metade da distância entre eles em alturas (z), presença (w) |
| `head`: vec4 | `body` | Nariz (xy, uv), distância dele aos ombros em alturas (z), presença (w) |
| `up`: vec2 | `body` | Do quadril para a cabeça, na tela, vetor unitário |

### Funções
- `person(uv) -> f32`: quanto da pessoa há ali, de 0 a 1. Sem `person` em `needs`, é sempre 0.
- `person_edge(uv) -> f32`: distância até o contorno da pessoa, em alturas; negativa por dentro, no máximo 0,25 para cada lado.
- `picture(uv, wide) -> vec4<f32>`: a cor de `texture.png`, com alfa não multiplicado; transparente fora dela. `wide` é a largura, em pixels, em que a imagem inteira é desenhada.

## Tabelas do `effect.toml`
- `[wgsl]`, com `entry = "effect.wgsl"`: para `kind = "effect"`.
- `[picture]`, com `file = "texture.png"`: obrigatória quando há `texture.png`, e só nesse caso.
- `[transition]`, com `entry = "effect.wgsl"`: para `kind = "transition"`, no lugar de `[wgsl]`. O shader declara `fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32>` e lê as duas cenas com `from_at(uv)` e `to_at(uv)`. Opcionais: `fallback`, a transição usada onde o shader não roda (sem ele, `cross-fade`), e `xfade`, o nome de uma transição do FFmpeg para exportar sem GPU.

## Capa (`capas/<id>.webp`)
Quadrada, 512x512, até 300.000 bytes; parada ou animada.

## Arquivos publicados
Cada arquivo vira um anexo com nome pelo conteúdo: `<16 primeiros hex do sha256>-<nome>`.
O app tenta, nesta ordem:
1. `https://proper-emu-902.convex.site/arquivo/<anexo>` (aceita `Range: bytes=N-`)
2. `https://github.com/davidsonpsoares-oss/capcraft-br-efeitos/releases/download/fx-v1/<anexo>`
3. `https://raw.githubusercontent.com/davidsonpsoares-oss/capcraft-br-efeitos/main/arquivos/<anexo>`

O modelo de pose, usado por `body`, fica só na release do GitHub (item 2), com o mesmo formato de nome: `9d89c599319a18fb-pose_estimation_mediapipe_2023mar.onnx`. O nome, o tamanho e o sha256 estão fixos no app; trocar o modelo pede uma versão nova do app.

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
