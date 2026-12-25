struct Params { amount: f32, waves: f32, bubbles: f32 }

// Underwater. The picture sways as light bends through waves overhead, a net
// of bright lines dances on it, shafts slant down from the surface, colour
// drains to blue with depth, and bubbles wobble up, each a small lens.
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

/// The net of light a rippled surface throws: bright where two foldings of
/// smooth noise both cross their middles.
fn net(p: vec2<f32>, t: f32) -> f32 {
    let sway = vec2<f32>(hills(p * 0.9 + vec2<f32>(t * 0.5, 0.0), 201.0), hills(p * 0.9 + vec2<f32>(3.0, -t * 0.45), 202.0));
    let q = p + sway * 1.3;
    let one = 1.0 - abs(2.0 * hills(q * 1.7 + vec2<f32>(t * 0.35, t * 0.2), 203.0) - 1.0);
    let two = 1.0 - abs(2.0 * hills(spin(q, 1.1) * 2.1 - vec2<f32>(t * 0.3, t * 0.25), 204.0) - 1.0);
    return pow(one, 7.0) + pow(two, 7.0) + 2.4 * pow(one * two, 5.0);
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let a = wide();
    let t = frame.time;
    let p = vec2<f32>((uv.x - 0.5) * a, uv.y);
    let base = sample(uv);
    let force = params.waves / 100.0;

    var push = vec2<f32>(
        sin(p.y * 9.0 + t * 1.5) * 0.5 + sin(p.y * 21.0 - t * 2.1 + p.x * 8.0) * 0.22,
        cos(p.x * 11.0 + t * 1.2) * 0.35 + sin(p.x * 23.0 + p.y * 10.0 + t * 1.9) * 0.18) * 0.012 * force;

    // Bubbles in three depths: a shape, a lens and a glint each.
    var rim = 0.0;
    var glint = 0.0;
    for (var i = 0; i < 3; i++) {
        let f = f32(i);
        let z = 3.4 + 2.3 * f;
        let rise = t * (0.16 + 0.03 * f);
        let lane = floor(p.x * z);
        let g = vec2<f32>(p.x * z, (p.y + rise) * z + hash(vec2<f32>(lane, f), 211.0) * 9.0);
        let id = floor(g);
        let seed = 212.0 + f * 5.0;
        if (hash(id, seed) < params.bubbles / 100.0 * 0.75) {
            let size = 0.07 + 0.17 * hash(id, seed + 1.0) * hash(id, seed + 2.0);
            let wob = sin(t * 2.6 + hash(id, seed + 3.0) * 6.28) * 0.09;
            let q = (fract(g) - vec2<f32>(0.35 + 0.3 * hash(id, seed + 4.0) + wob, 0.5)) / size;
            let r = length(q * vec2<f32>(1.0, 1.07));
            let soft = 1.6 / (frame.size.y * size) * z;
            let inside = clamp(0.5 - (r - 1.0) / soft, 0.0, 1.0);
            push += q * size / z * 0.9 * inside * r * r;
            rim += inside * (0.05 + 0.75 * pow(clamp(r, 0.0, 1.0), 7.0) * (0.55 - 0.45 * q.y));
            glint += inside * ((1.0 - smoothstep(0.1, 0.24, length(q - vec2<f32>(-0.38, -0.42)))) + 0.45 * (1.0 - smoothstep(0.05, 0.16, length(q - vec2<f32>(0.42, 0.45)))));
        }
    }

    let at = uv + push / vec2<f32>(a, 1.0);
    let part = push * 0.16 / vec2<f32>(a, 1.0) + vec2<f32>(0.0012 * force, 0.0);
    let pic = vec3<f32>(sample(at + part).r, sample(at).g, sample(at - part).b);

    let depth = smoothstep(-0.1, 1.1, uv.y);
    let light = net(p * 4.6 + push * 30.0, t) * (0.9 - 0.45 * depth);
    // Red dies first in water, then green.
    let water = mix(vec3<f32>(0.3, 0.82, 0.92), vec3<f32>(0.05, 0.4, 0.62), depth);
    var c = night(pic, 0.62, vec3<f32>(1.0)) * water * (0.62 + 1.5 * light);
    c += vec3<f32>(0.0, 0.055, 0.095) * (1.25 - 0.75 * depth);

    // Shafts fanning from a bright place above the frame.
    let s = p - vec2<f32>(-0.12, -0.55);
    let way = s / length(s);
    let fan = hills(vec2<f32>(way.x * 15.0 + t * 0.16, t * 0.12), 221.0) * 0.6 + hills(vec2<f32>(way.x * 38.0 - t * 0.22, t * 0.2), 222.0) * 0.4;
    let shaft = smoothstep(0.42, 0.85, fan) * exp(-uv.y * 1.7);
    c += vec3<f32>(0.25, 0.85, 0.95) * shaft * 0.42 + vec3<f32>(0.4, 0.9, 1.0) * exp(-uv.y * 9.0) * 0.16;

    // Motes adrift.
    let g = (p + vec2<f32>(sin(t * 0.3) * 0.05, t * 0.012)) * 15.0;
    let mote = fract(g) - vec2<f32>(0.2 + 0.6 * hash(floor(g), 231.0), 0.2 + 0.6 * hash(floor(g), 232.0));
    c += vec3<f32>(0.35, 0.8, 0.9) * exp(-dot(mote, mote) * 700.0) * 0.4 * step(0.7, hash(floor(g), 233.0));

    c += vec3<f32>(0.5, 0.95, 1.0) * rim * 0.42 + vec3<f32>(1.0) * glint * 0.85;
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
