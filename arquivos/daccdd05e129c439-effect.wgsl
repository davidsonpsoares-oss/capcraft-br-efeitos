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
    let c = sample(uv);
    var beam = 0.0;
    var white = 0.0;
    let t = frame.time;
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let side = select(1.0, -1.0, i == 0);
        let unit = params.pose.y * 0.17 * params.size / 100.0;
        let at = seen_from(uv, eye.xy) * params.pose.y / max(unit, 1e-5);
        // outwards and down, both swung over by the turn of the head
        let swing = clamp(params.pose.x, -0.9, 0.9) * 0.9;
        let way = normalize(vec2<f32>(side * 0.86 + swing, -0.5));
        let along = dot(at, way);
        let off = abs(dot(at, vec2<f32>(-way.y, way.x)));
        let far = max(along, 0.0);
        // it widens as it comes nearer
        let wide = (0.12 + far * 0.022) * (0.92 + 0.16 * drifted(vec2<f32>(far * 1.6 - t * 38.0, 2.0), 3u));
        let start = smoothstep(-0.12, 0.35, along);
        let hum = 0.9 + 0.1 * sin(t * 61.0) + 0.14 * (drifted(vec2<f32>(far * 0.7 - t * 22.0, t * 3.0), 5u) - 0.5);
        beam += (exp(-sq(off / (wide * 1.55))) * 1.5 + 0.5 * exp(-off / (wide * 3.6))) * start * hum * eye.w;
        white += exp(-sq(off / (wide * 0.62))) * start * eye.w;
        // where it leaves the eye
        let ring = length(at);
        let ray = max(0.03 / (abs(at.y) + 0.03) * exp(-abs(at.x) * 0.8), 0.03 / (abs(at.x) + 0.03) * exp(-abs(at.y) * 1.6));
        beam += (1.4 * exp(-ring * 1.5) + ray * 1.3 + 0.16 * exp(-ring * 0.42)) * hum * eye.w;
        white += exp(-ring * ring * 5.0) * 1.4 * eye.w;
    }
    let k = params.amount / 100.0;
    let colour = hued(params.hue) + vec3<f32>(0.012);
    let light = colour * beam * 1.6 + mix(colour, vec3<f32>(1.0), 0.72) * white * 2.0;
    return lit(c, light * k, clamp(white + beam * 0.35, 0.0, 1.0) * min(k, 1.0) * 0.8);
}
