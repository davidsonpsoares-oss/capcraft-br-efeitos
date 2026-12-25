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
