"""Prepara as capas: PNG grande -> capas/<id>.webp de 512x512. Uso: python capas.py <pasta dos PNG>"""
import io, pathlib, sys
from PIL import Image
IDS = {
    **{n: "nuvem.rosto-" + n for n in ("fogo-olhos", "laser", "olhos-eletricos", "boca-dragao", "mascara-robo",
                                       "capacete", "olhos-gigantes", "caricatura", "rosto-desenho")},
    **{n: "nuvem.corpo-" + n for n in ("aura-energia", "asas-anjo", "clones", "fantasma", "circulo-magico",
                                       "portal", "escudo", "explosao-velocidade")},
    **{n: "nuvem.maos-" + n for n in ("esferas", "fogo-maos", "raios-maos")},
    **{n: "nuvem.ex-" + n for n in ("buraco-negro", "prisma", "raios-de-luz", "neon", "fumaca", "runas")},
}
origem, destino = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent.parent / "capas"
total = 0
for nome, ident in IDS.items():
    im = Image.open(origem / f"{nome}.png").convert("RGB").resize((512, 512), Image.LANCZOS)
    for q in (88, 82, 75, 65):
        b = io.BytesIO(); im.save(b, "WEBP", quality=q, method=6)
        if b.tell() <= 60_000: break
    (destino / f"{ident}.webp").write_bytes(b.getvalue()); total += b.tell()
print(len(IDS), "capas,", total // 1024, "KB; maior", max(f.stat().st_size for f in destino.glob("*.webp")))
