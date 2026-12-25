struct Params { amount: f32, hue: f32, density: f32, speed: f32 }

// Energy particles. Motes in five depths stream up the frame on a winding
// current, near ones large and soft, far ones sharp, each with a tail; bands
// of charged light wind behind them, and the picture takes their glow.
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

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let a = wide();
    let t = frame.time * (0.25 + 1.5 * params.speed / 100.0) + 3.0;
    let base = sample(uv);
    let tint = tinted(params.hue);
    let other = tinted(params.hue + 24.0);
    let p = vec2<f32>((uv.x - 0.5) * a, uv.y);

    var glow = 0.0;
    var hot = 0.0;
    var second = 0.0;
    for (var i = 0; i < 6; i++) {
        let f = f32(i);
        let z = 3.2 + 2.6 * f;
        let seed = 301.0 + f * 7.0;
        // The current: the whole depth sways as it climbs.
        let sway = 0.05 * sin(p.y * (3.0 + f * 0.6) + t * 0.9 + f * 1.7) + 0.02 * sin(p.y * 9.0 - t * 1.4 + f);
        let lane = floor((p.x + sway) * z);
        let pace = 0.2 + 0.22 * hash(vec2<f32>(lane, 1.0), seed) - 0.016 * f;
        let g = vec2<f32>((p.x + sway) * z, (p.y + t * pace) * z * 0.62 + 17.0 * hash(vec2<f32>(lane, 2.0), seed));
        let id = floor(g);
        if (hash(id, seed + 1.0) > 0.15 + 0.7 * params.density / 100.0) {
            continue;
        }
        let near = hash(id, seed + 2.0);
        let q = (fract(g) - vec2<f32>(0.3 + 0.4 * hash(id, seed + 3.0), 0.32)) / vec2<f32>(1.0, 0.62);
        let size = (0.022 + 0.05 * near * near) * (1.0 + 0.6 * f * 0.2);
        let blink = 0.55 + 0.45 * sin(t * (2.0 + 4.0 * near) + near * 40.0);
        let r = length(q) / size;
        // A tail below, thinning away.
        let below = max(q.y, 0.0);
        let tail = exp(-abs(q.x) / size * (1.8 + below * 5.0)) * exp(-below * 5.5) * step(0.0, q.y) * (1.0 - smoothstep(0.7, 0.98, q.y));
        let fade = 1.0 - smoothstep(0.3, 0.5, abs(q.x));
        let core = exp(-r * r * 0.9);
        let halo = 0.24 * exp(-r * 0.62) * fade * fade;
        let one = (core * 1.7 + halo + tail * 0.75) * blink;
        glow += one;
        hot += core * blink;
        second += one * step(0.62, hash(id, seed + 4.0));
    }

    // Ribbons of charge winding up behind the motes.
    let w = p.x + 0.1 * sin(p.y * 4.2 + t * 0.8) + 0.05 * sin(p.y * 9.5 - t * 1.1);
    let flow = cloudy(vec2<f32>(w * 9.0, p.y * 1.5 + t * 0.35), 351.0);
    let thread = 1.0 - abs(2.0 * hills(vec2<f32>(w * 13.0 + flow * 2.0, p.y * 1.3 + t * 0.5), 361.0) - 1.0);
    let ribbon = pow(thread, 9.0) * smoothstep(0.42, 0.75, flow) * (0.35 + 0.75 * uv.y);
    let level = to_display(vec3<f32>(clamp(luma(base.rgb), 0.0, 1.0))).x;

    let share = clamp(second / max(glow, 1e-3), 0.0, 1.0);
    let hue = mix(tint, other, share);
    let shine = hue * glow + vec3<f32>(0.9) * hot * 0.9 + tint * ribbon * 0.75 * (0.4 + 0.6 * level);
    let foot = tint * smoothstep(0.55, 1.1, uv.y) * 0.05;
    let c = night(base.rgb, 0.12, tint * 1.2 + vec3<f32>(0.25)) + foot
        + min(base.rgb, vec3<f32>(1.0)) * tint * (0.08 + 0.5 * min(glow + ribbon, 1.0) + 0.1 * uv.y * uv.y)
        + shine * (0.5 + 0.6 * params.amount / 100.0);
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
