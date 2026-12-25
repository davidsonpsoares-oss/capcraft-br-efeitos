"""Recorta a mascara de robo e o capacete das capas: PNG com transparencia, 768x768.

    python fontes/mascaras.py <pasta das capas originais>
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

RAIZ = Path(__file__).resolve().parent.parent
MEIO, LADO = 627, 768
# metade direita, de cima para baixo, em pixels da capa de 1254
ROBO = [(627, 31), (690, 36), (750, 56), (800, 86), (850, 130), (885, 185), (908, 240), (921, 296), (925, 360),
        (922, 420), (912, 480), (898, 535), (884, 574), (872, 640), (856, 684), (827, 722), (790, 755), (745, 795),
        (697, 832), (660, 846), (627, 850)]
CAPACETE = [(627, 21), (680, 24), (725, 34), (742, 58), (790, 97), (840, 130), (885, 178), (915, 228), (940, 277),
            (952, 325), (975, 348), (988, 380), (994, 408), (1010, 432), (1017, 480), (1014, 540), (1000, 590),
            (978, 628), (950, 648), (938, 672), (925, 700), (900, 728), (850, 775), (800, 822), (783, 831)]
# o rosto aparece aqui: entre o visor e as pecas do queixo
BOCA = [(627, 549), (665, 556), (705, 582), (750, 603), (800, 588), (850, 562), (905, 532), (912, 560), (908, 594),
        (838, 664), (812, 720), (783, 831), (783, 940), (627, 940)]


def recorte(pontos, macio=3, escala=4):
    contorno = [(x, y) for x, y in pontos] + [(2 * MEIO - x, y) for x, y in reversed(pontos)]
    m = Image.new("L", (1254 * escala // 2, 1254 * escala // 2))
    ImageDraw.Draw(m).polygon([(x * escala / 2, y * escala / 2) for x, y in contorno], fill=255)
    m = m.resize((1254, 1254), Image.LANCZOS).filter(ImageFilter.GaussianBlur(macio))
    m = m.point(lambda v: max(0, min(255, round((v - 127) * macio + 127))))  # tira as quinas do poligono
    return m.filter(ImageFilter.GaussianBlur(1.4))


def salvar(origem, id, contorno, janela, macio, tampa=None):
    capa = Image.open(origem).convert("RGB")
    alfa = recorte(contorno, macio)
    if tampa:
        alfa = Image.composite(Image.new("L", alfa.size), alfa, recorte(tampa))
    capa.putalpha(alfa)
    # cor de dentro espalhada para fora do contorno, para a borda nao puxar o fundo da capa
    cheia = capa.convert("RGB")
    for raio in (2, 4, 8, 16):
        cor = Image.merge("RGBA", (*[c for c in Image.composite(cheia, Image.new("RGB", cheia.size), alfa).split()], alfa))
        borrada = cor.filter(ImageFilter.GaussianBlur(raio))
        cheia = Image.composite(cheia, borrada.convert("RGB"), alfa.point(lambda v: 255 if v > 200 else 0))
    cheia.putalpha(alfa)
    pasta = RAIZ / "pacotes" / id
    pasta.mkdir(parents=True, exist_ok=True)
    pronta = cheia.crop(janela).resize((LADO, LADO), Image.LANCZOS)
    pronta.save(pasta / "texture.png", optimize=True)
    print(id, (pasta / "texture.png").stat().st_size)


capas = Path(sys.argv[1])
salvar(capas / "mascara-robo.png", "nuvem.rosto-mascara-robo", ROBO, (187, 0, 1067, 880), 14)
salvar(capas / "capacete.png", "nuvem.rosto-capacete", CAPACETE, (187, 0, 1067, 880), 5, BOCA)
