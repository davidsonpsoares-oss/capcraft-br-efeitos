// After "LensFlare" by gre, from gl-transitions (MIT). See origem.json.
struct Params { brightness: f32, angle: f32, warmth: f32 }

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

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

const BLOOM_TAPS: i32 = 6;
const GHOSTS: i32 = 6;

// A bright light sweeps across the lens with its long thin streak and a trail
// of coloured ghosts; at its height the incoming shot spreads out from it.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let intensity = params.brightness * 0.01;
    let env = 4.0 * progress * (1.0 - progress);
    let peak = pow(env, 18.0);
    let q = vec2<f32>((uv.x - 0.5) * ratio, 0.5 - uv.y);
    let r = radians(params.angle);
    let dir = vec2<f32>(cos(r), sin(r));
    let normal = vec2<f32>(-dir.y, dir.x);
    let t = progress - 0.5;
    let travel = 0.5 * (abs(dir.x) * ratio + abs(dir.y)) + 0.3;
    let src = dir * travel * 2.0 * t * (0.55 + 1.8 * t * t) + normal * 0.16;
    let d = q - src;
    let dist = length(d);
    let tint = mix(vec3<f32>(0.3, 0.55, 1.0), vec3<f32>(1.0, 0.62, 0.28), params.warmth * 0.01);

    let cut = 0.08;
    let soft = 0.3;
    let s = smoothstep(0.0, 1.0, (progress - 0.5 + cut) / (2.0 * cut));
    let front = s * (0.5 * length(vec2<f32>(ratio, 1.0)) + length(src) + 2.0 * soft);
    let m = 1.0 - smoothstep(front - soft, front, dist);
    var base = from_at(uv);
    if (m > 0.0) { base = blend(base, to_at(uv), m); }

    // The streak, thin and wide, and the core it runs through.
    let ax = abs(d.x);
    let ay = abs(d.y);
    let thin = exp(-ay * 140.0 - ax * 0.7);
    let wide = exp(-ay * 30.0 - ax * 1.6);
    let streak = (thin * mix(vec3<f32>(1.0), tint, smoothstep(0.0, 0.3, ax)) + 0.5 * wide * tint) * 3.0;
    // Six fine rays turn slowly about the core.
    let turn = atan2(d.y, d.x) * 3.0 + progress * 2.0;
    let rays = pow(abs(cos(turn)), 40.0) * exp(-dist * 9.0);
    let core = vec3<f32>(1.0, 0.97, 0.92) * exp(-dist * dist * 600.0) * 3.0
        + mix(vec3<f32>(1.0), tint, 0.5) * (exp(-dist * 7.0) * 0.6 + rays * 0.7);

    var ghosts = vec3<f32>(0.0);
    for (var i = 0; i < GHOSTS; i++) {
        let k = f32(i);
        let at = src * (0.45 - 0.42 * k - 0.08 * sin(k * 2.3));
        let size = 0.025 + 0.06 * fract(k * 0.618 + 0.2);
        let g = length(q - at) / size;
        let disc = (1.0 - smoothstep(0.8, 1.0, g)) * (0.35 + 0.65 * smoothstep(0.4, 0.95, g));
        var hue = mix(tint, vec3<f32>(1.0, 0.65, 0.35), fract(k * 0.53));
        hue = mix(hue, vec3<f32>(0.5, 1.0, 0.6), step(4.5, k) * 0.6);
        ghosts += disc * hue * 0.7;
    }

    var bloom = vec3<f32>(0.0);
    if (peak > 1e-3) {
        for (var i = 0; i < BLOOM_TAPS; i++) {
            let k = f32(i);
            let a = k * 2.39996;
            let o = vec2<f32>(cos(a) / ratio, sin(a)) * 0.05 * sqrt((k + 0.5) / f32(BLOOM_TAPS));
            let at = mirrored(uv + o);
            var c = vec3<f32>(0.0);
            if (m > 0.5) { c = to_at(at).rgb; } else { c = from_at(at).rgb; }
            bloom += min(max(c, vec3<f32>(0.0)), vec3<f32>(1.0)) * smoothstep(0.25, 0.9, luma(c));
        }
        bloom /= f32(BLOOM_TAPS);
    }
    let glare = mix(vec3<f32>(1.0), tint, 0.5) * peak * (0.35 + 2.0 * exp(-dist * 3.0));
    let light = env * (streak + core + ghosts) + bloom * 2.0 * peak + glare;
    return vec4<f32>(lit(base.rgb, 1.0 - exp(-light * intensity)), base.a);
}
