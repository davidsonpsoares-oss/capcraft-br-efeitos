struct Params { amount: f32, size: f32, across: f32, height: f32 }

// Black hole. The picture is drawn round the hole as its light would bend,
// then dimmed for the night of it. A tilted disc of fire turns about the
// hole: its near half crosses in front, and its far half is seen bent up
// over the shadow and, faintly, under it. Cold gas winds in from afar.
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

/// Noise round a ring: `r` across it, `turns` along it, `n` hills a turn.
fn ringed(r: f32, turns: f32, n: f32, seed: f32) -> f32 {
    let y = fract(turns) * n;
    let cell = vec2<f32>(floor(r), floor(y));
    let f = vec2<f32>(r, y) - cell;
    let u = f * f * (vec2<f32>(3.0) - 2.0 * f);
    let next = (cell.y + 1.0) % n;
    let a = mix(hash(cell, seed), hash(cell + vec2<f32>(1.0, 0.0), seed), u.x);
    let b = mix(hash(vec2<f32>(cell.x, next), seed), hash(vec2<f32>(cell.x + 1.0, next), seed), u.x);
    return mix(a, b, u.y);
}

/// The fire of the disc at `r` shadow radii out, `turns` round it.
fn fire(r: f32, turns: f32, t: f32) -> vec3<f32> {
    let wind = turns - 0.22 * log(max(r, 0.1)) * 2.0;
    let threads = ringed(r * 13.0, wind + t * 0.11, 7.0, 21.0) * 0.55 + ringed(r * 31.0, wind + t * 0.15, 13.0, 22.0) * 0.45;
    let clumps = ringed(r * 3.0, wind + t * 0.13, 5.0, 23.0);
    let heat = smoothstep(1.25, 1.5, r) * exp(-(r - 1.4) * 1.15) * (1.0 - smoothstep(2.6, 4.4, r));
    let glow = heat * (0.22 + 1.9 * threads * threads) * (0.55 + 0.9 * clumps);
    let far = smoothstep(1.4, 3.4, r);
    let hue = mix(vec3<f32>(1.0, 0.62, 0.3), vec3<f32>(1.0, 0.2, 0.035), far);
    // Out at its hem the last of the gas has cooled to blue.
    return hue * glow * 3.6 + vec3<f32>(0.05, 0.35, 0.6) * threads * threads * smoothstep(2.6, 3.4, r) * (1.0 - smoothstep(3.5, 4.6, r)) * 0.45;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let a = wide();
    let k = taken(params.amount / 100.0);
    let t = frame.time;
    let big = min(a, 0.8);
    let rs = big * (0.05 + 0.17 * params.size / 100.0);
    let p = (uv - vec2<f32>(params.across, params.height) / 100.0) * vec2<f32>(a, 1.0) / rs;
    let r = max(length(p), 1e-3);
    let px = 1.5 / (frame.size.y * rs);

    // The lens: light passing at `r` left the picture nearer in, and is
    // dragged round a little by the turning.
    let pull = 1.0 / (1.0 + 0.035 * r * r);
    let bent = spin(p * (1.0 - 1.9 * pull / (r * r)), 0.7 * pull / (r * r));
    let split = 0.045 * pull / r;
    let home = vec2<f32>(params.across, params.height) / 100.0;
    let there = home + bent * rs / vec2<f32>(a, 1.0);
    let step_out = (there - home) * split;
    let mid = sample(clamp(there, vec2<f32>(0.0), vec2<f32>(1.0)));
    let red = sample(clamp(there + step_out, vec2<f32>(0.0), vec2<f32>(1.0))).r;
    let blue = sample(clamp(there - step_out, vec2<f32>(0.0), vec2<f32>(1.0))).b;
    var c = vec3<f32>(red, mid.g, blue);

    // Night falls towards the hole, and what is left is cold.
    c = night(c, mix(0.24, 0.06, exp(-r * 0.12)), vec3<f32>(0.4, 0.95, 1.25));
    // The fire lights the picture round it.
    c += mid.rgb * vec3<f32>(1.0, 0.42, 0.14) * exp(-abs(r - 1.5) * 0.45) * 0.28;

    // Cold gas winding in, and dust lit in it.
    let turns = atan2(p.y, p.x) / 6.2831853;
    let arm = turns * 6.2831853 + 2.3 * log(r) - t * 0.16;
    let lane = vec2<f32>(cos(arm), sin(arm)) * 1.7;
    let gas = cloudy(lane * vec2<f32>(1.0, 1.6) + vec2<f32>(0.0, log(r) * 2.6 + t * 0.12), 31.0);
    let strands = cloudy(lane * 2.4 + vec2<f32>(log(r) * 7.0 + t * 0.2, 5.0), 34.0);
    let wisps = smoothstep(0.48, 0.86, gas) * (0.25 + 2.4 * strands * strands) * smoothstep(2.2, 3.6, r) * exp(-max(r - 3.5, 0.0) * 0.12);
    c += vec3<f32>(0.02, 0.5, 0.72) * wisps * 0.7;
    let sky = p * 3.2;
    let id = floor(sky);
    let at = fract(sky) - vec2<f32>(0.25 + 0.5 * hash(id, 41.0), 0.25 + 0.5 * hash(id, 42.0));
    let lit = step(0.9, hash(id, 43.0)) * (0.6 + 0.4 * sin(t * 3.0 + hash(id, 44.0) * 6.28));
    c += vec3<f32>(0.6, 0.9, 1.0) * lit * (1.0 - smoothstep(0.0, 0.07, length(at))) * smoothstep(1.6, 2.4, r);

    // The disc, tilted: its far half first, bent over the shadow.
    let q = spin(p, 0.33);
    let flat_at = vec2<f32>(q.x, q.y / 0.21);
    let disc_r = length(flat_at);
    let disc_turn = atan2(flat_at.y, flat_at.x) / 6.2831853;
    // The side that comes towards us burns brighter.
    let side = 1.0 + 0.55 * q.x / max(r, 1.0);
    let near = smoothstep(-0.05, 0.05, q.y);
    c += fire(disc_r, disc_turn, t) * side * (1.0 - near) * smoothstep(1.0, 1.25, r);
    let bent_turn = atan2(q.y, q.x) / 6.2831853;
    let above = 1.0 - smoothstep(-0.35, 0.25, q.y / r);
    let arch = fire(1.38 + (r - 1.06) * mix(3.4, 1.9, above), bent_turn, t * 1.2) * step(1.0, r) * mix(0.28, 1.1, above);
    c += arch * side;

    // The shadow, the thin ring of light that skirts it, and its glare.
    c *= smoothstep(1.0 - px, 1.0 + px, r);
    let skirt = exp(-abs(r - 1.03) * 26.0) + 0.3 * exp(-max(r - 1.0, 0.0) * 3.2) * step(1.0, r);
    c += vec3<f32>(1.0, 0.55, 0.24) * skirt * 1.15 * side;
    c += vec3<f32>(1.0, 0.4, 0.12) * exp(-abs(q.y) * 3.4) * exp(-abs(q.x) * 0.62) * 0.2 * step(1.0, r);
    // The near half crosses in front of it all.
    let front = fire(disc_r, disc_turn, t) * near;
    c = c * (1.0 - 0.75 * clamp(luma(front), 0.0, 1.0)) + front * side * 1.25;
    let base = sample(uv);
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
