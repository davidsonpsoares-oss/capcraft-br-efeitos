// After "Ripple" by gre, from gl-transitions (MIT). See origem.json.
struct Params { strength: f32, density: f32, split: f32 }

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

const PI: f32 = 3.14159265;

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
}

// Darkened to `s` of its level as the eye reads it: the display encoding's
// 2.4 power, taken straight to the light.
fn dim(c: vec4<f32>, s: f32) -> vec4<f32> {
    return vec4<f32>(c.rgb * pow(max(s, 0.0), 2.4), c.a);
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

// Rings run over the whole picture as one shot dissolves into the other, the
// channels parting a little on them, and the water settles.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let square = vec2<f32>(aspect(), 1.0);
    let q = (uv - 0.5) * square;
    let r = length(q);
    let dir = q / max(r, 1e-5);
    let env = pow(max(sin(PI * progress), 0.0), 1.3);
    let phase = r * params.density - progress * 18.0;
    let ring = sin(phase);
    let push = dir * ring * env * params.strength * 0.0007 * smoothstep(0.0, 0.08, r) / square;
    let part = params.split * 0.006;
    let pr = mirrored(uv + push * (1.0 - part));
    let pg = mirrored(uv + push);
    let pb = mirrored(uv + push * (1.0 + part));
    let m = smoothstep(0.25, 0.75, progress + 0.06 * ring * env);
    let mid = blend(from_at(pg), to_at(pg), m);
    // Where a channel lands on nothing, the picture's own stands in.
    let inner = blend(from_at(pr), to_at(pr), m);
    let outer = blend(from_at(pb), to_at(pb), m);
    let rgb = vec3<f32>(mix(mid.r, inner.r, inner.a), mid.g, mix(mid.b, outer.b, outer.a));
    // The rings' crests catch the light and their hollows lose it.
    let crest = cos(phase) * env * params.strength * 0.01;
    let shaded = dim(vec4<f32>(rgb, mid.a), 1.0 - 0.18 * max(-crest, 0.0));
    return vec4<f32>(lit(shaded.rgb, vec3<f32>(0.16 * sq(max(crest, 0.0)))), mid.a);
}
