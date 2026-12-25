"""Recorta a asa esquerda da capa das asas de anjo: PNG com transparencia, 460x1024.

    python fontes/asas.py <pasta das capas originais>
"""
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

RAIZ = Path(__file__).resolve().parent.parent
LARGO, ALTO = 563, 1254
capa = Image.open(Path(sys.argv[1]) / "asas-anjo.png").convert("RGB").crop((0, 0, LARGO, ALTO))
# clara = pena; o fundo e o boneco sao escuros
r, g, b = capa.split()
claro = ImageChops.lighter(ImageChops.lighter(r, g), b)
vermelho = r.point(lambda v: max(0, min(255, round((v - 62) * 255 / 70))))
# as sombras entre as penas nao sao buracos: fecha o miolo
miolo = vermelho.filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.MinFilter(23)).filter(ImageFilter.GaussianBlur(3))
alfa = ImageChops.lighter(vermelho.filter(ImageFilter.GaussianBlur(0.8)), miolo)
# e o que ficou cercado de pena tambem e pena
cerco = alfa.point(lambda v: 255 if v > 90 else 0)
cerco = ImageOps.expand(cerco, 1, 0)
ImageDraw.floodfill(cerco, (0, 0), 128)
cerco = cerco.crop((1, 1, LARGO + 1, ALTO + 1)).point(lambda v: 0 if v == 128 else 255)
alfa = ImageChops.lighter(alfa, cerco.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.5)))
fora = Image.new("L", alfa.size)
d = ImageDraw.Draw(fora)
d.polygon([(563, 560), (547, 596), (522, 650), (470, 690), (420, 706), (368, 722), (318, 752), (290, 790), (270, 840),
           (264, 905), (250, 960), (236, 1030), (228, 1110), (205, 1190), (190, 1254), (563, 1254)], fill=255)
d.polygon([(400, 0), (563, 0), (563, 600), (548, 610), (470, 560), (400, 430)], fill=255)
fora = fora.filter(ImageFilter.GaussianBlur(1.5))
alfa = ImageChops.multiply(alfa, ImageChops.invert(fora))
# a capa corta as pontas na borda: some aos poucos em vez de parar numa linha
borda = Image.linear_gradient("L").rotate(90).resize((256, ALTO)).crop((0, 0, 256, ALTO))
suave = Image.new("L", alfa.size, 255)
suave.paste(borda.resize((30, ALTO)), (0, 0))
alfa = ImageChops.multiply(alfa, suave)
asa = capa.copy()
asa.putalpha(alfa)
# o corpo tapava a raiz: copias da propria asa, mais para dentro, por baixo
cheia = Image.new("RGBA", asa.size)
for dx, dy in ((250, 60), (190, 20), (130, -10), (70, -20)):
    copia = Image.new("RGBA", asa.size)
    copia.paste(asa, (dx, dy))
    a = copia.getchannel("A")
    # so onde o corpo estava, abaixo da linha do ombro
    dentro = Image.new("L", asa.size)
    ImageDraw.Draw(dentro).polygon([(543, 640), (470, 688), (366, 715), (270, 790), (240, 1000), (205, 1254), (400, 1254), (563, 960), (563, 640)], fill=255)
    a = ImageChops.multiply(a, dentro.filter(ImageFilter.GaussianBlur(5)))
    copia.putalpha(a)
    cheia = Image.alpha_composite(cheia, copia)
cheia = Image.alpha_composite(cheia, asa)
pasta = RAIZ / "pacotes" / "nuvem.corpo-asas-anjo"
pasta.mkdir(parents=True, exist_ok=True)
pronta = cheia.resize((460, 1024), Image.LANCZOS)
pronta.save(pasta / "texture.png", optimize=True)
print((pasta / "texture.png").stat().st_size)
