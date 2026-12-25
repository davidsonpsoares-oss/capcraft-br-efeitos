// After "GlitchMemories" by Gunnar Roth, from gl-transitions (MIT). See origem.json.
struct Params { amount: f32, echo: f32 }

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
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

// The whole picture jumps about, each channel lagging by its own measure, as
// if the memory of one shot were breaking up into the next. The jolts start
// at once and calm down on the incoming shot.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let env = smoothstep(0.0, 0.18, progress) * pow(1.0 - progress, 1.1) * 1.45;
    let tick = floor(progress * 16.0) + 1.0;
    let calm = 1.0 - 0.7 * fract(progress * 16.0);
    let jump = (vec2<f32>(hash(vec2<f32>(tick, 1.0), 1.0), hash(vec2<f32>(tick, 2.0), 2.0)) - 0.5) * vec2<f32>(0.34, 0.16);
    let zoom = 1.0 - 0.14 * env * hash(vec2<f32>(tick, 3.0), 3.0) * params.amount * 0.01;
    let d = jump * env * calm * params.amount * 0.01;
    let base = (uv - 0.5) * zoom + 0.5;
    let red = mirrored(base + d * 0.25);
    let green = mirrored(base + d * 0.6);
    let blue = mirrored(base + d * 1.15);
    let m = smoothstep(0.2, 0.75, progress);
    let ag = from_at(green);
    let bg = to_at(green);
    let mid = blend(ag, bg, m);
    // Where a channel lands on nothing, the picture's own stands in.
    let far = blend(from_at(red), to_at(red), m);
    let close = blend(from_at(blue), to_at(blue), m);
    let c = vec3<f32>(mix(mid.r, far.r, far.a), mid.g, mix(mid.b, close.b, close.a));
    // The other shot haunts it, lighter, in the opposite direction.
    let ghost_at = mirrored(base - d * 1.6);
    let gone = from_at(ghost_at);
    let next = to_at(ghost_at);
    let ghost = max(gone.rgb * gone.a * m + next.rgb * next.a * (1.0 - m), vec3<f32>(0.0));
    let echo = clamp(to_display(ghost), vec3<f32>(0.0), vec3<f32>(1.0)) * params.echo * 0.006 * env;
    return vec4<f32>(lit(c, echo), mid.a);
}
