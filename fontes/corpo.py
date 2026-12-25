"""Gera os pacotes nuvem.corpo-* e nuvem.maos-*. A asa vem de fontes/asas.py.

    python fontes/corpo.py
"""
import json
from rosto import COMUM as DO_ROSTO, FOGO, ITENS as ROSTO, RAIZ

# do rosto: acaso, ruido, cor; o resto e do corpo
ruido = DO_ROSTO[DO_ROSTO.index("/// A number for a lattice"):DO_ROSTO.index("/// `uv` seen from")]
soma = DO_ROSTO[DO_ROSTO.index("/// `light` added over"):]
raio = ROSTO["olhos-eletricos"][3].split("\nfn effect")[0]

PESSOA = '''// figure: the person's middle (xy, uv), their reach across and down in heights (zw).
// drift: how they move, heights a second.
struct Params { figure: vec4<f32>, drift: vec2<f32>, amount: f32, size: f32, hue: f32 }

''' + ruido + soma + '''
/// `uv` from `origin`, in the picture's heights, y down.
fn from_point(uv: vec2<f32>, origin: vec2<f32>) -> vec2<f32> {
    return (uv - origin) * vec2<f32>(aspect(), 1.0);
}

/// The person's cut, firmer than the mask.
fn body_at(uv: vec2<f32>) -> f32 {
    return smoothstep(0.3, 0.75, person(uv));
}

/// Nought off the picture, one on it, softly.
fn on_picture(uv: vec2<f32>) -> f32 {
    let d = min(uv, vec2<f32>(1.0) - uv);
    return smoothstep(0.0, 0.015, min(d.x, d.y));
}

/// Fine bright threads, 0..1, in a field that folds over itself.
fn threads(p: vec2<f32>, t: f32, salt: u32) -> f32 {
    let fold = vec2<f32>(drifted(p * 0.9 + vec2<f32>(0.0, t), salt), drifted(p * 0.9 + vec2<f32>(5.2, t * 0.8), salt + 1u)) - 0.5;
    let q = p + fold * 1.9;
    let a = 1.0 - abs(2.0 * drifted(q + vec2<f32>(0.0, t * 1.3), salt + 2u) - 1.0);
    let b = 1.0 - abs(2.0 * drifted(q * 2.1 + vec2<f32>(3.7, t * 2.0), salt + 3u) - 1.0);
    let a4 = a * a * a * a;
    let b4 = b * b * b * b;
    return clamp(a4 * a4 * 0.8 + b4 * b4 * 0.55 + a4 * b4 * 0.35, 0.0, 1.0);
}

/// Smoke, 0..1.
fn smoke(p: vec2<f32>, t: f32, salt: u32) -> f32 {
    let bend = drifted(p * 1.1 + vec2<f32>(t * 0.4, 0.0), salt) - 0.5;
    let q = p + vec2<f32>(bend, -bend) * 1.4;
    return drifted(q, salt + 1u) * 0.5 + drifted(q * 2.1 + t, salt + 2u) * 0.3 + drifted(q * 4.3 - t, salt + 3u) * 0.2;
}
'''

SO_ASAS = PESSOA.replace("struct Params", '''// chest: between the shoulders (xy, uv), half their span in heights (z), presence (w).
// head: the nose (xy, uv), its way from the chest in heights (z), presence (w).
// up: from the hips to the head on screen.
struct Params''').replace("amount: f32, size", "chest: vec4<f32>, head: vec4<f32>, up: vec2<f32>, amount: f32, size")

MAOS = '''// hand_a, hand_b: each palm (xy, uv), the hand's size in heights (z), presence (w).
// up: from the hips to the head on screen.
struct Params { hand_a: vec4<f32>, hand_b: vec4<f32>, up: vec2<f32>, amount: f32, size: f32, hue: f32 }

''' + ruido + soma + '''
/// `uv` seen from `hand`, along the body's right and up, `unit` heights to one.
fn seen_from(uv: vec2<f32>, hand: vec4<f32>, unit: f32) -> vec2<f32> {
    let d = (uv - hand.xy) * vec2<f32>(aspect(), 1.0) / max(unit, 1e-5);
    // the way up on screen, half way to the body's own when it leans
    let up = normalize(params.up * 0.5 + vec2<f32>(0.0, -1.0) + vec2<f32>(1e-4, 0.0));
    return vec2<f32>(dot(d, vec2<f32>(-up.y, up.x)), dot(d, up));
}
'''

ITENS = {}


def item(grupo, nome, titulo, ordem, tom, codigo, tags, descricao, needs=("person",), tamanho=(60, 160), forca=90, comum=PESSOA):
    ITENS[f"{grupo}-{nome}"] = (grupo, titulo, ordem, tom, comum + codigo, tags, descricao, list(needs), tamanho, forca)


item("corpo", "aura-energia", "Aura de energia", 10, 184, '''
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let edge = person_edge(uv);
    let k = params.amount / 100.0;
    let grow = params.size / 100.0;
    let reach = 0.085 * grow;
    if (edge > reach * 2.6 || edge < -0.03) { return c; }
    let t = frame.time;
    let p = from_point(uv, params.figure.xy) / grow;
    let out = max(edge, 0.0);
    // it licks upwards, further here than there
    let tall = 0.35 + 1.3 * drifted(vec2<f32>(p.x * 7.0, p.y * 5.0 + t * 1.6), 3u);
    let near = exp(-out / (reach * tall * 0.75));
    let web = threads(vec2<f32>(p.x * 13.0, p.y * 7.5), t * 1.1, 11u);
    let rim = exp(-out / 0.0045) * smoothstep(-0.007, 0.001, edge);
    let inner = exp(min(edge, 0.0) / 0.007) * step(edge, 0.0);
    // sparks carried up
    let g = vec2<f32>(p.x * 24.0, p.y * 24.0 + t * 4.5);
    let cell = vec2<i32>(floor(g));
    let lot = vec2<f32>(chance(cell, 21u), chance(cell, 22u)) * 0.6 + 0.2;
    let off = fract(g) - lot;
    let grain = 0.05 + 0.09 * chance(cell, 23u);
    let spark = exp(-dot(off, off) / (grain * grain)) * step(0.72, chance(cell, 24u)) * (1.0 - smoothstep(reach * 0.8, reach * 2.5, out)) * smoothstep(0.0, 0.01, edge);
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.65);
    let clear = 1.0 - body_at(uv);
    var light = colour * (near * (0.3 + 1.7 * web)) * clear;
    light += white * near * web * web * 1.3 * clear;
    light += white * rim * 1.5 + colour * inner * 0.35;
    light += white * spark * 1.7 * clear;
    return lit(c, light * k * (1.0 - smoothstep(reach * 1.4, reach * 2.6, edge)), 0.0);
}
''', ["energia", "aura", "poder", "brilho"], "Threads of light rise off the whole body.", tamanho=(50, 200))

item("corpo", "circulo-magico", "Círculo mágico", 30, 42, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

/// How near `p` is to the stroke from `a` to `b`, `thin` wide, 0..1.
fn stroke(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, thin: f32) -> f32 {
    let ab = b - a;
    let at = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0);
    let d = length(p - a - ab * at) / thin;
    return exp(-d * d);
}

fn ring(r: f32, at: f32, thin: f32) -> f32 {
    let d = abs(r - at) / thin;
    return exp(-d * d) + 0.10 / (1.0 + d * d * 0.05);
}

/// One of the signs, in a box one high either way.
fn sign_of(p: vec2<f32>, which: i32) -> f32 {
    if (abs(p.x) > 1.4 || abs(p.y) > 1.6) { return 0.0; }
    var ink = 0.0;
    var last = vec2<f32>(f32(which % 3 - 1) * 0.7, -1.0);
    for (var i = 0; i < 3; i++) {
        let lot = vec2<i32>(which, i);
        let next = vec2<f32>(floor(chance(lot, 61u) * 2.99) - 1.0, floor(chance(lot, 62u) * 2.0) + f32(i) - 1.0) * vec2<f32>(0.7, 0.9);
        ink = max(ink, stroke(p, last, next, 0.17));
        last = next;
    }
    return max(ink, stroke(p, vec2<f32>(0.0, -0.9), vec2<f32>(0.0, 0.5), 0.15) * step(0.5, chance(vec2<i32>(which, 9), 63u)));
}

/// A star of `points`, each joined to the one `skip` on.
fn star(p: vec2<f32>, r: f32, points: i32, skip: i32, turn: f32, thin: f32) -> f32 {
    var ink = 0.0;
    for (var i = 0; i < points; i++) {
        let a = turn + f32(i) * 6.28318 / f32(points);
        let b = turn + f32(i + skip) * 6.28318 / f32(points);
        ink = max(ink, stroke(p, vec2<f32>(cos(a), sin(a)) * r, vec2<f32>(cos(b), sin(b)) * r, thin));
    }
    return ink;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let wide = clamp(max(params.figure.z * 1.15, params.figure.w * 0.92), 0.13, 0.62) * params.size / 100.0;
    let origin = params.figure.xy - vec2<f32>(0.0, params.figure.w * 0.22);
    let p = from_point(uv, origin) / wide;
    let r = length(p);
    if (r > 1.7) { return c; }
    let t = frame.time;
    let angle = atan2(p.y, p.x);
    let thin = max(0.0075, 1.1 / (frame.size.y * wide));
    var gold = ring(r, 0.96, thin * 1.3) + ring(r, 0.72, thin) * 0.9 + ring(r, 0.44, thin) * 0.8;
    // the signs between the two rings, sixteen of them, slowly round
    let turned = (angle + t * 0.22) / 6.28318 * 16.0;
    let sector = floor(turned);
    let which = (i32(sector) % 16 + 16) % 16;
    let box = vec2<f32>((fract(turned) - 0.5) * 6.28318 / 16.0 * 0.84, r - 0.84) / 0.062;
    gold += sign_of(box, which + 3) * 1.25;
    // the compass star, the other way
    gold += star(p, 0.72, 8, 3, -t * 0.16, thin * 0.9) * 0.75;
    let cross = min(abs(p.x), abs(p.y));
    let arm = max(abs(p.x), abs(p.y));
    gold += exp(-sq(cross / (thin * 1.1))) * (1.0 - smoothstep(1.02, 1.14, arm)) * 0.8;
    // four points of light where it meets the ring
    let tip = vec2<f32>(cross, arm - 0.96);
    let gem = abs(tip.x) * 2.4 + abs(tip.y);
    gold += (1.0 - smoothstep(0.05, 0.085, gem)) * 1.6 + 0.012 / (gem * gem + 0.012) * 0.4;
    // cold rings round it, torn by the air
    let wave = drifted(vec2<f32>(angle * 1.9 + sin(angle), t * 0.8), 31u) - 0.5;
    var cold = ring(r, 1.09, thin * 1.4) + ring(r, 0.58, thin * 0.9) * 0.6;
    cold += ring(r + wave * 0.12, 1.15, thin * 1.1) * 0.7 + ring(r - wave * 0.16, 1.17, thin * 0.8) * 0.5;
    let haze = exp(-abs(r - 1.02) * 7.0) * 0.16;
    let beat = 0.88 + 0.12 * sin(t * 2.6);
    let warm = hued(params.hue);
    let blue = hued(params.hue + 143.0);
    let clear = 1.0 - body_at(uv);
    var light = (warm * 1.5 * gold + mix(warm, vec3<f32>(1.0), 0.6) * max(gold - 0.7, 0.0)) * beat;
    light += blue * (cold * 1.25 + haze) + vec3<f32>(1.0) * max(cold - 0.9, 0.0) * 0.5;
    light *= clear;
    // and its light on the person's edge
    let edge = person_edge(uv);
    light += mix(blue, warm, 0.45) * exp(-abs(edge) / 0.006) * 0.55 * (1.0 - smoothstep(0.9, 1.25, r));
    let dim = clear * (1.0 - smoothstep(0.8, 1.2, r)) * 0.38;
    return lit(vec4<f32>(c.rgb * (1.0 - dim * k), c.a), light * k, 0.0);
}
''', ["magia", "círculo", "runas", "feitiço"], "A wheel of signs turns behind the person.", tamanho=(60, 160), forca=95)

item("corpo", "clones", "Clones", 40, 184, '''
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let colour = hued(params.hue);
    var out = c;
    let spread = clamp(params.figure.z * 1.25, 0.10, 0.42) * params.size / 100.0;
    let foot = vec2<f32>(params.figure.x, min(params.figure.y + params.figure.w, 1.0));
    // the far pair first
    for (var i = 3; i >= 0; i--) {
        let far = f32(i / 2);
        let side = select(-1.0, 1.0, i % 2 == 0);
        let scale = 0.86 - far * 0.13;
        let step_ = side * spread * (1.0 + far * 0.8) / aspect();
        let at = foot + (uv - foot - vec2<f32>(step_, -0.012 * (1.0 + far))) / scale;
        let there = body_at(at) * on_picture(at) * k;
        let edge = person_edge(at);
        let halo = exp(-max(edge, 0.0) / 0.011) * (1.0 - there) * on_picture(at);
        out = lit(out, colour * halo * 0.42 * k, 0.0);
        if (there > 0.0) {
            let twin = sample(at);
            let shade = twin.rgb * (0.68 - 0.2 * far) + colour * 0.018;
            let rim = exp(min(edge, 0.0) / 0.005);
            let full = shade + mix(colour, vec3<f32>(1.0), 0.25) * rim * 0.75;
            out = vec4<f32>(mix(out.rgb, full, there), max(out.a, there));
        }
    }
    let mine = body_at(uv);
    out = vec4<f32>(mix(out.rgb, c.rgb, mine), mix(out.a, c.a, mine));
    let edge = person_edge(uv);
    let rim = exp(-max(edge, 0.0) / 0.007) * exp(min(edge, 0.0) / 0.003);
    return lit(out, mix(colour, vec3<f32>(1.0), 0.3) * rim * 0.8 * k, 0.0);
}
''', ["clones", "cópias", "multiplicar"], "Copies of the person stand behind them.", tamanho=(50, 200), forca=100)

item("corpo", "escudo", "Escudo de energia", 50, 184, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

/// How far `p` is from the edge of its six-sided cell, 0 at the edge, .5 in
/// the middle, and the cell (yz).
fn comb(p: vec2<f32>) -> vec3<f32> {
    let s = vec2<f32>(1.0, 1.7320508);
    let ca = floor(p / s) + 0.5;
    let cb = floor((p - vec2<f32>(0.5, 0.8660254)) / s) + 0.5;
    let a = p - ca * s;
    let b = p - (cb + 0.5) * s;
    let nearer = dot(a, a) < dot(b, b);
    let q = abs(select(b, a, nearer));
    let id = select(cb * 2.0 + 1.0, ca * 2.0, nearer);
    return vec3<f32>(0.5 - max(dot(q, s * 0.5), q.x), id);
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let grow = params.size / 100.0;
    let wide = clamp(vec2<f32>(max(params.figure.z * 1.35, params.figure.w * 0.72), max(params.figure.w * 1.12, params.figure.z * 1.1)), vec2<f32>(0.1), vec2<f32>(0.7)) * grow;
    let p = from_point(uv, params.figure.xy) / wide;
    let r = length(p);
    if (r > 1.25) { return c; }
    let t = frame.time;
    let inside = 1.0 - smoothstep(0.985, 1.0, r);
    let z = sqrt(max(1.0 - r * r, 0.0));
    // the cells lie on the ball, wider in the middle
    let on_ball = p * (asin(min(r, 1.0)) / max(r, 1e-3));
    let cell = comb(on_ball * 5.2 + vec2<f32>(t * 0.10, 0.0));
    let line = exp(-sq(cell.x / 0.022)) + 0.25 * exp(-cell.x / 0.07);
    let id = vec2<i32>(cell.yz);
    let blink = pow(0.5 + 0.5 * sin(t * (0.8 + chance(id, 41u)) + chance(id, 42u) * 6.28), 6.0);
    let rimward = pow(r, 5.0);
    // two bands of light run round it
    var band = 0.0;
    for (var i = 0; i < 2; i++) {
        let lean = select(-0.55, 0.42, i == 0);
        let y = p.y - p.x * lean - 0.28 * sin(p.x * 2.3 + t * (0.9 + 0.3 * f32(i)) + f32(i) * 2.2) * z - select(-0.12, 0.3, i == 0);
        let gust = 0.35 + drifted(vec2<f32>(p.x * 2.6 - t * 2.2, f32(i) * 7.0), 47u);
        band += (0.0011 / (y * y + 0.0016) + 0.12 * exp(-abs(y) * 9.0)) * gust * inside;
    }
    let shell = exp(-sq((r - 0.985) / 0.012)) * 1.7 + exp(-abs(r - 0.985) * 24.0) * 0.55;
    let shine = pow(max(dot(vec3<f32>(p, z), normalize(vec3<f32>(-0.55, -0.62, 0.55))), 0.0), 26.0);
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.6);
    let front = mix(1.0, 0.4, body_at(uv));
    var light = colour * (line * (0.10 + 0.75 * rimward) + blink * 0.10 + rimward * 0.38) * inside * front;
    light += white * band * 0.85 * mix(1.0, 0.75, body_at(uv));
    light += white * shell + white * shine * 0.4 * inside;
    let edge = person_edge(uv);
    light += colour * exp(-abs(edge) / 0.005) * 0.4 * inside;
    return lit(vec4<f32>(mix(c.rgb, c.rgb * (0.8 + colour * 0.1), inside * k), c.a), light * k, 0.0);
}
''', ["escudo", "bolha", "proteção"], "A ball of light closes round the person.", tamanho=(60, 160))

item("corpo", "explosao-velocidade", "Explosão de velocidade", 60, 184, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let t = frame.time;
    let span = clamp(max(params.figure.z, params.figure.w), 0.12, 0.55) * params.size / 100.0;
    let origin = params.figure.xy + vec2<f32>(0.0, params.figure.w * 0.18);
    let p = from_point(uv, origin) / span;
    let r = length(p);
    // blown back from where they go; towards the left when they stand
    let pace = length(params.drift);
    let going = params.drift / max(pace, 1e-3);
    let back = normalize(mix(vec2<f32>(-0.96, -0.2), -going, smoothstep(0.08, 0.3, pace)) + vec2<f32>(1e-3, 0.0));
    let angle = atan2(p.y, p.x);
    var streak = 0.0;
    var hot = 0.0;
    for (var i = 0; i < 3; i++) {
        let n = 34.0 + 17.0 * f32(i);
        let a = (angle / 6.28318 + 0.5) * n;
        let id = vec2<i32>(i32(floor(a)), i);
        let seed = chance(id, 71u);
        let turn = t * (1.1 + seed * 1.3) + chance(id, 72u) * 9.0;
        let life = fract(turn);
        let lot = vec2<i32>(id.x + i32(floor(turn)) * 64, i);
        if (chance(lot, 73u) < 0.42) { continue; }
        let way = (floor(a) + 0.5) / n * 6.28318 - 3.14159;
        let along = dot(vec2<f32>(cos(way), sin(way)), back);
        let from_ = 0.45 + life * 1.7;
        let long = (0.25 + 0.75 * chance(lot, 74u)) * (0.6 + 0.5 * along);
        let u = (r - from_) / long;
        if (u < 0.0 || u > 1.0) { continue; }
        let side = (fract(a) - 0.5) * 6.28318 / n * r;
        let thin = 0.011 * sin(u * 3.14159) * (0.5 + chance(lot, 75u));
        let line = exp(-sq(side / max(thin, 1e-4))) * (1.0 - life) * (0.55 + 0.45 * along);
        streak += line * 1.5;
        hot += line * line;
    }
    // a cloud torn off the body, thickest low and behind
    let q = p - back * 0.28;
    let far = length(q * vec2<f32>(0.85, 1.0));
    let blown = p * 2.7 - back * t * 3.0;
    let dust = smoke(blown, t * 0.9, 81u);
    let body = 1.0 - smoothstep(0.15, 1.5, far + (dust - 0.5) * 1.5);
    let fine = threads(p * 3.6 - back * t * 3.2, t * 0.9, 91u);
    // drops thrown out
    let g = p * 13.0 - normalize(p + vec2<f32>(1e-3)) * t * 7.0;
    let cell = vec2<i32>(floor(g));
    let off = fract(g) - vec2<f32>(chance(cell, 95u), chance(cell, 96u)) * 0.6 - 0.2;
    let drop = exp(-dot(off, off) * 90.0) * step(0.8, chance(cell, 97u)) * (1.0 - smoothstep(0.5, 1.7, r));
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.7);
    let clear = 1.0 - body_at(uv);
    var light = colour * (body * dust * dust * 2.1 + body * fine * 0.9 + streak);
    light += white * (hot * 1.4 + body * body * dust * dust * 0.9 + drop * 1.3);
    light *= clear;
    let edge = person_edge(uv);
    light += white * exp(-max(edge, 0.0) / 0.006) * exp(min(edge, 0.0) / 0.004) * 0.7;
    return lit(vec4<f32>(c.rgb * (1.0 - 0.3 * k * clear), c.a), light * k, 0.0);
}
''', ["velocidade", "explosão", "impacto", "corrida"], "Streaks and a burst thrown back by the person's speed.", tamanho=(50, 180))

item("corpo", "fantasma", "Fantasma", 70, 184, '''
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let t = frame.time;
    let pace = abs(params.drift.x);
    // left behind: the other way from where they go, to the right at rest
    let side = 1.0 - 2.0 * smoothstep(0.02, 0.12, params.drift.x);
    let long = clamp(params.figure.z * 0.42 + 0.03 + pace * 0.12, 0.05, 0.26) * params.size / 100.0;
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.5);
    let row = drifted(vec2<f32>(uv.y * 44.0, t * 1.4), 7u);
    var light = vec3<f32>(0.0);
    var veil = 0.0;
    // the smear, in lines
    for (var i = 1; i <= 7; i++) {
        let f = f32(i) / 7.0;
        let at = uv - vec2<f32>(side * long * (1.1 + f * 1.9) * (0.45 + row) / aspect(), 0.0);
        let there = person(at) * on_picture(at);
        light += colour * there * (1.0 - f) * 0.075 * (0.4 + row * row * 1.6);
    }
    for (var i = 3; i >= 1; i--) {
        let f = f32(i);
        let sway = sin(uv.y * 9.0 + t * 2.1 + f * 1.7) * 0.004 * f;
        let at = uv - vec2<f32>((side * long * f * 0.62 + sway) / aspect(), -0.004 * f);
        let shown = on_picture(at);
        let there = body_at(at) * shown;
        let edge = person_edge(at);
        let rim = exp(-abs(edge) / 0.0042) * shown;
        let fade = 1.0 - (f - 1.0) * 0.3;
        if (there > 0.0) {
            let twin = sample(at).rgb;
            let grey = dot(twin, vec3<f32>(0.2126, 0.7152, 0.0722));
            light = mix(light, (colour * (grey * 1.1 + 0.035)) + light * 0.35, there * fade * 0.75);
            veil = max(veil, there * fade * 0.5);
        }
        light += white * rim * fade * 0.8;
    }
    let mine = body_at(uv);
    let edge = person_edge(uv);
    let rim = exp(-max(edge, 0.0) / 0.006) * exp(min(edge, 0.0) / 0.003);
    let total = light * (1.0 - mine) + white * rim * 0.75;
    return lit(c, total * k, veil * (1.0 - mine) * k);
}
''', ["fantasma", "rastro", "espírito"], "A pale double trails after the person.", tamanho=(40, 200), forca=95)

item("corpo", "portal", "Portal", 80, 184, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let t = frame.time;
    let wide = clamp(max(params.figure.w * 1.02, params.figure.z * 1.2), 0.12, 0.62) * params.size / 100.0;
    let foot = params.figure.y + params.figure.w;
    let origin = vec2<f32>(params.figure.x, foot - wide * 1.0);
    let p = from_point(uv, origin) / wide;
    let r = length(p);
    if (r > 2.6) { return c; }
    let angle = atan2(p.y, p.x);
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.65);
    let clear = 1.0 - body_at(uv);
    // what is seen through it: cloud drawn round and inwards
    let turn = t * 0.35 + 1.6 * (1.0 - r);
    let s = vec2<f32>(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn));
    let cloud = smoke(s * 2.6, t * 0.3, 101u);
    let vein = threads(s * 2.1, t * 0.35, 111u);
    let inside = 1.0 - smoothstep(0.96, 1.0, r);
    var light = colour * (0.05 + pow(cloud, 2.2) * 1.15 + pow(r, 6.0) * 0.45) * inside;
    light += white * vein * (0.28 + 0.6 * r) * inside;
    // the ring, its edge never still
    let shake = (drifted(vec2<f32>(angle * 3.0 + sin(angle * 2.0), t * 3.0), 121u) - 0.5) * 0.03;
    let d = abs(r - 0.985 + shake);
    light += white * (exp(-sq(d / 0.018)) * 2.4 + exp(-d / 0.05) * 0.65);
    light += colour * exp(-d / 0.17) * 0.42;
    // fog and flares outside
    let fog = smoke(p * 1.7 + vec2<f32>(t * 0.15, 0.0), t * 0.25, 131u);
    let outside = smoothstep(0.98, 1.05, r);
    light += colour * outside * fog * fog * exp(-(r - 1.0) * 2.6) * 0.95;
    light += white * outside * threads(vec2<f32>(p.x * 2.6, p.y * 2.6), t * 0.7, 141u) * exp(-(r - 1.0) * 6.5) * 0.6;
    // on the floor it shines back, where there is a floor
    let below = p.y - 1.0;
    if (below > -0.02) {
        let ripple = drifted(vec2<f32>(p.x * 6.0, below * 26.0 - t * 1.2), 151u);
        let wideness = exp(-sq(p.x / (0.75 + below * 0.4)));
        light += colour * wideness * exp(-below * 3.4) * (0.2 + ripple * ripple * 1.5) * 0.9 * smoothstep(-0.02, 0.03, below);
    }
    light *= clear;
    let edge = person_edge(uv);
    light += white * exp(-max(edge, 0.0) / 0.004) * exp(min(edge, 0.0) / 0.005) * 0.6 * (1.0 - smoothstep(0.9, 1.15, r));
    let hides = inside * clear * 0.86 * k;
    return lit(c, light * k, hides);
}
''', ["portal", "passagem", "dimensão"], "A ring opens on another place behind the person.", tamanho=(60, 160), forca=95)

item("corpo", "asas-anjo", "Asas de anjo", 20, 184, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

/// The wing of the drawing at `at` (a drawing 1254 wide), folded in by
/// `fold` about where it leaves the back.
fn wing(at: vec2<f32>, fold: f32, wide: f32) -> vec4<f32> {
    // the left one is drawn; the right is its mirror
    let x = 627.0 - abs(at.x - 627.0) / fold;
    let y = at.y + (627.0 - x) * (1.0 - fold) * 0.55;
    let uv = vec2<f32>(x / 563.0, y / 1254.0);
    if (uv.x < 0.0 || uv.y < 0.0 || uv.y > 1.0) { return vec4<f32>(0.0); }
    // between the two, the last of the feathers; the glow fades out before
    // the drawing ends
    let ends = select(1.0, smoothstep(0.0, 0.16, uv.x), wide < 20.0);
    return picture(vec2<f32>(min(uv.x, 0.985), uv.y), wide) * ends * (1.0 - smoothstep(1.02, 1.13, uv.x));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0 * params.chest.w;
    if (k <= 0.0) { return c; }
    let t = frame.time;
    // as wide as the shoulders; seen from the side, as the neck is long
    let unit = max(params.chest.z, params.head.z * 0.8) / 247.0 * params.size / 100.0;
    let up = params.up;
    let d = from_point(uv, params.chest.xy) / max(unit, 1e-6);
    let at = vec2<f32>(627.0 + dot(d, vec2<f32>(-up.y, up.x)), 740.0 - dot(d, up));
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.72);
    let beat = sin(t * 2.1);
    let fold = 1.0 + 0.055 * beat;
    let feather = wing(at, fold, frame.size.y * unit * 563.0);
    let clear = 1.0 - body_at(uv);
    // a blurred reading of the same wing is its glow
    let glow = wing(at, fold, 13.0).a;
    let cover = feather.a * clear * min(k * 1.05, 1.0);
    let paint = feather.rgb * (0.92 + 0.08 * beat);
    var out = vec4<f32>(mix(c.rgb, paint, cover), max(c.a, cover));
    var light = colour * glow * (1.0 - feather.a) * 0.55 * clear;
    // the halo, over the head
    if (params.head.w > 0.0) {
        let crown = params.head.xy + up / vec2<f32>(aspect(), 1.0) * unit * 247.0 * (1.02 + 0.03 * sin(t * 1.7));
        let h = from_point(uv, crown) / max(unit * 247.0, 1e-6);
        let e = vec2<f32>(dot(h, vec2<f32>(-up.y, up.x)), dot(h, up)) / vec2<f32>(0.66, 0.15);
        let r = length(e);
        // an even band, however flat the ring lies
        let slope = length(e / vec2<f32>(0.66, 0.15)) / max(r, 1e-3);
        let off = abs(r - 1.0) / max(slope, 1e-3);
        light += (white * exp(-sq(off / 0.022)) * 2.2 + colour * (exp(-off / 0.045) * 0.55 + exp(-off / 0.16) * 0.22)) * params.head.w;
    }
    let edge = person_edge(uv);
    light += white * exp(-max(edge, 0.0) / 0.005) * exp(min(edge, 0.0) / 0.004) * 0.35 * glow;
    return lit(out, light * k, 0.0);
}
''', ["anjo", "asas", "auréola", "céu"], "White wings open behind the shoulders, a halo over the head.", ("person", "body"), (50, 170), 100, SO_ASAS)

item("maos", "esferas", "Esferas de energia", 10, 184, '''
/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let t = frame.time;
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.65);
    var light = vec3<f32>(0.0);
    var hides = 0.0;
    for (var i = 0; i < 2; i++) {
        let hand = select(params.hand_b, params.hand_a, i == 0);
        if (hand.w <= 0.0) { continue; }
        let unit = max(hand.z, 0.012) * 0.82 * params.size / 100.0;
        // it floats over the palm
        let near = seen_from(uv, hand, unit);
        let p = near - vec2<f32>(0.0, 1.0 + 0.12 * sin(t * 2.3 + f32(i) * 1.9));
        if (dot(p, p) > 22.0) { continue; }
        let r = length(p);
        let ball = 1.0 - smoothstep(0.96, 1.02, r);
        let z = sqrt(max(1.0 - r * r, 0.0));
        let turn = t * 1.4 + 2.2 * z;
        let s = vec2<f32>(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn));
        let web = threads(s * 2.3 + f32(i) * 9.0, t * 0.8, 161u);
        let cloud = drifted(s * 3.1 - t, 171u);
        let core = exp(-r * r * 5.5) * (0.8 + 0.2 * sin(t * 9.0));
        var one = colour * ball * (0.18 + cloud * 0.35 + pow(r, 5.0) * 0.9) + white * ball * (web * 1.1 + core * 1.7);
        one += white * exp(-sq((r - 0.985) / 0.045)) * 1.3;
        one += colour * exp(-max(r - 1.0, 0.0) * 2.1) * (1.0 - ball) * 0.5;
        // streaks of light that go round it
        for (var n = 0; n < 3; n++) {
            let f = f32(n);
            let lean = 0.5 + f * 1.05;
            let q = vec2<f32>(p.x * cos(lean) + p.y * sin(lean), (p.y * cos(lean) - p.x * sin(lean)) * 2.7) / (1.32 + 0.16 * f);
            let a = atan2(q.y, q.x) + t * (2.6 - f * 0.5);
            let tail = fract(a / 6.28318);
            let off = abs(length(q) - 1.0);
            one += white * exp(-sq(off / 0.045)) * tail * tail * 1.15;
        }
        // threads of it rising
        let rise = threads(vec2<f32>(p.x * 1.6, p.y * 0.8 - t * 1.2), t * 0.5, 181u);
        one += colour * rise * smoothstep(0.4, 1.2, p.y) * (1.0 - smoothstep(1.0, 3.0, p.y)) * exp(-p.x * p.x * 1.1) * 0.7;
        light += one * hand.w;
        hides = max(hides, ball * 0.5 * hand.w);
    }
    return lit(c, light * k, hides * k);
}

''' + PESSOA[PESSOA.index("/// Fine bright threads"):PESSOA.index("/// Smoke, 0..1.")], ["esfera", "energia", "mãos", "bola"], "A ball of light floats over each palm.", ("body",), (50, 250), 95, MAOS)

item("maos", "fogo-maos", "Fogo nas mãos", 20, 18, FOGO + '''
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    var fire = vec4<f32>(0.0);
    for (var i = 0; i < 2; i++) {
        let hand = select(params.hand_b, params.hand_a, i == 0);
        if (hand.w <= 0.0) { continue; }
        let unit = max(hand.z, 0.012) * 0.62 * params.size / 100.0;
        let at = seen_from(uv, hand, unit) + vec2<f32>(0.0, 0.9);
        if (abs(at.x) > 7.0 || at.y < -5.0 || at.y > 9.0) { continue; }
        let side = select(1.0, -1.0, i == 0);
        let salt = u32(i) * 64u;
        // round where it holds the hand
        let base = 1.0 - smoothstep(0.95, 2.0, length(vec2<f32>(at.x, min(at.y - 0.8, 0.0) * 1.25)) - max(at.y - 0.8, 0.0));
        // the hand itself burns, then tongues climb off it
        let main = blaze(vec2<f32>(at.x * 0.72, at.y * 0.9), 6.2, 0.1, 0.85, salt + 5u);
        let left = blaze(vec2<f32>(at.x * 1.25 + 1.0, at.y + 0.1), 3.9, 0.2, 1.0, salt + 25u);
        let right = blaze(vec2<f32>(at.x * 1.25 - 1.0, at.y + 0.1), 4.4, 0.2, 1.1, salt + 45u);
        let one = vec4<f32>(main.rgb + (left.rgb + right.rgb) * 0.6, max(main.a, max(left.a, right.a) * 0.8)) * hand.w * base;
        let glow = max(1.0 - dot(at, at) / 36.0, 0.0);
        fire = vec4<f32>(fire.rgb + one.rgb + hued(params.hue) * glow * glow * glow * 0.3 * hand.w, max(fire.a, one.a));
    }
    return lit(c, fire.rgb * k, clamp(fire.a * 0.55, 0.0, 1.0) * k);
}
''', ["fogo", "chamas", "mãos"], "Both hands on fire.", ("body",), (50, 250), 95, MAOS)

item("maos", "raios-maos", "Raios nas mãos", 30, 186, raio + '''
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    var glow = 0.0;
    for (var i = 0; i < 2; i++) {
        let hand = select(params.hand_b, params.hand_a, i == 0);
        if (hand.w <= 0.0) { continue; }
        let unit = max(hand.z, 0.012) * 0.74 * params.size / 100.0;
        let at = seen_from(uv, hand, unit);
        if (dot(at, at) > 90.0) { continue; }
        for (var n = 0; n < 7; n++) {
            let f = f32(n);
            // most go up, some wrap the hand
            let swing = (drifted(vec2<f32>(frame.time * 1.6, f * 3.0), 40u + u32(i)) - 0.5) * 0.9;
            let angle = 1.5708 + (f - 3.0) * 0.72 + swing;
            let reach = 6.4 - abs(f - 3.0) * 1.2;
            glow += bolt(at, angle, reach, u32(n) * 7u + u32(i) * 60u + 3u) * hand.w;
        }
        let flick = 0.85 + 0.2 * drifted(vec2<f32>(frame.time * 6.0, f32(i) * 5.0), 9u);
        glow += (exp(-dot(at, at) / 2.4) * 0.55 + exp(-dot(at, at) / 14.0) * 0.22) * flick * hand.w;
    }
    let colour = hued(params.hue);
    let core = clamp(glow - 0.5, 0.0, 1.8);
    let light = colour * min(glow, 3.0) * 1.7 + mix(colour, vec3<f32>(1.0), 0.75) * core * 1.4;
    return lit(c, light * k, clamp(core * 0.6, 0.0, 0.7) * k);
}
''', ["raio", "eletricidade", "mãos"], "Lightning crackles round both hands.", ("body",), (50, 250), 95, MAOS)


# a publicada; sobe quando o desenho muda (sem linha aqui: 1)
VERSOES = {"corpo-asas-anjo": 2, "corpo-aura-energia": 2, "corpo-circulo-magico": 2, "corpo-escudo": 2,
           "corpo-explosao-velocidade": 2, "corpo-fantasma": 2, "corpo-portal": 2, "maos-esferas": 2, "maos-raios-maos": 2}


def toml(id, titulo, ordem, tom, descricao, needs, tamanho, forca, desenho):
    partes = [f'''format = 2

# Written for CapCraft BR (AGPL-3.0-or-later). Generated by fontes/corpo.py.

[effect]
id = "{id}"
name = "{titulo}"
version = {VERSOES.get(id.removeprefix("nuvem."), 1)}
kind = "effect"
category = "Body"
order = {ordem}
intensity = "amount"
description = "{descricao}"
needs = {json.dumps(needs)}
''']
    for chave, rotulo, a, b, padrao, unidade in [("amount", "Amount", 0, 100, forca, "%"), ("size", "Size", *tamanho, 100, "%"),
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


for nome, (grupo, titulo, ordem, tom, codigo, tags, descricao, needs, tamanho, forca) in ITENS.items():
    id = f"nuvem.{nome}"
    pasta = RAIZ / id
    pasta.mkdir(parents=True, exist_ok=True)
    escreve = lambda f, t: (pasta / f).write_text(t, encoding="utf-8", newline="\n")
    escreve("effect.wgsl", codigo)
    escreve("effect.toml", toml(id, titulo, ordem, tom, descricao, needs, tamanho, forca, (pasta / "texture.png").exists()))
    escreve("origem.json", json.dumps({
        "name": titulo, "group": {"corpo": "body", "maos": "hands"}[grupo], "order": ordem, "needs": needs,
        "author": "CapCraft BR", "license": "AGPL-3.0-or-later", "source": "original",
        "notice": "Copyright (C) 2026 CapCraft BR", "minApp": 1700, "tags": tags}, ensure_ascii=False, indent=1) + "\n")
    print(id)
