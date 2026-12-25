// After "CircleOpen" by gre, from gl-transitions (MIT). See origem.json.
struct Params { center: vec2<f32>, softness: f32, glow: f32 }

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

// A round opening grows from a point onto the incoming shot, which settles
// back as it is uncovered; light runs along the rim.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let square = vec2<f32>(aspect(), 1.0);
    let r = length((uv - params.center) * square);
    let reach = length(max(params.center, 1.0 - params.center) * square);
    let soft = params.softness * 0.004 + 1.5 / frame.size.y;
    let e = progress * progress * (2.2 - 1.2 * progress);
    let d = r - e * (reach + soft + 0.02);
    let m = 1.0 - smoothstep(-soft, 0.0, d);
    let settle = 1.0 - 0.14 * (1.0 - smoothstep(0.0, 1.0, progress));
    let b = to_at((uv - params.center) * settle + params.center);
    // The outgoing shot is drawn in towards the opening and shaded by it.
    let ends = smoothstep(0.0, 0.1, progress) * (1.0 - smoothstep(0.75, 1.0, progress));
    let a = dim(from_at(uv), 1.0 - 0.45 * ends * exp(-max(d, 0.0) * 14.0));
    let c = blend(a, b, m);
    let near = abs(d + 0.5 * soft);
    let light = params.glow * 0.01 * ends * (0.9 * exp(-near / (0.004 + 0.12 * soft)) + 0.4 * exp(-near * 22.0));
    return vec4<f32>(lit(c.rgb, vec3<f32>(1.0, 0.96, 0.9) * light), c.a);
}
