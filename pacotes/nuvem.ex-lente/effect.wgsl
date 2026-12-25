struct Params { amount: f32, streak: f32, speed: f32 }

// Lens flare. A light drifts across the upper frame; round it a burst of
// fine rays and a ringed halo, through it a long anamorphic streak, and down
// the line from it through the middle a train of ghosts. It takes its colour
// from the picture it stands in, and the picture's own lights leave streaks.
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

/// A six-bladed ghost of size `s`: a faint pane with a brighter rim.
fn ghost(p: vec2<f32>, s: f32, rim: f32) -> f32 {
    let q = abs(p);
    let d = max(q.x * 0.866 + q.y * 0.5, q.y) / s;
    let pane = 1.0 - smoothstep(0.9, 1.04, d);
    return pane * (0.32 + rim * smoothstep(0.55, 0.98, d));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = params.amount / 100.0;
    let a = wide();
    let t = frame.time * (0.1 + 0.9 * params.speed / 100.0);
    let base = sample(uv);
    let p = (uv - vec2<f32>(0.5)) * vec2<f32>(a, 1.0);
    let big = min(a, 0.9) / 0.5625;
    let sun = vec2<f32>(a * (0.27 * cos(t * 0.6 + 0.5)), -0.27 + 0.055 * sin(t * 0.85));
    let q = p - sun;
    let r = max(length(q), 1e-4);

    // The colour and strength of the light come from where it stands.
    let home = sun / vec2<f32>(a, 1.0) + vec2<f32>(0.5);
    let e = 0.05;
    let there = (sample(home) + sample(home + vec2<f32>(e / a, e)) + sample(home + vec2<f32>(-e / a, e)) + sample(home + vec2<f32>(e / a, -e)) + sample(home - vec2<f32>(e / a, e))).rgb * 0.2;
    let level = max(luma(there), 0.02);
    let own = mix(vec3<f32>(1.0), clamp(there / level, vec3<f32>(0.0), vec3<f32>(2.2)), 0.4);
    let warm = vec3<f32>(1.0, 0.72, 0.42) * own;
    let cold = vec3<f32>(0.1, 0.42, 1.0);
    let flick = 0.96 + 0.04 * sin(t * 9.0) * sin(t * 5.3);
    let power = (0.8 + 0.35 * smoothstep(0.05, 0.8, level)) * flick;

    // The light itself: a hot heart, a wide bloom, and rays of two sizes.
    let way = q / r;
    let ray = hills(way * 14.0 + vec2<f32>(t * 0.4, 0.0), 501.0) * hills(way * 41.0 - vec2<f32>(0.0, t * 0.5), 502.0);
    var f = vec3<f32>(1.0, 0.95, 0.88) * exp(-r * r / (0.00042 * big)) * 3.2;
    f += warm * (0.6 * exp(-r * 17.0 / big) + 0.07 * exp(-r * 3.2 / big));
    f += warm * smoothstep(0.12, 0.6, ray) * exp(-r * 9.0 / big) * 0.75;

    // The streak: a needle of white in a long blue blade.
    let blade = params.streak / 100.0;
    let long = exp(-abs(q.x) * mix(7.0, 1.5, blade) / max(a, 0.5) * 0.56);
    let shimmer = 0.75 + 0.5 * hills(vec2<f32>(q.x * 16.0 + t * 0.7, 1.0), 503.0);
    f += (cold * exp(-abs(q.y) * 95.0) * 1.05 + vec3<f32>(0.75, 0.9, 1.0) * exp(-abs(q.y) * 520.0) * 1.25) * long * shimmer * blade * 1.5;
    f += cold * exp(-abs(q.y - 0.013) * 420.0) * long * long * blade * 0.35;

    // The halo: a ring parted into colours, brighter in patches.
    let ring = vec3<f32>(r, r - 0.0065, r - 0.013) - vec3<f32>(0.205 * big);
    f += exp(-ring * ring * 9000.0) * (0.04 + 0.32 * smoothstep(0.45, 0.8, hills(way * 2.6 + vec2<f32>(t * 0.3, 2.0), 504.0)));

    // Ghosts strung through the middle.
    let line = -sun;
    f += vec3<f32>(0.15, 0.75, 0.55) * ghost(p - line * 0.35, 0.026 * big, 0.6) * 0.16;
    f += vec3<f32>(1.0, 0.45, 0.12) * ghost(p - line * 0.62, 0.05 * big, 0.9) * 0.13;
    f += vec3<f32>(0.2, 0.45, 1.0) * ghost(p - line * 0.95, 0.085 * big, 1.1) * 0.12;
    f += vec3<f32>(0.8, 0.25, 0.9) * ghost(p - line * 1.2, 0.034 * big, 0.5) * 0.16;
    let last = p - line * 1.55;
    f += vec3<f32>(ghost(last, 0.128 * big, 1.6), ghost(last, 0.125 * big, 1.6), ghost(last, 0.122 * big, 1.6)) * vec3<f32>(0.5, 0.75, 1.0) * 0.085;
    f += vec3<f32>(0.5, 0.9, 1.0) * exp(-length(p + line * 0.45) * 60.0 / big) * 0.7;

    // The picture's own bright spots, drawn out sideways by the same glass.
    var spill = vec3<f32>(0.0);
    for (var i = 1; i <= 4; i++) {
        let far = f32(i * i) * 0.011 / a;
        let two = max(sample(uv + vec2<f32>(far, 0.0)).rgb, vec3<f32>(0.0)) + max(sample(uv - vec2<f32>(far, 0.0)).rgb, vec3<f32>(0.0));
        spill += max(two * 0.5 - vec3<f32>(0.75), vec3<f32>(0.0)) / f32(i);
    }
    f += min(spill, vec3<f32>(1.5)) * vec3<f32>(0.25, 0.6, 1.0) * 0.3 * blade;

    // The lens stops down before the light: the rest of the frame deepens.
    let deep = night(base.rgb, 0.24, vec3<f32>(0.85, 0.95, 1.1));
    let c = mix(base.rgb, deep + base.rgb * warm * exp(-r * 4.0) * 0.4, taken(k)) + f * power * k;
    return vec4<f32>(c, base.a);
}
