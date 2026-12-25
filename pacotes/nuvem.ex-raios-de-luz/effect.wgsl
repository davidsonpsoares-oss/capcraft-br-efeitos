struct Params { amount: f32, hue: f32, across: f32, height: f32 }

// Light rays. `bright` keeps the picture's lit parts, `streak` drags them out
// from the source, so whatever is dark stands before the light and throws a
// shadow through the haze; the last pass fans beams out of the source and
// lets them through where the streaks say.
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

fn source_at() -> vec2<f32> {
    return vec2<f32>(params.across, params.height) / 100.0;
}

fn bright(uv: vec2<f32>) -> vec4<f32> {
    let o = 1.0 / frame.size;
    let c = (sample(uv + o * vec2<f32>(-1.0, -1.0)) + sample(uv + o * vec2<f32>(1.0, -1.0))
        + sample(uv + o * vec2<f32>(-1.0, 1.0)) + sample(uv + o * vec2<f32>(1.0, 1.0))) * 0.25;
    let l = min(to_display(vec3<f32>(max(luma(c.rgb), 0.0))).x, 1.3);
    let open = smoothstep(0.42, 0.92, l);
    return vec4<f32>(min(c.rgb, vec3<f32>(2.0)) * open, open);
}

fn streak(uv: vec2<f32>) -> vec4<f32> {
    let q = floor(uv / streak_step());
    let turn = fract(52.9829189 * fract(dot(q, vec2<f32>(0.06711056, 0.00583715))));
    let to = (source_at() - uv) * 0.85;
    var sum = vec4<f32>(0.0);
    var all = 0.0;
    for (var i = 0; i < 16; i++) {
        let x = (f32(i) + turn) / 16.0;
        let w = 1.0 - 0.6 * x;
        sum += bright_at(uv + to * x) * w;
        all += w;
    }
    return sum / all;
}

/// One pixel of the pass the streaks are drawn in.
fn streak_step() -> vec2<f32> {
    return bright_texel();
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let a = wide();
    let t = frame.time;
    let tint = tinted(params.hue);
    let base = sample(uv);
    let p = (uv - source_at()) * vec2<f32>(a, 1.0);
    let r = max(length(p), 1e-4);
    let way = p / r;

    // Beams: hills round the source, narrow over broad, slowly crossing.
    let slow = t * 0.22;
    let broad = hills(way * 3.1 + vec2<f32>(slow, -slow * 0.6), 91.0);
    let narrow = hills(way * 7.5 + vec2<f32>(-slow * 1.4, slow), 92.0);
    let fine = hills(way * 19.0 + vec2<f32>(slow * 1.7, slow * 1.1), 93.0);
    var beam = smoothstep(0.44, 0.74, broad * 0.5 + narrow * 0.5);
    beam = beam * (0.4 + 0.95 * fine) + 0.16 * smoothstep(0.45, 0.9, narrow);
    let haze = cloudy(vec2<f32>(p.x * 3.4 - t * 0.1, p.y * 3.4 + t * 0.07), 94.0);
    let fall = exp(-r * 2.0);

    let o = bright_texel() * 1.5;
    let through = (streak_at(uv + vec2<f32>(o.x, o.y * 0.4)) + streak_at(uv + vec2<f32>(-o.x, -o.y * 0.4))
        + streak_at(uv + vec2<f32>(o.x * 0.4, -o.y)) + streak_at(uv + vec2<f32>(-o.x * 0.4, o.y))) * 0.25;
    let open = 0.14 + 0.95 * through.a * through.a;
    // A dark part of the picture stands before the light.
    let level = to_display(vec3<f32>(clamp(luma(base.rgb), 0.0, 1.0))).x;
    let behind = 0.22 + 0.78 * smoothstep(0.3, 0.95, level);

    let shine = (beam * (0.35 + 1.05 * haze) * 1.5 * fall * smoothstep(0.0, 0.16, r) + 0.9 * exp(-r * 7.0) + 0.02 * haze) * open * behind;
    let hot = smoothstep(0.5, 1.7, shine);
    let light = mix(tint, vec3<f32>(1.0), 0.12 + 0.6 * hot) * shine;
    let dim = night(base.rgb, 0.07 + 0.16 * open * fall, tint + vec3<f32>(0.45));
    let c = dim + light * (0.55 + 0.65 * params.amount / 100.0) + mix(vec3<f32>(luma(through.rgb)) * tint, through.rgb, 0.3) * 0.07 * fall;
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
