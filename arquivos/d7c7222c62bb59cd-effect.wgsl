struct Params { amount: f32, split: f32, speed: f32 }

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

// Prism. The picture is dimmed and its edges part into the spectrum, and
// bands of rainbow light slide over it, bending where the picture rises from
// dark to light as they would over a body. `across` and `down` blur the
// picture for that rise and for the glow on its outlines.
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

fn across(uv: vec2<f32>) -> vec4<f32> {
    var sum = vec4<f32>(0.0);
    var all = 0.0;
    for (var i = -5; i <= 5; i++) {
        let w = exp(-f32(i * i) * 0.09);
        sum += min(sample(uv + vec2<f32>(f32(i) * 0.0055 / wide(), 0.0)), vec4<f32>(1.5)) * w;
        all += w;
    }
    return sum / all;
}

fn down(uv: vec2<f32>) -> vec4<f32> {
    var sum = vec4<f32>(0.0);
    var all = 0.0;
    for (var i = -5; i <= 5; i++) {
        let w = exp(-f32(i * i) * 0.09);
        sum += across_at(uv + vec2<f32>(0.0, f32(i) * 0.0055)) * w;
        all += w;
    }
    return sum / all;
}

/// The spectrum from red at 0 to violet at 1, dark beyond.
fn spectrum(x: f32) -> vec3<f32> {
    let r = exp(-sq((x - 0.2) * 4.6)) + 0.4 * exp(-sq((x - 0.93) * 7.5));
    let g = exp(-sq((x - 0.44) * 5.0)) * 0.85;
    let b = exp(-sq((x - 0.74) * 4.8)) * 1.15;
    return vec3<f32>(r, g, b) * smoothstep(-0.12, 0.08, x) * (1.0 - smoothstep(0.92, 1.12, x));
}

/// One band of split light lying along `way`, `off` from the middle, `broad`
/// across, broken along its length.
fn band(p: vec2<f32>, way: f32, off: f32, broad: f32, t: f32, seed: f32) -> vec3<f32> {
    let q = spin(p, -way);
    let fan = broad * (0.8 + 1.1 * hills(vec2<f32>(q.x * 1.7 + t * 0.4, seed), seed)) ;
    let x = (q.y - off) / fan + 0.5;
    let reach = smoothstep(0.3, 0.72, hills(vec2<f32>(q.x * 2.1 - t * 0.7, seed * 1.7 + t * 0.15), seed + 5.0));
    let threads = 0.6 + 0.7 * hills(vec2<f32>(q.x * 1.3, q.y * 70.0), seed + 7.0);
    return spectrum(x) * reach * threads;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let a = wide();
    let t = frame.time * (0.15 + params.speed / 100.0 * 1.1);
    let p = (uv - vec2<f32>(0.5)) * vec2<f32>(a, 1.0);
    let base = sample(uv);

    // The picture through the prism: five colours of it, each a little aside.
    let way = vec2<f32>(0.83, -0.55);
    let apart = params.split / 100.0 * 0.03 * (0.35 + 1.2 * dot(p, p) + 0.35 * sin(t * 1.3));
    var part = vec3<f32>(0.0);
    var all = vec3<f32>(0.0);
    for (var i = 0; i < 6; i++) {
        let x = (f32(i) + 0.5) / 6.0;
        let s = spectrum(x);
        part += sample(uv + way * (x - 0.5) * apart / vec2<f32>(a, 1.0)).rgb * s;
        all += s;
    }
    part = part / all;

    let soft = down_at(uv).rgb;
    let level = to_display(vec3<f32>(luma(soft))).x;
    let e = 0.011;
    let slope = vec2<f32>(
        to_display(vec3<f32>(luma(down_at(uv + vec2<f32>(e / a, 0.0)).rgb))).x - level,
        to_display(vec3<f32>(luma(down_at(uv + vec2<f32>(0.0, e)).rgb))).x - level);
    let steep = clamp(length(slope) * 4.0, 0.0, 1.0);

    // The bands bend over the picture's rises.
    let bent = p + slope * 0.09 + way * (level - 0.5) * 0.035;
    var light = band(bent, -0.62, -0.19 + 0.05 * sin(t * 0.7), 0.17, t, 51.0)
        + band(bent, -0.95, 0.13 + 0.06 * sin(t * 0.5 + 2.0), 0.12, t * 0.8 + 3.0, 61.0)
        + band(bent, -0.42, 0.36 + 0.05 * cos(t * 0.6), 0.15, t * 1.1 + 7.0, 71.0)
        + band(bent, 0.5, -0.3 + 0.04 * cos(t * 0.8), 0.08, t * 0.9 + 11.0, 81.0) * 0.8;
    light += band(bent, -0.75, -0.02 + 0.07 * sin(t * 0.45 + 4.0), 0.07, t * 1.2 + 17.0, 91.0) * 1.1;
    light *= 0.4 + 1.1 * level;

    // Outlines take a cold glow, tipped with the spectrum.
    let rim = steep * steep;
    let tip = spectrum(fract(dot(p, vec2<f32>(1.3, 0.9)) + t * 0.15));
    let dim = night(part, 0.17, vec3<f32>(0.55, 0.95, 1.2));
    let c = dim + light * (0.34 + 0.75 * min(part, vec3<f32>(1.0))) + (vec3<f32>(0.03, 0.4, 0.55) * 0.55 + tip * 0.5) * rim * 0.8;
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
