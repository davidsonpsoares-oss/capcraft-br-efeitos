# Efeitos do CapCraft BR

Biblioteca de efeitos que o CapCraft BR baixa sob demanda. O app lê o catálogo, mostra as capas e só baixa os arquivos do efeito que a pessoa escolher.

- **Catálogo:** `https://proper-emu-902.convex.site/catalog`, com uma cópia em [`catalog.json`](catalog.json).
- **Arquivos:** `https://proper-emu-902.convex.site/arquivo/<anexo>`. A cópia de reserva são os anexos da release [`fx-v1`](https://github.com/davidsonpsoares-oss/capcraft-br-efeitos/releases/tag/fx-v1), e a pasta `arquivos/`.
- **Regras:** o formato dos pacotes, das capas e do catálogo está em [`CONTRATO.md`](CONTRATO.md).

| Pasta | Conteúdo |
|---|---|
| `pacotes/<id>/` | Fonte de cada efeito: `effect.toml`, `effect.wgsl` e `origem.json` |
| `capas/<id>.webp` | Capa, 512x512, até 300 KB |
| `arquivos/` | Cópia dos anexos; gerada pelo script, não edite |
| `convex/` | Banco do catálogo e a rota `/catalog` |
| `scripts/` | Publicação, testes e conferência |
| `licencas/` | Textos das licenças de terceiros, citados em [`AVISOS.md`](AVISOS.md) |

## Publicar

Você precisa do Node 24, do `gh` com acesso a este repositório e do CLI do Convex com acesso ao projeto `capcraft-efeitos`. O arquivo `.env.local`, que não vai para o repositório, diz qual é o projeto. Na primeira vez, rode `npm install`.

```sh
node scripts/testar.mjs                             # testes da validação, sem rede
node scripts/publicar.mjs nuvem.olhos-laser --simular   # confere, sem enviar nada
node scripts/publicar.mjs nuvem.olhos-laser         # publica um ou mais ids
node scripts/publicar.mjs --tudo                    # publica todos os pacotes
node scripts/publicar.mjs --modelo corpo.onnx       # envia um modelo só à release
node scripts/conferir-nuvem.mjs                     # depois de publicar: baixa tudo e confere
```

O script valida tudo antes de começar. Depois envia os anexos à release, faz commit e push dos arquivos desses efeitos, guarda os bytes no Convex e, por último, grava o catálogo. Assim o catálogo nunca cita um arquivo que ainda não existe. Se algo falhar no meio, rode o mesmo comando de novo.

- Se `effect.toml`, `effect.wgsl`, `fixtures.toml` ou `texture.png` mudar, aumente `version` no `effect.toml`. Sem isso, o script recusa.
- Capa, nome, ordem e palavras de busca podem mudar sem subir a versão.
- O Convex guarda até 100 MB; acima disso o script recusa. Arquivos que nenhum efeito usa são apagados de lá no fim.
- Efeitos com tema de demônio são recusados.
- `--simular` também funciona com `--modelo`.
- Um efeito sem capa é publicado com `cover: null`.

## Conferir o que está no ar

`node scripts/conferir-nuvem.mjs` só lê. Ele baixa o catálogo e todos os arquivos do Convex e, à parte, tudo de novo só pelo GitHub (release, com o modelo de pose, e pasta `arquivos/`). Confere tamanho e sha256, compara os dois catálogos e procura temas recusados. Para em no máximo 90 segundos e sai com código 1 se achar qualquer falha. Logo depois de publicar, o `catalog.json` do GitHub pode levar 5 minutos para atualizar.

## Ocultar ou remover

```sh
npx convex run --prod catalogo:ocultar "{\"id\":\"nuvem.olhos-laser\",\"hidden\":true}"
npx convex run --prod catalogo:remover "{\"id\":\"nuvem.olhos-laser\"}"
node scripts/publicar.mjs --sincronizar             # atualiza o catalog.json e limpa o Convex
```

Use `"hidden":false` para mostrar de novo. Os comandos acima são para o Git Bash. No PowerShell 7, escreva o JSON entre aspas simples: `'{"id":"nuvem.olhos-laser"}'`.

`remover` não apaga os arquivos do GitHub. Se a pasta continuar em `pacotes/`, o próximo `--tudo` publica o efeito de novo.

## Mudar o servidor

Depois de editar `convex/`, rode `npx convex deploy` antes de publicar: o servidor recusa o que a versão dele não conhece. Todas as funções são internas; as únicas portas públicas são `GET /catalog` e `GET /arquivo/<anexo>`.

## Licenças

O código deste repositório é [AGPL-3.0-or-later](LICENSE). Cada efeito tem a própria licença, autoria, origem e aviso de copyright em `pacotes/<id>/origem.json`. São aceitas AGPL-3.0-or-later, MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause e CC0-1.0. Não entram marcas, código do Shadertoy nem LYGIA.

Os créditos das transições (gl-transitions, MIT) e do modelo de pose (MediaPipe, Apache-2.0) estão em [`AVISOS.md`](AVISOS.md).
