struct Params { amount: f32, hue: f32, speed: f32 }

// Smoke. `cloud` draws it small: noise folded through noise as it climbs, so
// it curls and draws out into veils. The last pass lights it from above and
// behind, tints it, and lets the picture through where it is thin.
/// How wide the frame is, in frame heights: every length here is in heights.
fn wide() -> f32 {
    return frame.size.x / max(frame.size.y, 1.0);
}

/// `v` turned by `a` radians.
fn spin(v: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

/// Smooth noise in 0..1, a hill or a hollow to each unit of `p`.
fn hills(p: vec2<f32>, seed: f32) -> f32 {
    let cell = floor(p);
    let f = p - cell;
    let u = f * f * f * (f * (f * 6.0 - vec2<f32>(15.0)) + vec2<f32>(10.0));
    let top = mix(hash(cell, seed), hash(cell + vec2<f32>(1.0, 0.0), seed), u.x);
    let foot = mix(hash(cell + vec2<f32>(0.0, 1.0), seed), hash(cell + vec2<f32>(1.0, 1.0), seed), u.x);
    return mix(top, foot, u.y);
}

/// Three sizes of `hills` over each other, in 0..1.
fn cloudy(p: vec2<f32>, seed: f32) -> f32 {
    let q = vec2<f32>(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
    let r = vec2<f32>(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8);
    return hills(p, seed) * 0.55 + hills(q * 2.07, seed + 1.0) * 0.29 + hills(r * 4.21, seed + 2.0) * 0.16;
}

/// The light a colour knob stands for: 50 the house's cyan, and the rest of
/// the wheel to either side.
fn tinted(knob: f32) -> vec3<f32> {
    let hue = fract(0.515 + (knob - 50.0) / 100.0);
    let ring = clamp(abs(fract(vec3<f32>(hue) + vec3<f32>(0.0, 0.6667, 0.3333)) * 6.0 - vec3<f32>(3.0)) - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0));
    return ring * ring * 0.97 + vec3<f32>(0.03);
}

/// How far the look has taken hold at `amount` of 1: an eased climb, since
/// light mixed evenly would leave a bright day showing through a night.
fn taken(amount: f32) -> f32 {
    let left = 1.0 - clamp(amount, 0.0, 1.0);
    return 1.0 - left * left * left;
}

/// The picture at night: its light held to `level`, its darks darker still,
/// its colour half gone and what is left leaning to `lean`.
fn night(rgb: vec3<f32>, level: f32, lean: vec3<f32>) -> vec3<f32> {
    let l = max(luma(rgb), 0.0);
    let deep = l * sqrt(l / (l + 0.35)) / (1.0 + 0.4 * l);
    let grey = saturation(rgb, 0.7) / max(l, 1e-4);
    return max(grey, vec3<f32>(0.0)) * deep * level * mix(vec3<f32>(1.0), lean, 0.6);
}

/// Five sizes of `hills`, each turned from the last, in 0..1.
fn billow(p: vec2<f32>, seed: f32) -> f32 {
    var q = p;
    var sum = 0.0;
    var part = 0.5;
    for (var i = 0; i < 5; i++) {
        sum += hills(q, seed + f32(i)) * part;
        part *= 0.5;
        q = vec2<f32>(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8) * 2.03 + vec2<f32>(3.7, 1.9);
    }
    return sum;
}

/// How thick the smoke lies at `p`: billows folded through billows, the
/// fine ones drawn out along the folds of the broad.
fn plume(p: vec2<f32>, t: f32, seed: f32) -> f32 {
    let up = vec2<f32>(p.x, p.y + t * 0.3) * 2.3;
    let fold = vec2<f32>(billow(up + vec2<f32>(0.0, t * 0.16), seed), billow(up + vec2<f32>(5.2, 1.3 - t * 0.13), seed + 10.0)) - vec2<f32>(0.48);
    let body = billow(up * 1.15 + vec2<f32>(fold.x * 2.9, fold.y * 1.7) + vec2<f32>(0.0, t * 0.1), seed + 20.0);
    let along = clamp(0.5 + dot(fold, vec2<f32>(1.6, -1.6)), 0.0, 1.0);
    return pow(smoothstep(0.4, 0.8, body + 0.14 * (p.y - 0.3)), 1.4) * (0.45 + 0.9 * along);
}

fn cloud(uv: vec2<f32>) -> vec4<f32> {
    let t = frame.time * (0.12 + 1.0 * params.speed / 100.0) + 4.0;
    let p = vec2<f32>((uv.x - 0.5) * wide(), uv.y);
    // Thick at the foot and the sides, thin before the middle of the frame.
    let m = vec2<f32>((uv.x - 0.5) * 2.0, (uv.y - 0.42) * 1.5);
    let clear = 1.0 - 0.9 * exp(-dot(m, m) * 2.2);
    let far = plume(p * 1.2 + vec2<f32>(3.0, 0.0), t * 0.75, 101.0) * (0.6 + 0.4 * uv.y) * (0.1 + 0.9 * clear);
    let near = plume(p * 0.85, t, 151.0) * (0.25 + 0.95 * smoothstep(0.1, 0.95, uv.y)) * clear;
    return vec4<f32>(far, near, 0.0, 1.0);
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let base = sample(uv);
    let tint = tinted(params.hue);
    let here = cloud_at(uv);
    // Thinner towards the light above means brighter.
    let above = cloud_at(uv + vec2<f32>(0.006 / wide(), -0.016));
    let lit = clamp(0.75 + (here.x + here.y - above.x - above.y) * 0.95, 0.45, 1.35);
    // Dark things stand before the far smoke, bright ones let it by.
    let level = to_display(vec3<f32>(clamp(luma(base.rgb), 0.0, 1.0))).x;
    let back = here.x * (0.25 + 0.85 * smoothstep(0.15, 0.7, level));
    let thick = back + here.y * 1.1;
    let veil = (1.0 - exp(-thick * 1.9)) * (0.45 + 0.55 * params.amount / 100.0);
    let glow = mix(tint * 0.75, mix(tint, vec3<f32>(1.0), 0.28), smoothstep(0.35, 1.1, thick * lit));
    let dark = night(base.rgb, 0.1, tint * 1.2 + vec3<f32>(0.25));
    let c = dark * (1.0 - 0.8 * veil) + glow * veil * mix(veil, 1.0, 0.3) * lit * 1.6;
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
