// After "FilmBurn" by Anastasia Dunbar, from gl-transitions (MIT). See origem.json.
struct Params { heat: f32, blur: f32 }

/// A colour carrying its own cover, to be summed.
fn weighed(c: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(c.rgb * c.a, c.a);
}

/// The mean of `n` colours summed that way.
fn settled(sum: vec4<f32>, n: f32) -> vec4<f32> {
    return vec4<f32>(sum.rgb / max(sum.a, 1e-5), sum.a / n);
}

const PI: f32 = 3.14159265;

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
}

// `above`, `cover` of it there, laid over `below`.
fn over(below: vec4<f32>, above: vec4<f32>, cover: f32) -> vec4<f32> {
    let k = above.a * cover;
    let rest = below.a * (1.0 - k);
    return vec4<f32>((above.rgb * k + below.rgb * rest) / max(k + rest, 1e-5), k + rest);
}

// From one picture to the other, a clear one lending no colour.
fn blend(a: vec4<f32>, b: vec4<f32>, m: f32) -> vec4<f32> {
    let alpha = mix(a.a, b.a, m);
    return vec4<f32>(mix(a.rgb * a.a, b.rgb * b.a, m) / max(alpha, 1e-5), alpha);
}

// Light screened on in the display encoding, up to white and no further; what
// is already brighter than white stays as it was.
fn lit(rgb: vec3<f32>, light: vec3<f32>) -> vec3<f32> {
    let level = to_display(rgb);
    let room_left = 1.0 - clamp(level, vec3<f32>(0.0), vec3<f32>(1.0));
    return from_display(level + clamp(light, vec3<f32>(0.0), vec3<f32>(1.0)) * room_left);
}

const TAPS: i32 = 6;

// A drifting value between the hashes of whole moments: every leak wanders on
// a path of its own.
fn drift(t: f32, seed: f32) -> f32 {
    let i = floor(t);
    let f = t - i;
    return mix(hash(vec2<f32>(i + 1.0, seed), 1.0), hash(vec2<f32>(i + 2.0, seed), 1.0), f * f * (3.0 - 2.0 * f));
}

// Light leaks through the camera's back: red and orange blooms creep in from
// the edges and burn to white over the splice, the picture going soft.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let env = max(sin(PI * progress), 0.0);
    let m = smoothstep(0.4, 0.6, progress);
    let radius = 0.045 * env * env * params.blur * 0.01;
    let gate = (uv - 0.5) * (1.0 - 0.05 * env * drift(progress * 5.0, 9.0)) + 0.5;
    let turn = hash(floor(uv * frame.size), 5.0) * 6.2831853;
    var a = vec4<f32>(0.0);
    var b = vec4<f32>(0.0);
    for (var i = 0; i < TAPS; i++) {
        let k = f32(i);
        let an = k * 2.39996 + turn;
        let q = mirrored(gate + vec2<f32>(cos(an) / ratio, sin(an)) * radius * sqrt((k + 0.5) / f32(TAPS)));
        if (m < 1.0) { a += weighed(from_at(q)); }
        if (m > 0.0) { b += weighed(to_at(q)); }
    }
    let base = blend(settled(a, f32(TAPS)), settled(b, f32(TAPS)), m);

    var heat = 0.0;
    for (var i = 0; i < 5; i++) {
        let k = f32(i);
        let side = step(0.5, fract(k * 0.5));
        let at = vec2<f32>(mix(-0.1, 1.1, side) + (drift(progress * 2.2, k + 1.0) - 0.5) * 1.1, drift(progress * 1.7, k + 11.0) * 1.3 - 0.15);
        let reach = mix(0.22, 0.5, hash(vec2<f32>(k + 1.0, 3.0), 2.0)) * (0.5 + 0.7 * env);
        let d = (uv - at) * vec2<f32>(max(ratio, 0.6), 0.62) / reach;
        heat += exp(-dot(d, d) * 1.6);
    }
    // Slow streaks across the gate break the blooms up.
    heat *= 0.85 + 0.25 * sin(uv.y * 5.0 + progress * 7.0 + 2.0 * sin(uv.x * 3.0 - progress * 4.0));
    let burn = clamp(heat * 0.85 + 0.35 * pow(env, 8.0) - 0.05, 0.0, 2.5) * env * params.heat * 0.0105;
    let ember = clamp(vec3<f32>(burn * 1.8, burn * 1.05 - 0.2, burn * 0.75 - 0.5), vec3<f32>(0.0), vec3<f32>(1.0));
    return vec4<f32>(lit(base.rgb, ember), base.a);
}
