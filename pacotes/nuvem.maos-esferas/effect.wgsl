// hand_a, hand_b: each palm (xy, uv), the hand's size in heights (z), presence (w).
// up: from the hips to the head on screen.
struct Params { hand_a: vec4<f32>, hand_b: vec4<f32>, up: vec2<f32>, amount: f32, size: f32, hue: f32 }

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

/// `uv` seen from `hand`, along the body's right and up, `unit` heights to one.
fn seen_from(uv: vec2<f32>, hand: vec4<f32>, unit: f32) -> vec2<f32> {
    let d = (uv - hand.xy) * vec2<f32>(aspect(), 1.0) / max(unit, 1e-5);
    // the way up on screen, half way to the body's own when it leans
    let up = normalize(params.up * 0.5 + vec2<f32>(0.0, -1.0) + vec2<f32>(1e-4, 0.0));
    return vec2<f32>(dot(d, vec2<f32>(-up.y, up.x)), dot(d, up));
}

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

