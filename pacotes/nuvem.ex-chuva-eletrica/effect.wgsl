struct Params { amount: f32, bolts: f32, rain: f32, hue: f32 }

// Electric storm. The day goes dark and wet; bolts strike down the frame in
// turn, each with its own crooked path, its forks and its afterglow, lighting
// the clouds and the picture; rain slants through in three depths.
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

/// How far a bolt's path strays sideways at height `y`: broad bends first,
/// then ever smaller kinks.
fn stray(y: f32, seed: f32) -> f32 {
    var sum = 0.0;
    var part = 0.17;
    var q = y * 3.1;
    for (var i = 0; i < 5; i++) {
        let c = floor(q);
        let f = q - c;
        // Straight runs between kinks, as lightning goes.
        sum += (mix(hash(vec2<f32>(c, f32(i)), seed), hash(vec2<f32>(c + 1.0, f32(i)), seed), f) - 0.5) * part;
        part *= 0.52;
        q = q * 2.17 + 3.3;
    }
    return sum;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let a = wide();
    let t = frame.time;
    let base = sample(uv);
    let tint = tinted(params.hue);
    let p = vec2<f32>((uv.x - 0.5) * a, uv.y);

    var bolt = 0.0;
    var glow = 0.0;
    var flash = 0.0;
    let rate = 0.35 + 0.35 * params.bolts / 100.0;
    for (var i = 0; i < 3; i++) {
        let f = f32(i);
        let beat = t * rate + f * 0.37 + 0.14;
        let turn = floor(beat);
        let age = fract(beat) / rate;
        let seed = 401.0 + f * 13.0 + turn * 3.0;
        // A strike, a dip, a second stroke down the same path, and the fade.
        let live = (smoothstep(0.0, 0.03, age) * exp(-age * 5.5) + 0.75 * smoothstep(0.13, 0.16, age) * exp(-max(age - 0.16, 0.0) * 3.8))
            * step(hash(vec2<f32>(turn, f), 399.0), 0.45 + 0.55 * params.bolts / 100.0);
        if (live < 0.004) {
            continue;
        }
        let start = (hash(vec2<f32>(turn, f), 397.0) - 0.5) * a * 0.95;
        let lean = (hash(vec2<f32>(turn, f), 398.0) - 0.5) * 0.35;
        let reach = 0.55 + 0.5 * hash(vec2<f32>(turn, f), 396.0);
        let x = start + lean * p.y + stray(p.y, seed);
        let thin = 0.0034 * (1.0 - 0.6 * p.y / reach);
        let ends = 1.0 - smoothstep(reach - 0.12, reach, p.y);
        let d = abs(p.x - x);
        bolt += exp(-d * d / (thin * thin)) * ends * live * 1.5;
        glow += (0.0042 / (d + 0.006) + 0.35 * exp(-d * 13.0)) * ends * live;
        // Forks: leaving the trunk at a height and straying off to one side.
        for (var j = 0; j < 3; j++) {
            let fj = f32(j);
            let from_y = reach * (0.14 + 0.24 * fj + 0.14 * hash(vec2<f32>(fj, turn), seed + 1.0));
            let down = p.y - from_y;
            let long = 0.16 + 0.2 * hash(vec2<f32>(fj, turn), seed + 2.0);
            if (down > 0.0 && down < long) {
                let side = select(-1.0, 1.0, hash(vec2<f32>(fj, turn), seed + 3.0) > 0.5);
                let bx = start + lean * from_y + stray(from_y, seed) + side * down * (0.5 + 0.5 * hash(vec2<f32>(fj, turn), seed + 4.0)) + (stray(p.y * 1.4, seed + 5.0 + fj) - stray(from_y * 1.4, seed + 5.0 + fj));
                let bd = abs(p.x - bx);
                let left = 1.0 - down / long;
                bolt += exp(-bd * bd / (thin * thin * 0.4)) * left * live;
                glow += 0.0022 / (bd + 0.005) * left * live;
            }
        }
        // One soft swell a strike, never a flicker, for the eyes' sake.
        flash += smoothstep(0.0, 0.06, age) * exp(-age * 4.2) * smoothstep(0.004, 0.02, live) * 0.75 * exp(-abs(p.x - start) * 1.6) * (1.1 - 0.6 * uv.y);
    }

    // Cloud across the top, lit from inside by each strike.
    let cloud = cloudy(vec2<f32>(p.x * 3.0 - t * 0.12, p.y * 4.6), 441.0);
    let roof = (1.0 - smoothstep(0.0, 0.55, uv.y)) * smoothstep(0.3, 0.75, cloud);

    // Rain: three depths of streaks, slanting with the wind.
    var rain = 0.0;
    for (var i = 0; i < 3; i++) {
        let f = f32(i);
        let z = 26.0 + 20.0 * f;
        let g = vec2<f32>((p.x + p.y * 0.16) * z, 0.0);
        let lane = floor(g.x);
        let fall = p.y * (1.5 + 0.7 * f) - t * (3.1 - 0.35 * f) + hash(vec2<f32>(lane, f), 451.0) * 7.0;
        let drop = floor(fall);
        let on = step(hash(vec2<f32>(lane, drop), 452.0 + f), params.rain / 100.0 * 0.62);
        let y = fract(fall);
        let x = abs(fract(g.x) - 0.5);
        rain += on * (1.0 - smoothstep(0.0, 0.16, x)) * smoothstep(0.62, 0.86, y) * (1.0 - smoothstep(0.87, 0.9, y)) * (0.5 - 0.11 * f);
    }

    let hue = mix(tint, vec3<f32>(1.0), 0.2);
    let light = min(flash, 1.0);
    let dark = night(base.rgb, 0.13, vec3<f32>(0.55, 0.85, 1.25));
    var c = dark * (1.0 - 0.45 * roof) + min(base.rgb, vec3<f32>(1.2)) * hue * light * 0.4;
    c += hue * roof * (0.03 + 0.42 * light);
    c += vec3<f32>(0.55, 0.75, 0.95) * rain * (0.32 + 1.1 * light);
    c += mix(tint, vec3<f32>(1.0), 0.1) * glow * 0.8 + vec3<f32>(1.0) * bolt * 1.3;
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
