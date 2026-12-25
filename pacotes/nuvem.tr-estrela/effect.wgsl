// After "StarWipe" by Ben Lucas, from gl-transitions (MIT). See origem.json.
struct Params { spin: f32, border: f32, glow: f32 }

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

// The size of the five-pointed star about the middle whose edge runs through
// `p`, one point up: a tenth of the turn, folded, has one straight side.
fn star_size(p: vec2<f32>, turn: f32) -> f32 {
    let tenth = PI / 5.0;
    let a = atan2(p.x, p.y) + turn;
    let folded = abs(a - 2.0 * tenth * round(a / (2.0 * tenth)));
    let inner = 0.5 * vec2<f32>(cos(tenth), sin(tenth));
    let n = vec2<f32>(inner.y, 1.0 - inner.x);
    return length(p) * dot(vec2<f32>(cos(folded), sin(folded)), n) / n.x;
}

// A spinning star with a bright border grows until the incoming shot in it
// fills the frame.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let q = vec2<f32>((uv.x - 0.5) * ratio, 0.5 - uv.y);
    let turn = radians(params.spin) * (1.0 - smoothstep(0.0, 1.0, progress));
    let border = params.border * 0.001 * smoothstep(0.0, 0.12, progress);
    let full = 0.5 * length(vec2<f32>(ratio, 1.0)) * 2.05 + 0.05;
    let e = progress * progress * (1.6 - 0.6 * progress);
    let slope = 0.4422;
    // Distances square to the star's sides, not along its rays.
    let d = (star_size(q, turn) - full * e) * slope;
    let aa = 1.0 / frame.size.y;
    let ends = smoothstep(0.0, 0.1, progress) * (1.0 - smoothstep(0.8, 1.0, progress));
    let shade = 0.4 * ends * exp(-max(max(d - border, length(q) - full * e), 0.0) * 16.0);
    let settle = 1.0 - 0.1 * (1.0 - smoothstep(0.0, 1.0, progress));
    var c = blend(dim(from_at(uv), 1.0 - shade), to_at((uv - 0.5) * settle + 0.5), 1.0 - smoothstep(-aa, aa, d));
    let line = smoothstep(-aa, aa, d) * (1.0 - smoothstep(-aa, aa, d - border));
    c = vec4<f32>(mix(c.rgb, from_display(vec3<f32>(1.0, 0.97, 0.88)), line), c.a);
    let halo = params.glow * 0.01 * ends * 0.7 * exp(-abs(d - 0.5 * border) * 26.0);
    return vec4<f32>(lit(c.rgb, vec3<f32>(1.0, 0.8, 0.4) * halo), c.a);
}
