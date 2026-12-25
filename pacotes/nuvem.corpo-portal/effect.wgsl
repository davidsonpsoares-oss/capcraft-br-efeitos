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
