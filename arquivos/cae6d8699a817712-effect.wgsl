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

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    // the top of the head swells, as the head such eyes are in
    let grow = 0.34 * params.pose.z * min(params.amount / 80.0, 1.0);
    let at = seen_from(uv, between());
    let from_top = at - vec2<f32>(-sin(params.pose.x) * 0.4, 0.42);
    let r = length(from_top / vec2<f32>(1.0, 0.95));
    let pull = 1.0 - smoothstep(0.35, 2.1, r);
    let read = put_back(at - from_top * grow * pull, between());
    let c = sample(read);
    var light = vec3<f32>(0.0);
    var hides = 0.0;
    let colour = hued(params.hue);
    let blink = frame.time * 0.31;
    let shut = 1.0 - 0.94 * smoothstep(0.955, 0.975, fract(blink)) * (1.0 - smoothstep(0.98, 1.0, fract(blink)));
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let side = select(1.0, -1.0, i == 0);
        let turned = seen_from(uv, eye.xy) * 100.0 / max(params.size, 1.0) - vec2<f32>(side * 0.09, 0.02);
        // an egg leaning in towards the nose
        let s = 0.42;
        let k = 0.9075;
        var e = vec2<f32>(turned.x * k - side * turned.y * s, side * turned.x * s + turned.y * k);
        e.x /= max(eye.w, 0.15);
        let half = vec2<f32>(0.225 - 0.035 * e.y, 0.375 * shut);
        let d = length(e / half);
        let soft = 0.035;
        let ball = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, d);
        // glass over light: a bright middle, a deep rim, one highlight
        let body = mix(1.25, 0.5, smoothstep(0.2, 1.0, d)) + 0.12 * sin(frame.time * 4.0);
        let shine = exp(-dot((e - vec2<f32>(0.05, 0.15)) / vec2<f32>(0.05, 0.09), (e - vec2<f32>(0.05, 0.15)) / vec2<f32>(0.05, 0.09)));
        light += (mix(colour, vec3<f32>(1.0), 0.32 * (1.0 - d * 0.6)) * body + vec3<f32>(shine)) * ball * eye.w;
        let rim = exp(-sq((d - 1.02) / 0.05));
        light += colour * (rim * 0.5 + 0.55 * exp(-max(d - 1.0, 0.0) * 3.2) * (1.0 - ball)) * eye.w;
        hides = max(hides, ball * eye.w);
    }
    let k = params.amount / 100.0;
    return lit(c, light * k, hides * min(k * 1.15, 1.0));
}
