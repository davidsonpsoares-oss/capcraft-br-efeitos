struct Params { amount: f32, size: f32, hue: f32, speed: f32 }

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

// Magic runes. A great wheel of light: two rims, a band of signs of our own
// making between them, an inner ring with four medallions, points of light at
// the quarters, a ribbon winding round it all and sparks rising.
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

/// Distance from `p` to the stroke from `a` to `b`.
fn stroke(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
    let ab = b - a;
    return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

/// A light of width `w` whose heart is `d` away: a hot line and its glow.
fn beam(d: f32, w: f32) -> f32 {
    let x = abs(d) / w;
    return exp(-x * x * 1.6) + 0.2 * exp(-x * 0.42) + 0.05 * exp(-x * 0.12);
}

/// A sign made up from its number: a spine and strokes off it, drawn in a box
/// one high about the middle.
fn sign_at(p: vec2<f32>, n: f32) -> f32 {
    let h = vec2<f32>(n, 7.0);
    let lean = (hash(h, 1.0) - 0.5) * 0.24;
    let top = vec2<f32>(lean, -0.5);
    let foot = vec2<f32>(-lean, 0.5);
    let side = select(-1.0, 1.0, hash(h, 2.0) > 0.5);
    let out = vec2<f32>(side * (0.24 + 0.1 * hash(h, 3.0)), -0.3 + 0.3 * hash(h, 4.0));
    let joint = mix(top, foot, 0.4 + 0.25 * hash(h, 5.0));
    var d = stroke(p, top, foot);
    d = min(d, stroke(p, select(top, mix(top, foot, 0.12), hash(h, 6.0) > 0.5), out));
    d = min(d, stroke(p, out, joint));
    let tail = vec2<f32>(side * select(-0.28, 0.28, hash(h, 7.0) > 0.55), 0.18 + 0.3 * hash(h, 8.0));
    d = min(d, stroke(p, joint, tail));
    if (hash(h, 9.0) > 0.6) {
        d = min(d, stroke(p, tail, foot));
    }
    return d;
}

/// A point of light with four long arms.
fn star(p: vec2<f32>, s: f32) -> f32 {
    let q = abs(p) / s;
    let arms = exp(-q.y * 26.0 - q.x * 3.2) + exp(-q.x * 26.0 - q.y * 3.2);
    return arms * 1.3 + 0.9 * exp(-dot(q, q) * 45.0) + 0.16 * exp(-length(q) * 5.0);
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let a = wide();
    let t = frame.time * (0.2 + 1.6 * params.speed / 100.0);
    let base = sample(uv);
    let tint = tinted(params.hue);
    let big = min(a, 0.95) * (0.26 + 0.34 * params.size / 100.0);
    let p = (uv - vec2<f32>(0.5, 0.43)) * vec2<f32>(a, 1.0) / big;
    let r = length(p);
    let turn = atan2(p.y, p.x);
    let w = max(0.0052, 1.1 / (frame.size.y * big));

    var l = 0.0;
    if (r < 1.7) {
        // The rims and the inner rings.
        l += beam(r - 1.0, w * 1.3) + 0.75 * beam(r - 0.955, w * 0.8) + 0.7 * beam(r - 0.775, w * 0.8) + 0.5 * beam(r - 0.755, w * 0.5);
        l += 0.6 * beam(r - 0.42, w * 0.8);

        // The band of signs, each lighting up in its turn.
        let n = 26.0;
        let round_at = turn / 6.2831853 + t * 0.022;
        let cell = floor(round_at * n);
        let id = cell - floor(cell / n) * n;
        let along = (fract(round_at * n) - 0.5) * 6.2831853 / n * 0.865;
        let s = vec2<f32>(along, 0.865 - r) / 0.1;
        let wave = 0.5 + 0.5 * sin(id / n * 12.5663706 - t * 1.6);
        l += beam(sign_at(s, id + 3.0) * 0.1, w * 1.15) * (0.4 + 1.0 * wave * wave) * (1.0 - smoothstep(0.07, 0.1, abs(r - 0.865)));

        // Ticks counting round the other way.
        let tick_at = turn / 6.2831853 * 72.0 - t * 0.9;
        let tick = abs(fract(tick_at) - 0.5) * 6.2831853 / 72.0 * r;
        let long = select(0.018, 0.04, abs(fract(floor(tick_at) / 6.0)) < 0.1);
        l += 0.45 * exp(-sq(tick / (w * 0.8))) * (1.0 - smoothstep(0.0, w, abs(r - 0.735 + long * 0.5) - long * 0.5));

        // Two squares turning through each other between the rings.
        let q1 = abs(spin(p, t * 0.12));
        let q2 = abs(spin(p, 0.785398 - t * 0.12));
        l += 0.38 * beam(max(q1.x, q1.y) - 0.515, w * 0.7) * (1.0 - smoothstep(0.7, 0.74, r));
        l += 0.38 * beam(max(q2.x, q2.y) - 0.515, w * 0.7) * (1.0 - smoothstep(0.7, 0.74, r));

        // Four medallions on the inner ring: moon, sun, whorl and gem.
        let m = spin(p, -t * 0.05);
        let quarter = floor(atan2(m.y, m.x) / 1.5707963);
        let mp = spin(spin(m, -(quarter + 0.5) * 1.5707963) - vec2<f32>(0.6, 0.0), (quarter + 0.5) * 1.5707963 + t * 0.05);
        let mr = length(mp);
        let hollow = smoothstep(0.105, 0.125, mr);
        l *= 0.12 + 0.88 * hollow;
        l += 0.9 * beam(mr - 0.118, w * 0.8);
        let which = quarter - floor(quarter / 4.0) * 4.0;
        let ma = atan2(mp.y, mp.x);
        var sd = 0.0;
        if (which < 0.5) {
            sd = max(mr - 0.066, 0.056 - length(mp - vec2<f32>(0.028, -0.006)));
        } else if (which < 1.5) {
            let ray = abs(fract(ma / 6.2831853 * 8.0) - 0.5) * 2.0;
            sd = min(abs(mr - 0.034) - 0.006, max(mr - 0.084 + 0.03 * ray, 0.046 - mr) + max(0.35 - ray, 0.0) * -0.004 + max(0.72 - ray, 0.0) * 0.04);
        } else if (which < 2.5) {
            sd = abs(fract((ma + 9.0 * log(mr * 12.0 + 0.4)) / 6.2831853 * 3.0) - 0.5) * mr * 1.5 - 0.012;
            sd = max(sd, mr - 0.078);
        } else {
            let g = abs(mp);
            sd = min(abs(g.x * 0.86 + g.y * 0.5 - 0.04) - 0.006, g.x * 0.86 + g.y * 0.5 - 0.01);
        }
        l += 1.1 * (1.0 - smoothstep(0.0, w * 1.3, sd)) + 0.2 * exp(-max(sd, 0.0) / w * 0.4);

        // Points of light at the quarters of the rim.
        let throb = 0.85 + 0.15 * sin(t * 2.3);
        l += (star(p - vec2<f32>(0.0, -1.0), 0.34) + star(p - vec2<f32>(0.0, 1.0), 0.34) + star(p - vec2<f32>(1.0, 0.0), 0.34) + star(p - vec2<f32>(-1.0, 0.0), 0.34)) * throb;

        // A ribbon winding round, brightest at its head.
        let o = spin(p, 0.36);
        let rib = vec2<f32>(o.x, (o.y - 0.12) / 0.3);
        let head = fract(atan2(rib.y, rib.x) / 6.2831853 - t * 0.13);
        let weave = 0.02 * sin(head * 25.0) * (1.0 - head);
        l += (beam((length(rib) - 1.12 - weave) * 0.42, w * 1.6) + 0.5 * beam((length(rib) - 1.17 + weave * 1.6) * 0.42, w)) * pow(head, 3.0) * 0.9;
    }

    // Sparks rising in three depths.
    var sparks = 0.0;
    for (var i = 0; i < 3; i++) {
        let z = 7.0 + 5.0 * f32(i);
        let s = vec2<f32>((uv.x - 0.5) * a, uv.y + t * (0.075 - 0.015 * f32(i))) * z;
        let c = floor(s);
        let at = fract(s) - vec2<f32>(0.2 + 0.6 * hash(c, 121.0 + f32(i)), 0.2 + 0.6 * hash(c, 131.0 + f32(i)));
        let on = step(0.55, hash(c, 141.0 + f32(i))) * (0.5 + 0.5 * sin(t * 3.0 + 40.0 * hash(c, 151.0)));
        sparks += on * (exp(-dot(at, at) * 900.0) + 0.12 * exp(-length(at) * 14.0));
    }
    // Mist lit by the wheel.
    let mist = cloudy(vec2<f32>(p.x * 1.6 + t * 0.1, p.y * 1.6 + t * 0.2), 161.0);
    let aura = exp(-abs(r - 0.9) * 3.0) * smoothstep(0.35, 0.8, mist);

    let hot = smoothstep(0.6, 1.6, l);
    let shine = mix(tint, vec3<f32>(1.0), 0.08 + 0.72 * hot) * l * 1.25 + mix(tint, vec3<f32>(1.0), 0.3) * sparks + tint * aura * 0.16;
    let dark = night(base.rgb, 0.11, tint * 1.2 + vec3<f32>(0.25));
    // The wheel lights the picture it hangs before.
    let c = dark + min(base.rgb, vec3<f32>(1.0)) * tint * (0.12 * exp(-abs(r - 0.88) * 4.5)) + shine * (0.5 + 0.6 * params.amount / 100.0);
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
