struct Params { amount: f32, speed: f32, hue: f32, center: vec2<f32> }

// Shockwave. Every beat a ring of force bursts from the centre: it bends the
// picture as it passes, parts its colours, and carries a crackling bright
// edge with a wake of light and flung sparks behind it.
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
    let k = params.amount / 100.0;
    let a = wide();
    let tint = tinted(params.hue);
    let base = sample(uv);
    let p = (uv - params.center) * vec2<f32>(a, 1.0);
    let r = max(length(p), 1e-4);
    let way = p / r;
    let rate = 0.35 + 0.7 * params.speed / 100.0;
    let span = length(vec2<f32>(a, 1.0)) * 0.72;

    var push = 0.0;
    var edge = 0.0;
    var wake = 0.0;
    var arcs = 0.0;
    var spark = 0.0;
    var burst = 0.0;
    for (var i = 0; i < 2; i++) {
        let beat = frame.time * rate + 0.2 + 0.5 * f32(i);
        let id = floor(beat) + 37.0 * f32(i);
        let x = fract(beat);
        // Out fast, then slowing, and gone before the next.
        let grown = 1.0 - pow(1.0 - x, 2.2);
        let front = grown * span;
        let live = (1.0 - x) * (1.0 - x) * smoothstep(0.0, 0.05, x);
        let rough = (hills(way * 3.0 + vec2<f32>(id, x * 2.0), 601.0) - 0.5) * 0.035 * grown;
        let d = r - front + rough;
        let broad = 0.028 + 0.05 * grown;
        push += -d / broad * exp(-d * d / (broad * broad)) * live * 0.075;
        edge += (exp(-abs(d) * 230.0) * 1.3 + 0.42 * exp(-abs(d) * 34.0)) * live;
        wake += (1.0 - smoothstep(-0.02, 0.02, d)) * exp(d * 7.0) * live * (0.35 + 0.65 * hills(vec2<f32>(way.x * 7.0 + id, way.y * 7.0 + r * 5.0), 602.0));
        // Arcs of current crawling along the edge.
        let crawl = (hills(way * 11.0 + vec2<f32>(id * 3.0, frame.time * 3.0), 603.0) - 0.5) * 0.09 + (hills(way * 31.0 - vec2<f32>(frame.time * 4.0, id), 604.0) - 0.5) * 0.035;
        arcs += 0.0016 / (abs(d + crawl + 0.012) + 0.0014) * live * smoothstep(0.4, 0.65, hills(way * 4.0 + vec2<f32>(id, frame.time), 605.0)) * smoothstep(0.02, 0.12, front);
        // Sparks flung out behind it.
        let turns = (atan2(p.y, p.x) / 6.2831853 + 0.5) * 46.0;
        let ray = floor(turns);
        let out = front * (0.55 + 0.5 * hash(vec2<f32>(ray, id), 606.0));
        let dash = r - out;
        let off = (fract(turns) - 0.5) * 6.2831853 / 46.0 * r;
        spark += step(0.5, hash(vec2<f32>(ray, id), 607.0)) * exp(-abs(off) * 420.0) * smoothstep(-0.06 * live - 0.01, 0.0, dash) * (1.0 - smoothstep(0.0, 0.004, dash)) * live * 2.2;
        burst += exp(-r * (9.0 + 30.0 * x)) * exp(-x * 9.0);
    }

    // The picture bent outward, its colours each by their own amount.
    let bend = way * push * k / vec2<f32>(a, 1.0);
    let red = sample(uv - bend * 1.28).r;
    let mid = sample(uv - bend);
    let blue = sample(uv - bend * 0.74).b;
    let bent = vec3<f32>(red, mid.g, blue);
    let c = mix(bent, night(bent, 0.3, tint * 1.1 + vec3<f32>(0.3)), taken(k) * 0.92);

    let hot = smoothstep(0.55, 1.6, edge + arcs * 0.5);
    let light = mix(tint, vec3<f32>(1.0), 0.15 + 0.6 * hot) * (edge + arcs * 0.7 + spark) + tint * wake * 0.32 + mix(tint, vec3<f32>(1.0), 0.5) * burst * 1.4;
    let lit = min(bent, vec3<f32>(1.2)) * tint * (wake * 0.6 + exp(-r * 3.0) * burst + min(edge, 1.0) * 0.6);
    return vec4<f32>(c + (light + lit) * k, base.a);
}
