// figure: the person's middle (xy, uv), their reach across and down in heights (zw).
// drift: how they move, heights a second.
struct Params { figure: vec4<f32>, drift: vec2<f32>, amount: f32, size: f32, hue: f32 }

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

/// `light` added over `c`, seen where a cut-out picture is not, hiding
/// `hides` of what is behind it.
fn lit(c: vec4<f32>, light: vec3<f32>, hides: f32) -> vec4<f32> {
    let shine = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    let alpha = max(c.a, max(hides, shine * (1.0 - c.a)));
    let sum = c.rgb * c.a * (1.0 - hides) + light;
    return vec4<f32>(sum / max(alpha, 1e-4), alpha);
}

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
