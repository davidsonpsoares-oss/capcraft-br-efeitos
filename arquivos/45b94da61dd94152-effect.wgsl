// hand_a, hand_b: each palm (xy, uv), the hand's size in heights (z), presence (w).
// up: from the hips to the head on screen.
struct Params { hand_a: vec4<f32>, hand_b: vec4<f32>, up: vec2<f32>, amount: f32, size: f32, hue: f32 }

/// A number for a lattice point, 0..1, the same on every GPU.
fn chance(p: vec2<i32>, salt: u32) -> f32 {
    var n = bitcast<u32>(p.x) * 0x9E3779B1u ^ bitcast<u32>(p.y) * 0x85EBCA77u ^ salt * 0xC2B2AE3Du;
    n = (n ^ (n >> 15u)) * 0x2C1B3C6Du;
    n = (n ^ (n >> 12u)) * 0x297A2D39u;
    return f32((n ^ (n >> 15u)) >> 8u) / 16777216.0;
}

/// Smooth noise, 0..1.
fn drifted(p: vec2<f32>, salt: u32) -> f32 {
    let c = floor(p);
    let f = p - c;
    let s = f * f * (3.0 - 2.0 * f);
    let i = vec2<i32>(c);
    return mix(
        mix(chance(i, salt), chance(i + vec2<i32>(1, 0), salt), s.x),
        mix(chance(i + vec2<i32>(0, 1), salt), chance(i + vec2<i32>(1, 1), salt), s.x),
        s.y,
    );
}

/// Light of hue `degrees`, its strongest channel one.
fn hued(degrees: f32) -> vec3<f32> {
    let h = fract(degrees / 360.0) * 6.0;
    let c = clamp(vec3<f32>(abs(h - 3.0) - 1.0, 2.0 - abs(h - 2.0), 2.0 - abs(h - 4.0)), vec3<f32>(0.0), vec3<f32>(1.0));
    return c * c;
}

fn aspect() -> f32 {
    return frame.size.x / max(frame.size.y, 1.0);
}

/// `light` added over `c`, seen where a cut-out picture is not, hiding
/// `hides` of what is behind it.
fn lit(c: vec4<f32>, light: vec3<f32>, hides: f32) -> vec4<f32> {
    let shine = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    let alpha = max(c.a, max(hides, shine * (1.0 - c.a)));
    let sum = c.rgb * c.a * (1.0 - hides) + light;
    return vec4<f32>(sum / max(alpha, 1e-4), alpha);
}

/// `uv` seen from `hand`, along the body's right and up, `unit` heights to one.
fn seen_from(uv: vec2<f32>, hand: vec4<f32>, unit: f32) -> vec2<f32> {
    let d = (uv - hand.xy) * vec2<f32>(aspect(), 1.0) / max(unit, 1e-5);
    // the way up on screen, half way to the body's own when it leans
    let up = normalize(params.up * 0.5 + vec2<f32>(0.0, -1.0) + vec2<f32>(1e-4, 0.0));
    return vec2<f32>(dot(d, vec2<f32>(-up.y, up.x)), dot(d, up));
}

/// A lot drawn at every beat, `over` of the way to the next one's.
fn between_beats(beat: f32, over: f32, row: i32, salt: u32) -> f32 {
    let i = i32(beat);
    return mix(chance(vec2<i32>(i, row), salt), chance(vec2<i32>(i + 1, row), salt), over);
}

/// The light of one bolt leaving the origin towards `way`, at `at`.
fn bolt(at: vec2<f32>, angle: f32, reach: f32, salt: u32) -> f32 {
    let way = vec2<f32>(cos(angle), sin(angle));
    let along = dot(at, way);
    if (along < -0.2 || along > reach) { return 0.0; }
    // it finds another path six times a second, and slides over to it
    let clock = frame.time * 6.0 + f32(salt) * 0.37;
    let beat = floor(clock);
    let over = smoothstep(0.35, 1.0, clock - beat);
    let seed = beat + over;
    let far = along / reach;
    let bend = (drifted(vec2<f32>(along * 0.9, seed), salt) - 0.5) * 2.2
        + (drifted(vec2<f32>(along * 2.7, seed), salt + 1u) - 0.5) * 1.0
        + (drifted(vec2<f32>(along * 7.0, seed), salt + 2u) - 0.5) * 0.4;
    let off = abs(dot(at, vec2<f32>(-way.y, way.x)) - bend * smoothstep(0.0, 1.6, along));
    // a twig off it
    let part = 0.3 + 0.4 * between_beats(beat, over, 3, salt);
    let lean = 2.0 * smoothstep(0.4, 0.6, between_beats(beat, over, 4, salt)) - 1.0;
    let twig = abs(off - lean * max(far - part, 0.0) * reach * 0.55 - bend * 0.12);
    let thin = 0.05 * (1.0 - far * 0.75);
    let line = thin / (off + thin * 0.55) + select(0.0, 0.55 * thin / (twig + thin * 0.6), far > part);
    let alive = 0.75 + 0.25 * between_beats(beat, over, 5, salt);
    return line * line * (1.0 - smoothstep(0.55, 1.0, far)) * alive;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    var glow = 0.0;
    for (var i = 0; i < 2; i++) {
        let hand = select(params.hand_b, params.hand_a, i == 0);
        if (hand.w <= 0.0) { continue; }
        let unit = max(hand.z, 0.012) * 0.74 * params.size / 100.0;
        let at = seen_from(uv, hand, unit);
        if (dot(at, at) > 90.0) { continue; }
        for (var n = 0; n < 7; n++) {
            let f = f32(n);
            // most go up, some wrap the hand
            let swing = (drifted(vec2<f32>(frame.time * 1.6, f * 3.0), 40u + u32(i)) - 0.5) * 0.9;
            let angle = 1.5708 + (f - 3.0) * 0.72 + swing;
            let reach = 6.4 - abs(f - 3.0) * 1.2;
            glow += bolt(at, angle, reach, u32(n) * 7u + u32(i) * 60u + 3u) * hand.w;
        }
        let flick = 0.85 + 0.2 * drifted(vec2<f32>(frame.time * 6.0, f32(i) * 5.0), 9u);
        glow += (exp(-dot(at, at) / 2.4) * 0.55 + exp(-dot(at, at) / 14.0) * 0.22) * flick * hand.w;
    }
    let colour = hued(params.hue);
    let core = clamp(glow - 0.5, 0.0, 1.8);
    let light = colour * min(glow, 3.0) * 1.7 + mix(colour, vec3<f32>(1.0), 0.75) * core * 1.4;
    return lit(c, light * k, clamp(core * 0.6, 0.0, 0.7) * k);
}
