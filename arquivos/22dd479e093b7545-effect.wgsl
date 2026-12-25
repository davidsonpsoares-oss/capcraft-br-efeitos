// After "HeartWipe" by gre, from gl-transitions (MIT). See origem.json.
struct Params { pulse: f32, glow: f32, softness: f32 }

const PI: f32 = 3.14159265;

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// Darkened to `s` of its level as the eye reads it: the display encoding's
// 2.4 power, taken straight to the light.
fn dim(c: vec4<f32>, s: f32) -> vec4<f32> {
    return vec4<f32>(c.rgb * pow(max(s, 0.0), 2.4), c.a);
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

const MIDDLE: vec2<f32> = vec2<f32>(0.0, 0.55);
const LOBE: vec2<f32> = vec2<f32>(0.25, 0.75);
const LOBE_R: f32 = 0.35355339;

// A heart with its tip at the origin and its notch at (0, 1): a square stood
// on its corner and a disc on each of its upper sides.
fn heart(q: vec2<f32>) -> f32 {
    let p = vec2<f32>(abs(q.x), q.y);
    if (p.x + p.y > 1.0) { return length(p - LOBE) - LOBE_R; }
    let notch = p - vec2<f32>(0.0, 1.0);
    let side = p - 0.5 * max(p.x + p.y, 0.0);
    return sqrt(min(dot(notch, notch), dot(side, side))) * sign(p.x - p.y);
}

// The size of the smallest heart about `MIDDLE` that reaches `p`: along a ray
// the farther of its ways out of the disc and out of the square.
fn heart_reach(p: vec2<f32>) -> f32 {
    let l = max(length(p), 1e-6);
    let d = vec2<f32>(abs(p.x), p.y) / l;
    let m = MIDDLE - LOBE;
    let b = dot(m, d);
    let disc = -b + sqrt(max(b * b - dot(m, m) + LOBE_R * LOBE_R, 0.0));
    let side = select(1e6, MIDDLE.y / max(d.x - d.y, 1e-6), d.x > d.y);
    let top = select(1e6, (1.0 - MIDDLE.y) / max(d.x + d.y, 1e-6), d.x + d.y > 0.0);
    return l / max(disc, min(side, top));
}

// A heart grows from the middle with two beats, the incoming shot in it and a
// rosy light round it.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let q = vec2<f32>((uv.x - 0.5) * ratio, 0.5 - uv.y);
    let sm = params.softness * 0.0006 + 1.2 / frame.size.y;
    let full = max(max(heart_reach(vec2<f32>(0.5 * ratio, 0.5)), heart_reach(vec2<f32>(0.5 * ratio, -0.5))), heart_reach(vec2<f32>(0.0, 0.5))) + 4.0 * sm;
    let env = sin(PI * progress);
    let beat = sin(4.0 * PI * progress) * env * env;
    let grown = progress * progress * (2.0 - progress) + 0.0011 * params.pulse * beat;
    let s = full * clamp(grown, 1e-4, 1.0);
    let d = s * heart(q / s + MIDDLE);
    let m = smoothstep(0.0, sm, -d);
    let ends = min(1.0, 4.0 * env);
    // Inside, the incoming shot beats along a little.
    let zoom = 1.0 - 0.06 * env - 0.05 * params.pulse * 0.01 * beat;
    let b = to_at((uv - 0.5) * zoom + 0.5);
    let a = dim(from_at(uv), 1.0 - 0.3 * ends * exp(-max(d, 0.0) * 9.0));
    let c = blend(a, b, m);
    let halo = params.glow * 0.01 * ends * (exp(-abs(d) * 160.0) + 0.55 * exp(-max(d, 0.0) * 18.0) * (1.0 - m));
    let rosy = mix(vec3<f32>(1.0, 0.32, 0.5), vec3<f32>(1.0, 0.9, 0.93), exp(-abs(d) * 90.0));
    return vec4<f32>(lit(c.rgb, rosy * min(halo, 1.0)), c.a);
}
