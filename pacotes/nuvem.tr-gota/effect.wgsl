// After "WaterDrop" by Paweł Płóciennik, from gl-transitions (MIT). See origem.json.
struct Params { center: vec2<f32>, strength: f32, shine: f32 }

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

const K: f32 = 60.0;
const LAMBDA: f32 = 0.10472;

// The water's height a distance `s` inside the spreading front.
fn water(s: f32, t: f32) -> f32 {
    return smoothstep(-0.3 * LAMBDA, 0.6 * LAMBDA, s) * exp(-s / (3.5 * LAMBDA)) * sin(K * s + 30.0 * t);
}

// A drop falls into the picture as into still water: round ripples run out
// from it, glinting on their slopes, the incoming shot inside the first.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let square = vec2<f32>(aspect(), 1.0);
    let q = (uv - params.center) * square;
    let r = length(q);
    let dir = q / max(r, 1e-5);
    let reach = length(max(params.center, 1.0 - params.center) * square);
    let edge = 0.35 * LAMBDA;
    let soft = 0.12 * LAMBDA;
    let e = mix(progress, 1.0 - (1.0 - progress) * (1.0 - progress), 0.4);
    let front = mix(-0.3 * LAMBDA, reach + edge + soft + 0.01, e);
    let s = front - r;
    let rest = 1.0 - smoothstep(0.55, 1.0, progress);
    let calm = rest * rest * smoothstep(0.0, 0.05, progress);

    let d = 0.02 * LAMBDA;
    let r0 = max(r - d, 0.0);
    let slope = calm * (water(front - r - d, progress) - water(front - r0, progress)) / ((r + d - r0) * K);
    let bent = mirrored(uv - dir * slope * params.strength * 0.0006 / square);
    let c = blend(from_at(bent), to_at(bent), smoothstep(edge - soft, edge + soft, s));

    // Light from the upper left on the slopes, shade on the far ones.
    let facing = dot(dir, vec2<f32>(0.6, 0.8)) * slope;
    let shine = params.shine * 0.01;
    let shaded = dim(c, 1.0 - 0.45 * shine * smoothstep(0.1, 0.9, facing));
    let glint = shine * (0.75 * smoothstep(0.15, 0.9, -facing) + 0.18 * max(calm * water(s, progress), 0.0));
    return vec4<f32>(lit(shaded.rgb, vec3<f32>(0.92, 0.97, 1.0) * glint), shaded.a);
}
