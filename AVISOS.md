# Avisos de licença

O código deste repositório é [AGPL-3.0-or-later](LICENSE), Copyright (C) 2026 CapCraft BR. Os itens abaixo são de terceiros e mantêm a própria licença. O aviso completo de cada efeito está em `pacotes/<id>/origem.json`.

## Transições (gl-transitions, MIT)

As 25 transições vêm do [gl-transitions](https://github.com/gl-transitions/gl-transitions), Copyright (c) 2017-present gl-transitions contributors. Foram portadas para WGSL e modificadas para o CapCraft BR. Texto da licença: [`licencas/MIT-gl-transitions.txt`](licencas/MIT-gl-transitions.txt).

| Efeito | Nome | Original | Autor |
|---|---|---|---|
| `nuvem.tr-chicote` | Câmera chicote | WhipPan | gre |
| `nuvem.tr-circulo` | Círculo de luz | CircleOpen | gre |
| `nuvem.tr-coracao` | Coração pulsante | HeartWipe | gre |
| `nuvem.tr-cubo` | Cubo giratório | Cube | gre |
| `nuvem.tr-estrela` | Estrela giratória | StarWipe | Ben Lucas |
| `nuvem.tr-falha-blocos` | Falha digital | GlitchDisplace | Matt DesLauriers |
| `nuvem.tr-falha-cores` | Cores tremidas | GlitchMemories | Gunnar Roth (baseada em trabalho de natewave) |
| `nuvem.tr-falha-faixas` | Falha em faixas | GlitchBands | Yoni Maltsman |
| `nuvem.tr-filme` | Filme queimado | FilmBurn | Anastasia Dunbar |
| `nuvem.tr-fita` | Fita antiga | VhsTracking | gre |
| `nuvem.tr-gota` | Gota d'água | WaterDrop | Paweł Płóciennik |
| `nuvem.tr-hexagonos` | Colmeia | Hexagonalize | Fernando Kuteken |
| `nuvem.tr-liquido` | Encher de água | LiquidFill | gre |
| `nuvem.tr-livro` | Página de livro | BookFlip | hong |
| `nuvem.tr-mel` | Mel escorrendo | HoneyDrip | gre |
| `nuvem.tr-ondas` | Ondas suaves | Ripple | gre |
| `nuvem.tr-papel` | Papel rasgado | PaperTear | gre |
| `nuvem.tr-porta` | Portas 3D | Doorway | gre |
| `nuvem.tr-raio` | Raios | LightningRift | gre |
| `nuvem.tr-reflexo` | Brilho de lente | LensFlare | gre |
| `nuvem.tr-rolo` | Rolagem 3D | CylinderRoll | gre |
| `nuvem.tr-sala` | Dentro do cubo | InsideCube | gre |
| `nuvem.tr-sonho` | Zoom dos sonhos | DreamyZoom | Zeh Fernando |
| `nuvem.tr-troca` | Troca de cartas | Swap | gre |
| `nuvem.tr-zoom` | Mergulho com zoom | SimpleZoom | 0gust1 |

## Modelo de pose (MediaPipe, Apache-2.0)

`pose_estimation_mediapipe_2023mar.onnx` acha as articulações para os efeitos que usam `body`. É o modelo de pose do MediaPipe, do Google, convertido de TFLite para ONNX e publicado pelo [OpenCV Zoo](https://github.com/opencv/opencv_zoo/tree/main/models/pose_estimation_mediapipe) sob a Apache License 2.0. A release `fx-v1` leva uma cópia sem alterações, com o hash no começo do nome.

- Tamanho: 5.557.238 bytes
- SHA-256: `9d89c599319a18fb7d2e28451a883476164543182bafca5f09eb2cf767ed2f3f`
- Texto da licença: [`licencas/Apache-2.0.txt`](licencas/Apache-2.0.txt)

## Capas ilustradas

As capas de rosto, corpo, mãos e de parte dos extras (figura escura com brilho), as máscaras de robô e capacete e a asa de anjo foram geradas por inteligência artificial para o CapCraft BR.

## Foto das capas

As capas feitas com o próprio efeito usam uma [foto de Sou Jest](https://unsplash.com/photos/2v921tlqdXE) no Unsplash, sob a licença do Unsplash.
