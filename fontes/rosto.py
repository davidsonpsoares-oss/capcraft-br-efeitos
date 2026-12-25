"""Gera os pacotes nuvem.rosto-*: o que todos compartilham fica aqui uma vez so.

    python fontes/rosto.py
"""
import json
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent / "pacotes"

COMUM = '''// eye_a, eye_b: each eye's place (xy, uv), half width in heights (z), presence (w).
// face: the face's up on screen (xy), its drift in spans a second (zw).
// mouth: its middle (xy, uv), half width in heights (z), opening in widths (w).
// pose: turn aside in radians (x), the eyes' span in heights (y), presence (z).
struct Params { eye_a: vec4<f32>, eye_b: vec4<f32>, face: vec4<f32>, mouth: vec4<f32>, pose: vec4<f32>, amount: f32, size: f32, hue: f32 }

/// A number for a lattice point, 0..1, the same on every GPU.
fn chance(p: vec2<i32>, salt: u32) -> f32 {
    var n = bitcast<u32>(p.x) * 0x9E3779B1u ^ bitcast<u32>(p.y) * 0x85EBCA77u ^ salt * 0xC2B2AE3Du;
    n = (n ^ (n >> 15u)) * 0x2C1B3C6Du;
    n = (n ^ (n >> 12u)) * 0x297A2D39u;
    return f32((n ^ (n >> 15u)) >> 8u) / 16777216.0;
}

/// Smooth noise, 0..1.
fn drifted(p: vec2<f32>, salt: u32) -> f32 {
    let c = floor(p);
    let f = p - c;
    let s = f * f * (3.0 - 2.0 * f);
    let i = vec2<i32>(c);
    return mix(
        mix(chance(i, salt), chance(i + vec2<i32>(1, 0), salt), s.x),
        mix(chance(i + vec2<i32>(0, 1), salt), chance(i + vec2<i32>(1, 1), salt), s.x),
        s.y,
    );
}

/// Light of hue `degrees`, its strongest channel one.
fn hued(degrees: f32) -> vec3<f32> {
    let h = fract(degrees / 360.0) * 6.0;
    let c = clamp(vec3<f32>(abs(h - 3.0) - 1.0, 2.0 - abs(h - 2.0), 2.0 - abs(h - 4.0)), vec3<f32>(0.0), vec3<f32>(1.0));
    return c * c;
}

fn aspect() -> f32 {
    return frame.size.x / max(frame.size.y, 1.0);
}

/// `uv` seen from `from`, along the face's right and up, in the eyes' spans.
fn seen_from(uv: vec2<f32>, origin: vec2<f32>) -> vec2<f32> {
    let d = (uv - origin) * vec2<f32>(aspect(), 1.0) / max(params.pose.y, 1e-5);
    let up = params.face.xy;
    return vec2<f32>(dot(d, vec2<f32>(-up.y, up.x)), dot(d, up));
}

/// The way back: where on the picture the point `at` seen from `from` is.
fn put_back(at: vec2<f32>, origin: vec2<f32>) -> vec2<f32> {
    let up = params.face.xy;
    let d = vec2<f32>(-up.y, up.x) * at.x + up * at.y;
    return origin + d * params.pose.y / vec2<f32>(aspect(), 1.0);
}

/// Halfway between the eyes.
fn between() -> vec2<f32> {
    return (params.eye_a.xy + params.eye_b.xy) * 0.5;
}

/// `light` added over `c`, seen where a cut-out picture is not, hiding
/// `hides` of what is behind it.
fn lit(c: vec4<f32>, light: vec3<f32>, hides: f32) -> vec4<f32> {
    let shine = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    let alpha = max(c.a, max(hides, shine * (1.0 - c.a)));
    let sum = c.rgb * c.a * (1.0 - hides) + light;
    return vec4<f32>(sum / max(alpha, 1e-4), alpha);
}
'''

FOGO = '''
/// A tongue of fire of `length` along y from the origin, one wide at its
/// root: light (rgb) and what it hides (a). `burn` widens it on its way.
fn blaze(at: vec2<f32>, tall: f32, burn: f32, speed: f32, salt: u32) -> vec4<f32> {
    let t = frame.time * speed;
    let climb = max(at.y, 0.0) / tall;
    var x = at.x;
    let sway = drifted(vec2<f32>(t * 1.1, at.y * 0.22 - t * 1.3), salt) - 0.5;
    let curl = drifted(vec2<f32>(x * 0.75, at.y * 0.62 - t * 4.2), salt + 1u) - 0.5;
    let lick = drifted(vec2<f32>(x * 1.7 + curl, at.y * 1.15 - t * 6.8), salt + 2u) - 0.5;
    let fine = drifted(vec2<f32>(x * 3.9 - curl * 2.0, at.y * 2.3 - t * 10.5), salt + 3u) - 0.5;
    let loose = smoothstep(-0.3, 1.8, at.y);
    x += (sway * 1.4 + curl * 2.0 + lick * 0.9) * loose * (0.4 + climb * (0.8 + burn));
    let height = 0.76 + 0.44 * drifted(vec2<f32>(t * 2.3, 7.5), salt + 4u);
    let up = climb / height;
    let wide = 1.15 * (1.0 + burn * up * 2.6) * pow(max(1.0 - up, 0.0), 0.6);
    let below = length(vec2<f32>(at.x / 1.15, min(at.y, 0.0) / 0.8));
    let edge = select(abs(x) / max(wide, 0.02), below, at.y < 0.0);
    let eaten = (curl * 0.45 + lick * 0.85 + fine * 0.6) * (0.25 + 1.2 * min(up, 1.0)) * loose;
    let deep = 1.0 - edge - eaten;
    let body = smoothstep(0.0, 0.4, deep) * (1.0 - smoothstep(0.72, 1.0, up));
    let streak = drifted(vec2<f32>(x * 2.4 + curl, at.y * 0.85 - t * 7.6), salt + 10u);
    let inner = clamp(0.4 + 0.9 * streak + fine * 0.6, 0.0, 1.25);
    let heat = clamp(deep * 1.2 * mix(1.0, inner, loose), 0.0, 1.0) * (1.0 - 0.6 * min(up, 1.0)) * body;
    var spark = 0.0;
    for (var i = 0; i < 6; i++) {
        let n = f32(i);
        let turn = t * (0.5 + 0.13 * n) + chance(vec2<i32>(i, 1), salt + 9u);
        let life = fract(turn);
        let lot = vec2<i32>(i + 11, i32(floor(turn)));
        let side = chance(lot, salt + 5u) * 2.0 - 1.0;
        let rise = life * tall * (0.75 + 0.6 * chance(lot, salt + 6u));
        let sx = side * (0.7 + (1.5 + burn * 2.5) * life) + sin(life * 9.0 + side * 6.0) * 0.3;
        let off = vec2<f32>(at.x - sx, (at.y - rise) * 0.75);
        let grain = 0.07 + 0.06 * chance(lot, salt + 7u);
        spark += exp(-dot(off, off) / (grain * grain)) * sin(life * 3.14159) * (1.0 - life);
    }
    let rim = hued(params.hue - 12.0);
    let mid = hued(params.hue + 14.0);
    let core = mix(hued(params.hue + 30.0), vec3<f32>(1.0), 0.45);
    var light = rim * body * 0.75;
    light += mid * smoothstep(0.1, 0.6, heat) * 1.2;
    light += core * smoothstep(0.45, 1.0, heat) * 2.1;
    light += (mid + core) * spark * 2.6;
    return vec4<f32>(light, clamp(body * 0.5 + heat * 0.6 + spark * 0.4, 0.0, 1.0));
}
'''

ITENS = {}


def item(nome, titulo, ordem, tom, codigo, tags, descricao, tamanho=(60, 160), forca=90):
    ITENS[nome] = (titulo, ordem, tom, codigo, tags, descricao, tamanho, forca)


item("fogo-olhos", "Fogo nos olhos", 10, 18, FOGO + '''
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    var fire = vec4<f32>(0.0);
    var hot = 0.0;
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let side = select(1.0, -1.0, i == 0);
        let unit = params.pose.y * 0.17 * params.size / 100.0;
        let near = seen_from(uv, eye.xy) * params.pose.y / max(unit, 1e-5);
        if (abs(near.x) > 9.0 || near.y < -4.0 || near.y > 12.5) { continue; }
        // blown outwards and up, and left behind by a head that moves
        let trail = clamp(params.face.zw * 0.5, vec2<f32>(-1.4), vec2<f32>(1.4));
        let lean = side * 0.62 - trail.x * 0.4;
        let climb = max(near.y, 0.0);
        var at = vec2<f32>(near.x - lean * climb * (1.0 - 0.035 * climb), near.y);
        let one = blaze(vec2<f32>(at.x * 1.05, at.y), 8.2, 0.3, 1.0, u32(i) * 32u + 5u) * eye.w;
        fire = vec4<f32>(fire.rgb + one.rgb, max(fire.a, one.a));
        // the eye itself, white hot, and its light on the face
        let iris = exp(-dot(near / vec2<f32>(0.95, 0.42), near / vec2<f32>(0.95, 0.42)));
        hot += iris * eye.w;
        let far = max(1.0 - dot(near, near) / 16.0, 0.0);
        fire = vec4<f32>(fire.rgb + hued(params.hue) * far * far * far * 0.28 * eye.w, fire.a);
    }
    let k = params.amount / 100.0;
    let light = fire.rgb + (mix(hued(params.hue + 34.0), vec3<f32>(1.0), 0.5) * 2.4) * hot;
    return lit(c, light * k, clamp(max(fire.a * 0.75, hot), 0.0, 1.0) * min(k * 1.2, 1.0));
}
''', ["fogo", "olhos", "chamas"], "Flames blown out of both eyes.", (50, 200))

item("olhos-eletricos", "Olhos elétricos", 20, 186, '''
/// A lot drawn at every beat, `over` of the way to the next one's.
fn between_beats(beat: f32, over: f32, row: i32, salt: u32) -> f32 {
    let i = i32(beat);
    return mix(chance(vec2<i32>(i, row), salt), chance(vec2<i32>(i + 1, row), salt), over);
}

/// The light of one bolt leaving the origin towards `way`, at `at`.
fn bolt(at: vec2<f32>, angle: f32, reach: f32, salt: u32) -> f32 {
    let way = vec2<f32>(cos(angle), sin(angle));
    let along = dot(at, way);
    if (along < -0.2 || along > reach) { return 0.0; }
    // it finds another path six times a second, and slides over to it
    let clock = frame.time * 6.0 + f32(salt) * 0.37;
    let beat = floor(clock);
    let over = smoothstep(0.35, 1.0, clock - beat);
    let seed = beat + over;
    let far = along / reach;
    let bend = (drifted(vec2<f32>(along * 0.9, seed), salt) - 0.5) * 2.2
        + (drifted(vec2<f32>(along * 2.7, seed), salt + 1u) - 0.5) * 1.0
        + (drifted(vec2<f32>(along * 7.0, seed), salt + 2u) - 0.5) * 0.4;
    let off = abs(dot(at, vec2<f32>(-way.y, way.x)) - bend * smoothstep(0.0, 1.6, along));
    // a twig off it
    let part = 0.3 + 0.4 * between_beats(beat, over, 3, salt);
    let lean = 2.0 * smoothstep(0.4, 0.6, between_beats(beat, over, 4, salt)) - 1.0;
    let twig = abs(off - lean * max(far - part, 0.0) * reach * 0.55 - bend * 0.12);
    let thin = 0.05 * (1.0 - far * 0.75);
    let line = thin / (off + thin * 0.55) + select(0.0, 0.55 * thin / (twig + thin * 0.6), far > part);
    let alive = 0.75 + 0.25 * between_beats(beat, over, 5, salt);
    return line * line * (1.0 - smoothstep(0.55, 1.0, far)) * alive;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    var glow = 0.0;
    var white = 0.0;
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let unit = params.pose.y * 0.17 * params.size / 100.0;
        var at = seen_from(uv, eye.xy) * params.pose.y / max(unit, 1e-5);
        at.x *= select(1.0, -1.0, i == 0);
        if (dot(at, at) > 150.0) { continue; }
        for (var n = 0; n < 5; n++) {
            let angle = (f32(n) - 2.0) * 0.42 + 0.12 + (drifted(vec2<f32>(frame.time * 1.7, f32(n) * 3.0), 40u + u32(i)) - 0.5) * 0.5;
            let reach = 11.5 - abs(f32(n) - 2.0) * 2.4;
            glow += bolt(at, angle, reach, u32(n) * 7u + u32(i) * 50u + 3u) * eye.w;
        }
        let flick = 0.9 + 0.15 * drifted(vec2<f32>(frame.time * 6.0, f32(i) * 5.0), 9u);
        let iris = dot(at / vec2<f32>(1.0, 0.45), at / vec2<f32>(1.0, 0.45));
        white += exp(-iris * 1.4) * flick * eye.w;
        let star = 0.05 / (abs(at.y) + 0.05) * max(1.0 - abs(at.x) / 4.0, 0.0);
        glow += (star * star * 0.8 + 0.5 * exp(-dot(at, at) / 5.0) * flick) * eye.w;
    }
    let k = params.amount / 100.0;
    let colour = hued(params.hue);
    let core = clamp(glow - 0.55, 0.0, 1.6);
    let light = colour * min(glow, 3.0) * 1.15 + mix(colour, vec3<f32>(1.0), 0.7) * (core + white * 2.2);
    return lit(c, light * k, clamp(white, 0.0, 1.0) * min(k * 1.1, 1.0));
}
''', ["raio", "eletricidade", "olhos"], "Lightning jumps out of both eyes.", (50, 200))

item("laser", "Laser nos olhos", 30, 0, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    var beam = 0.0;
    var white = 0.0;
    let t = frame.time;
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let side = select(1.0, -1.0, i == 0);
        let unit = params.pose.y * 0.17 * params.size / 100.0;
        let at = seen_from(uv, eye.xy) * params.pose.y / max(unit, 1e-5);
        // outwards and down, both swung over by the turn of the head
        let swing = clamp(params.pose.x, -0.9, 0.9) * 0.9;
        let way = normalize(vec2<f32>(side * 0.86 + swing, -0.5));
        let along = dot(at, way);
        let off = abs(dot(at, vec2<f32>(-way.y, way.x)));
        let far = max(along, 0.0);
        // it widens as it comes nearer
        let wide = (0.12 + far * 0.022) * (0.92 + 0.16 * drifted(vec2<f32>(far * 1.6 - t * 38.0, 2.0), 3u));
        let start = smoothstep(-0.12, 0.35, along);
        let hum = 0.9 + 0.1 * sin(t * 61.0) + 0.14 * (drifted(vec2<f32>(far * 0.7 - t * 22.0, t * 3.0), 5u) - 0.5);
        beam += (exp(-sq(off / (wide * 1.55))) * 1.5 + 0.5 * exp(-off / (wide * 3.6))) * start * hum * eye.w;
        white += exp(-sq(off / (wide * 0.62))) * start * eye.w;
        // where it leaves the eye
        let ring = length(at);
        let ray = max(0.03 / (abs(at.y) + 0.03) * exp(-abs(at.x) * 0.8), 0.03 / (abs(at.x) + 0.03) * exp(-abs(at.y) * 1.6));
        beam += (1.4 * exp(-ring * 1.5) + ray * 1.3 + 0.16 * exp(-ring * 0.42)) * hum * eye.w;
        white += exp(-ring * ring * 5.0) * 1.4 * eye.w;
    }
    let k = params.amount / 100.0;
    let colour = hued(params.hue) + vec3<f32>(0.012);
    let light = colour * beam * 1.6 + mix(colour, vec3<f32>(1.0), 0.72) * white * 2.0;
    return lit(c, light * k, clamp(white + beam * 0.35, 0.0, 1.0) * min(k, 1.0) * 0.8);
}
''', ["laser", "olhos", "herói"], "A beam out of each eye.", (50, 220), 95)

item("boca-dragao", "Boca de dragão", 40, 18, FOGO + '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    // to the side the face looks at; swung through below when it changes
    let left = 1.0 - smoothstep(-0.34, -0.1, params.pose.x);
    let angle = mix(0.2, -3.34, left);
    let way = vec2<f32>(cos(angle), sin(angle));
    let open = smoothstep(0.04, 0.3, params.mouth.w);
    let unit = params.pose.y * 0.2 * mix(0.85, 1.25, open);
    let tall = 13.0 * params.size / 100.0 * mix(0.62, 1.25, open);
    var at = seen_from(uv, params.mouth.xy) * params.pose.y / max(unit, 1e-5);
    let along = dot(at, way);
    var off = dot(at, vec2<f32>(-way.y, way.x));
    var light = vec3<f32>(0.0);
    var hides = 0.0;
    if (along > -3.0 && along < tall * 1.5 && abs(off) < tall) {
        // hot air bends it upwards
        let rise = select(1.0, -1.0, left > 0.5) * sq(max(along, 0.0) / tall) * tall * 0.3;
        off -= rise;
        let narrow = mix(0.55, 1.0, smoothstep(0.0, 4.0, along));
        let one = blaze(vec2<f32>(off / narrow, along), tall, 1.15, 1.35, 71u);
        let two = blaze(vec2<f32>(off / narrow * 1.5 + 0.35, along * 1.12), tall, 0.9, 1.7, 131u);
        light = one.rgb + two.rgb * 0.6;
        hides = max(one.a, two.a * 0.7);
        // smoke where it dies
        let smoke = drifted(vec2<f32>(off * 0.42, along * 0.36 - frame.time * 2.4), 200u) * drifted(vec2<f32>(off * 0.9, along * 0.8 - frame.time * 3.6), 201u);
        let veil = smoothstep(0.2, 0.62, smoke) * smoothstep(tall * 0.5, tall * 0.85, along) * (1.0 - smoothstep(tall * 1.0, tall * 1.45, along)) * max(1.0 - abs(off) / (tall * 0.42), 0.0);
        hides = max(hides, veil * 0.5);
        light += vec3<f32>(0.012) * veil;
    }
    // the mouth glows, and lights the face round it
    let root = exp(-dot(at, at) * 0.9);
    let near = max(1.0 - dot(at, at) / 60.0, 0.0);
    light += mix(hued(params.hue + 34.0), vec3<f32>(1.0), 0.5) * root * 2.2;
    light += hued(params.hue) * near * near * near * (0.22 + 0.06 * sin(frame.time * 23.0));
    let k = params.amount / 100.0 * params.pose.z;
    return lit(c, light * k, clamp(max(hides * 0.8, root), 0.0, 1.0) * min(k * 1.2, 1.0));
}
''', ["fogo", "boca", "dragão"], "Fire out of the mouth, more the wider it opens.", (50, 180))


# O queixo escuro da capa: na textura ele saiu junto com o pescoco do boneco.
QUEIXO = '''    // the dark plate over the chin, behind the guards
    let chin = (at - vec2<f32>(-sin(yaw) * 0.12, -0.5)) / vec2<f32>(0.98, 1.02);
    let plate = (1.0 - smoothstep(0.96, 1.0, length(chin))) * (1.0 - smoothstep(-0.05, 0.1, at.y));
    let gloss = 0.012 + 0.05 * exp(-dot(chin - vec2<f32>(0.3, 0.1), chin - vec2<f32>(0.3, 0.1)) * 7.0);
    paint = vec4<f32>(mix(vec3<f32>(gloss), paint.rgb, cover), 1.0);
    cover = max(cover, plate);
'''


def mascara(meia, olhos_y, escala, brilho, queixo=""):
    """O desenho gira com a cabeca: o contorno fica, o que esta nele desliza."""
    return f'''
/// Half the drawing's width, in the eyes' spans.
const HALF: f32 = {meia};

/// The drawing at `at`, in spans from the middle of the eyes: 880 cover
/// pixels a side, {escala} of them a span.
fn drawing(at: vec2<f32>, wide: f32) -> vec4<f32> {{
    return picture(vec2<f32>(0.5 + at.x * {escala / 880:.5f}, {olhos_y / 880:.5f} - at.y * {escala / 880:.5f}), wide);
}}

fn effect(uv: vec2<f32>) -> vec4<f32> {{
    let c = sample(uv);
    let yaw = clamp(params.pose.x, -1.1, 1.1);
    var at = seen_from(uv, between()) * 100.0 / max(params.size, 1.0);
    // the eyes are on the front of the head, which goes aside before it does
    at.x += sin(yaw) * 0.55;
    if (abs(at.x) > 2.6 || abs(at.y) > 2.6) {{
        return c;
    }}
    let wide = frame.size.y * params.pose.y * params.size / 100.0 * {880 / escala:.4f};
    // worn on a round head: the outline stays, what is on it slides aside
    let across = clamp(at.x / HALF, -1.0, 1.0);
    let slid = sin(clamp(asin(across) - yaw * 0.8, -1.35, 1.35)) * HALF;
    let inside = mix(at.x, slid, smoothstep(0.0, 0.12, abs(yaw)) * (1.0 - smoothstep(0.86, 1.0, abs(across))));
    let shape = drawing(at, wide);
    var paint = drawing(vec2<f32>(inside, at.y), wide);
    // never a hole where the outline has none
    paint = select(shape, paint, paint.a > 0.5 || shape.a < 0.5);
    var cover = min(shape.a, max(paint.a, shape.a * smoothstep(0.86, 1.0, abs(across))));
{queixo}    // the light in it takes the colour chosen; the metal stays grey
    let grey = min(paint.r, min(paint.g, paint.b));
    let neon = max(paint.r, max(paint.g, paint.b)) - grey;
    let beat = 1.0 + 0.16 * sin(frame.time * 3.1) + 0.05 * sin(frame.time * 23.0);
    let metal = vec3<f32>(grey) * vec3<f32>(0.94, 1.0, 1.06);
    // it is lit by the room: brighter in a bright picture
    let room = sample(put_back(vec2<f32>(0.0, -0.2), between()));
    let level = clamp(dot(room.rgb, vec3<f32>(0.2126, 0.7152, 0.0722)) * 2.2, 0.55, 1.7);
    let k = clamp(params.amount / 100.0, 0.0, 1.0) * params.pose.z;
    let shade = 1.0 - 0.45 * pow(abs(across), 3.0) - 0.25 * max(-at.x * sin(yaw), 0.0);
    let face = metal * level * shade * 1.25 + hued(params.hue) * neon * beat * {brilho};
    // a halo from the small copies of the outline
    let halo = drawing(at, 14.0).a * 0.55 + drawing(at, 30.0).a * 0.45;
    let light = hued(params.hue) * halo * halo * (1.0 - cover) * 0.4 * beat * k;
    let a = cover * k;
    let alpha = max(c.a, a);
    let sum = c.rgb * c.a * (1.0 - a) + face * a + light * c.a;
    return vec4<f32>(sum / max(alpha, 1e-4), alpha);
}}
'''


item("mascara-robo", "Máscara de robô", 50, 183, mascara(0.92, 452, 330, 1.35),
     ["robô", "máscara", "neon"], "A robot's mask that turns with the head.", (70, 150), 100)
item("capacete", "Capacete futurista", 60, 183, mascara(1.22, 462, 328, 1.25, QUEIXO),
     ["capacete", "visor", "futuro"], "A helmet with a glowing visor that turns with the head.", (70, 150), 100)

item("olhos-gigantes", "Olhos gigantes", 70, 180, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    // the top of the head swells, as the head such eyes are in
    let grow = 0.34 * params.pose.z * min(params.amount / 80.0, 1.0);
    let at = seen_from(uv, between());
    let from_top = at - vec2<f32>(-sin(params.pose.x) * 0.4, 0.42);
    let r = length(from_top / vec2<f32>(1.0, 0.95));
    let pull = 1.0 - smoothstep(0.35, 2.1, r);
    let read = put_back(at - from_top * grow * pull, between());
    let c = sample(read);
    var light = vec3<f32>(0.0);
    var hides = 0.0;
    let colour = hued(params.hue);
    let blink = frame.time * 0.31;
    let shut = 1.0 - 0.94 * smoothstep(0.955, 0.975, fract(blink)) * (1.0 - smoothstep(0.98, 1.0, fract(blink)));
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let side = select(1.0, -1.0, i == 0);
        let turned = seen_from(uv, eye.xy) * 100.0 / max(params.size, 1.0) - vec2<f32>(side * 0.09, 0.02);
        // an egg leaning in towards the nose
        let s = 0.42;
        let k = 0.9075;
        var e = vec2<f32>(turned.x * k - side * turned.y * s, side * turned.x * s + turned.y * k);
        e.x /= max(eye.w, 0.15);
        let half = vec2<f32>(0.225 - 0.035 * e.y, 0.375 * shut);
        let d = length(e / half);
        let soft = 0.035;
        let ball = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, d);
        // glass over light: a bright middle, a deep rim, one highlight
        let body = mix(1.25, 0.5, smoothstep(0.2, 1.0, d)) + 0.12 * sin(frame.time * 4.0);
        let shine = exp(-dot((e - vec2<f32>(0.05, 0.15)) / vec2<f32>(0.05, 0.09), (e - vec2<f32>(0.05, 0.15)) / vec2<f32>(0.05, 0.09)));
        light += (mix(colour, vec3<f32>(1.0), 0.32 * (1.0 - d * 0.6)) * body + vec3<f32>(shine)) * ball * eye.w;
        let rim = exp(-sq((d - 1.02) / 0.05));
        light += colour * (rim * 0.5 + 0.55 * exp(-max(d - 1.0, 0.0) * 3.2) * (1.0 - ball)) * eye.w;
        hides = max(hides, ball * eye.w);
    }
    let k = params.amount / 100.0;
    return lit(c, light * k, hides * min(k * 1.15, 1.0));
}
''', ["alienígena", "olhos", "brilho"], "Huge glowing eyes on a swollen head.", (50, 170), 95)

item("caricatura", "Cabeção", 80, 180, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = params.amount / 100.0 * params.pose.z;
    // the head grows from the neck up: the chin stays where it is
    let chin = vec2<f32>(-sin(params.pose.x) * 0.3, -1.25);
    let at = seen_from(uv, between()) - chin;
    let grow = 1.0 + 0.85 * params.size / 100.0 * k;
    let head = vec2<f32>(0.0, 1.15);
    let from_head = (at - head * grow) / vec2<f32>(1.0, 1.18);
    let r = length(from_head) / grow;
    // whole within the head, easing to nothing in the air round it
    let share = 1.0 - smoothstep(0.98, 2.0, r);
    let neck = smoothstep(-0.55, 0.35, at.y);
    let shrink = mix(1.0, 1.0 / grow, share * neck);
    let read = put_back(at * vec2<f32>(shrink, shrink) + chin, between());
    let c = sample(read);
    // a thin light round it, as on its card
    let rim = exp(-sq((r - 1.12) / 0.1)) * neck * 0.10 * k;
    return lit(c, hued(params.hue) * rim * c.a, 0.0);
}
''', ["cabeça grande", "engraçado"], "The head grows, the body stays.", (20, 160), 85)

item("rosto-desenho", "Rosto de desenho", 90, 184, '''
fn bright(c: vec3<f32>) -> f32 {
    return dot(to_display(max(c, vec3<f32>(0.0))), vec3<f32>(0.299, 0.587, 0.114));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let at = seen_from(uv, between()) - vec2<f32>(-sin(params.pose.x) * 0.35, -0.12);
    let half = vec2<f32>(1.22, 1.62) * params.size / 100.0;
    let d = length(at / half);
    let glow = exp(-abs(d - 1.0) * 6.0);
    if (d > 1.7) { return c; }
    // flat paint: of four corners, the calmest one's mean
    let step_uv = max(params.pose.y * 0.017, 1.2 / max(frame.size.y, 1.0)) / vec2<f32>(aspect(), 1.0);
    var paint = vec3<f32>(0.0);
    var calm = 1e9;
    for (var q = 0; q < 4; q++) {
        let way = vec2<f32>(select(-1.0, 1.0, (q & 1) == 1), select(-1.0, 1.0, (q & 2) == 2));
        var sum = vec3<f32>(0.0);
        var square = 0.0;
        for (var n = 0; n < 9; n++) {
            let p = sample(uv + way * vec2<f32>(f32(n % 3), f32(n / 3)) * step_uv).rgb;
            sum += p;
            square += dot(p, p);
        }
        sum /= 9.0;
        let spread = square / 9.0 - dot(sum, sum);
        if (spread < calm) {
            calm = spread;
            paint = sum;
        }
    }
    // few shades, each with a soft edge, and richer colour
    var shown = to_display(max(paint, vec3<f32>(0.0)));
    let l = dot(shown, vec3<f32>(0.299, 0.587, 0.114));
    let tall = l * 5.0;
    let stepped = (floor(tall) + smoothstep(0.42, 0.58, fract(tall))) / 5.0;
    shown = mix(vec3<f32>(l), shown, 1.45) * (stepped + 0.06) / max(l, 0.03);
    var drawn = from_display(clamp(shown, vec3<f32>(0.0), vec3<f32>(1.0)));
    // ink where the light changes quickly
    let e = step_uv * 1.3;
    let gx = bright(sample(uv + vec2<f32>(e.x, 0.0)).rgb) - bright(sample(uv - vec2<f32>(e.x, 0.0)).rgb);
    let gy = bright(sample(uv + vec2<f32>(0.0, e.y)).rgb) - bright(sample(uv - vec2<f32>(0.0, e.y)).rgb);
    let ink = smoothstep(0.13, 0.32, length(vec2<f32>(gx, gy)));
    drawn = mix(drawn, vec3<f32>(0.006, 0.005, 0.01), ink * 0.92);
    let k = params.amount / 100.0 * params.pose.z;
    let inside = (1.0 - smoothstep(0.8, 1.02, d)) * k;
    var out = mix(c.rgb, drawn, inside);
    out += hued(params.hue) * glow * 0.16 * k;
    return vec4<f32>(out, c.a);
}
''', ["desenho", "cartoon", "quadrinho"], "The face drawn in flat paint and ink.", (70, 150), 100)


# a publicada; sobe quando o desenho muda (sem linha aqui: 1)
VERSOES = {"olhos-eletricos": 2, "laser": 2, "boca-dragao": 2, "olhos-gigantes": 2, "caricatura": 2}


def toml(nome, titulo, ordem, tom, descricao, tamanho, forca, desenho):
    menor, maior = tamanho
    partes = [f'''format = 2

# Written for CapCraft BR (AGPL-3.0-or-later). Generated by fontes/rosto.py.

[effect]
id = "nuvem.rosto-{nome}"
name = "{titulo}"
version = {VERSOES.get(nome, 1)}
kind = "effect"
category = "Face"
order = {ordem}
intensity = "amount"
description = "{descricao}"
needs = ["face"]
''']
    for chave, rotulo, a, b, padrao, unidade in [("amount", "Amount", 0, 100, forca, "%"),
                                                 ("size", "Size", menor, maior, 100, "%"),
                                                 ("hue", "Color", 0, 360, tom, "°")]:
        partes.append(f'''[[param]]
key = "{chave}"
label = "{rotulo}"
type = "int"
min = {a}
max = {b}
default = {padrao}
step = 1
unit = "{unidade}"
''')
    if desenho:
        partes.append('[picture]\nfile = "texture.png"\n')
    partes.append('[wgsl]\nentry = "effect.wgsl"\n')
    return "\n".join(partes)


if __name__ == "__main__":
    for nome, (titulo, ordem, tom, codigo, tags, descricao, tamanho, forca) in ITENS.items():
        pasta = RAIZ / f"nuvem.rosto-{nome}"
        pasta.mkdir(parents=True, exist_ok=True)
        escreve = lambda f, t: (pasta / f).write_text(t, encoding="utf-8", newline="\n")
        escreve("effect.wgsl", COMUM + codigo)
        escreve("effect.toml", toml(nome, titulo, ordem, tom, descricao, tamanho, forca, (pasta / "texture.png").exists()))
        escreve("origem.json", json.dumps({
            "name": titulo, "group": "face", "order": ordem, "needs": ["face"], "author": "CapCraft BR",
            "license": "AGPL-3.0-or-later", "source": "original", "notice": "Copyright (C) 2026 CapCraft BR",
            "minApp": 1700, "tags": tags}, ensure_ascii=False, indent=1) + "\n")
        print(nome)
