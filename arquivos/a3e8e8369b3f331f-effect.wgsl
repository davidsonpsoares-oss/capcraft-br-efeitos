struct Params { amount: f32, size: f32, threshold: f32, speed: f32 }

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

// Star glints. `bright` parts the frame into cells and, in each, tries a few
// places and keeps the brightest: x and y are where, z how bright. The last
// pass sets a long-armed star on every place kept that is bright enough, each
// swelling and fading in its own time, over a softly deepened picture.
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

/// How many cells a frame height holds.
const CELLS: f32 = 9.0;

fn bright(uv: vec2<f32>) -> vec4<f32> {
    let grid = vec2<f32>(wide(), 1.0) * CELLS;
    let id = floor(uv * grid);
    // The places tried change only while the cell's star is out.
    let life = frame.time * (0.25 + 0.75 * params.speed / 100.0) + hash(id, 701.0);
    let turn = floor(life);
    var best = vec3<f32>(0.5, 0.5, -1.0);
    for (var i = 0; i < 14; i++) {
        let at = vec2<f32>(hash(id, 702.0 + f32(i) + turn * 31.0), hash(id, 722.0 + f32(i) + turn * 31.0));
        let c = max(sample((id + at) / grid).rgb, vec3<f32>(0.0));
        let l = max(luma(c), 0.6 * max(max(c.r, c.g), c.b));
        if (l > best.z) {
            best = vec3<f32>(at, l);
        }
    }
    return vec4<f32>(best, 1.0);
}

/// A star of size `s` at `q`: four long arms, four short, a heart, a halo.
fn star(q: vec2<f32>, s: f32) -> vec2<f32> {
    let u = abs(q) / s;
    let v = abs(spin(q, 0.7853982)) / s;
    let long = exp(-u.y * 75.0 / (0.25 + 1.6 * max(1.0 - u.x, 0.0))) * pow(max(1.0 - u.x, 0.0), 2.5) + exp(-u.x * 75.0 / (0.25 + 1.6 * max(1.0 - u.y, 0.0))) * pow(max(1.0 - u.y, 0.0), 2.5);
    let short = exp(-v.y * 60.0) * sq(max(1.0 - v.x * 2.6, 0.0)) + exp(-v.x * 60.0) * sq(max(1.0 - v.y * 2.6, 0.0));
    let r = length(q) / s;
    return vec2<f32>(long * 1.1 + short * 0.5 + 1.5 * exp(-r * r * 260.0), 0.22 * exp(-r * 7.0) * max(1.0 - r, 0.0) + 0.1 * exp(-sq((r - 0.33) * 26.0)));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = params.amount / 100.0;
    let base = sample(uv);
    let grid = vec2<f32>(wide(), 1.0) * CELLS;
    let g = uv * grid;
    let id = floor(g);
    let need = from_display(vec3<f32>(0.3 + 0.68 * params.threshold / 100.0)).x;

    var light = vec3<f32>(0.0);
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let c = id + vec2<f32>(f32(x), f32(y));
            if (c.x < 0.0 || c.y < 0.0 || c.x >= grid.x || c.y >= grid.y || hash(c, 741.0) < 0.3) {
                continue;
            }
            let kept = bright_at((c + vec2<f32>(0.5)) / grid);
            let life = frame.time * (0.25 + 0.75 * params.speed / 100.0) + hash(c, 701.0);
            let beat = sin(fract(life) * 3.14159265);
            let seen = smoothstep(need * 0.75, need * 1.25 + 0.02, kept.z) * beat * beat;
            if (seen <= 0.0) {
                continue;
            }
            let roll = hash(c, 742.0 + floor(life));
            let s = (0.22 + 0.78 * roll * roll) * (0.55 + 0.6 * params.size / 100.0) * (0.6 + 0.4 * beat);
            let q = spin(g - c - kept.xy, 0.12 * sin(frame.time * 0.8 + roll * 6.0));
            let lit = star(q, min(s, 0.98)) * seen;
            let hue = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.1, 4.2) + vec3<f32>(roll * 17.0 + length(q) * 5.0));
            light += vec3<f32>(lit.x * 1.5) + mix(vec3<f32>(0.75, 0.88, 1.0), hue * 1.4, 0.45) * lit.y * 1.8;
        }
    }

    // Fine glitter wherever the picture is bright.
    let fine = uv * vec2<f32>(wide(), 1.0) * 62.0;
    let at = floor(fine);
    let near = fract(fine) - vec2<f32>(0.2 + 0.6 * hash(at, 751.0), 0.2 + 0.6 * hash(at, 752.0));
    let twinkle = pow(max(sin(frame.time * (2.0 + 3.0 * hash(at, 753.0)) + 60.0 * hash(at, 754.0)), 0.0), 8.0);
    let l = luma(base.rgb);
    light += vec3<f32>(0.95, 0.97, 1.0) * exp(-dot(near, near) * 160.0) * twinkle * step(0.8, hash(at, 755.0)) * smoothstep(need * 0.5, need * 1.2, l);

    let deep = night(base.rgb, 0.5, vec3<f32>(1.0, 0.95, 1.1)) + base.rgb * 0.06;
    let c = mix(base.rgb, deep, taken(k) * 0.9) + light * k;
    return vec4<f32>(c, base.a);
}
