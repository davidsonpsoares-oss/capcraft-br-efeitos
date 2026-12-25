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
