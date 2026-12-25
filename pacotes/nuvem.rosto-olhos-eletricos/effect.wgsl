// eye_a, eye_b: each eye's place (xy, uv), half width in heights (z), presence (w).
// face: the face's up on screen (xy), its drift in spans a second (zw).
// mouth: its middle (xy, uv), half width in heights (z), opening in widths (w).
// pose: turn aside in radians (x), the eyes' span in heights (y), presence (z).
struct Params { eye_a: vec4<f32>, eye_b: vec4<f32>, face: vec4<f32>, mouth: vec4<f32>, pose: vec4<f32>, amount: f32, size: f32, hue: f32 }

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

/// `uv` seen from `from`, along the face's right and up, in the eyes' spans.
fn seen_from(uv: vec2<f32>, origin: vec2<f32>) -> vec2<f32> {
    let d = (uv - origin) * vec2<f32>(aspect(), 1.0) / max(params.pose.y, 1e-5);
    let up = params.face.xy;
    return vec2<f32>(dot(d, vec2<f32>(-up.y, up.x)), dot(d, up));
}

/// The way back: where on the picture the point `at` seen from `from` is.
fn put_back(at: vec2<f32>, origin: vec2<f32>) -> vec2<f32> {
    let up = params.face.xy;
    let d = vec2<f32>(-up.y, up.x) * at.x + up * at.y;
    return origin + d * params.pose.y / vec2<f32>(aspect(), 1.0);
}

/// Halfway between the eyes.
fn between() -> vec2<f32> {
    return (params.eye_a.xy + params.eye_b.xy) * 0.5;
}

/// `light` added over `c`, seen where a cut-out picture is not, hiding
/// `hides` of what is behind it.
fn lit(c: vec4<f32>, light: vec3<f32>, hides: f32) -> vec4<f32> {
    let shine = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    let alpha = max(c.a, max(hides, shine * (1.0 - c.a)));
    let sum = c.rgb * c.a * (1.0 - hides) + light;
    return vec4<f32>(sum / max(alpha, 1e-4), alpha);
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
    var glow = 0.0;
    var white = 0.0;
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let unit = params.pose.y * 0.17 * params.size / 100.0;
        var at = seen_from(uv, eye.xy) * params.pose.y / max(unit, 1e-5);
        at.x *= select(1.0, -1.0, i == 0);
        if (dot(at, at) > 150.0) { continue; }
        for (var n = 0; n < 5; n++) {
            let angle = (f32(n) - 2.0) * 0.42 + 0.12 + (drifted(vec2<f32>(frame.time * 1.7, f32(n) * 3.0), 40u + u32(i)) - 0.5) * 0.5;
            let reach = 11.5 - abs(f32(n) - 2.0) * 2.4;
            glow += bolt(at, angle, reach, u32(n) * 7u + u32(i) * 50u + 3u) * eye.w;
        }
        let flick = 0.9 + 0.15 * drifted(vec2<f32>(frame.time * 6.0, f32(i) * 5.0), 9u);
        let iris = dot(at / vec2<f32>(1.0, 0.45), at / vec2<f32>(1.0, 0.45));
        white += exp(-iris * 1.4) * flick * eye.w;
        let star = 0.05 / (abs(at.y) + 0.05) * max(1.0 - abs(at.x) / 4.0, 0.0);
        glow += (star * star * 0.8 + 0.5 * exp(-dot(at, at) / 5.0) * flick) * eye.w;
    }
    let k = params.amount / 100.0;
    let colour = hued(params.hue);
    let core = clamp(glow - 0.55, 0.0, 1.6);
    let light = colour * min(glow, 3.0) * 1.15 + mix(colour, vec3<f32>(1.0), 0.7) * (core + white * 2.2);
    return lit(c, light * k, clamp(white, 0.0, 1.0) * min(k * 1.1, 1.0));
}
