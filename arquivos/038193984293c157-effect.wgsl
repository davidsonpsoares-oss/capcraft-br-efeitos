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

/// Half the drawing's width, in the eyes' spans.
const HALF: f32 = 1.22;

/// The drawing at `at`, in spans from the middle of the eyes: 880 cover
/// pixels a side, 328 of them a span.
fn drawing(at: vec2<f32>, wide: f32) -> vec4<f32> {
    return picture(vec2<f32>(0.5 + at.x * 0.37273, 0.52500 - at.y * 0.37273), wide);
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let yaw = clamp(params.pose.x, -1.1, 1.1);
    var at = seen_from(uv, between()) * 100.0 / max(params.size, 1.0);
    // the eyes are on the front of the head, which goes aside before it does
    at.x += sin(yaw) * 0.55;
    if (abs(at.x) > 2.6 || abs(at.y) > 2.6) {
        return c;
    }
    let wide = frame.size.y * params.pose.y * params.size / 100.0 * 2.6829;
    // worn on a round head: the outline stays, what is on it slides aside
    let across = clamp(at.x / HALF, -1.0, 1.0);
    let slid = sin(clamp(asin(across) - yaw * 0.8, -1.35, 1.35)) * HALF;
    let inside = mix(at.x, slid, smoothstep(0.0, 0.12, abs(yaw)) * (1.0 - smoothstep(0.86, 1.0, abs(across))));
    let shape = drawing(at, wide);
    var paint = drawing(vec2<f32>(inside, at.y), wide);
    // never a hole where the outline has none
    paint = select(shape, paint, paint.a > 0.5 || shape.a < 0.5);
    var cover = min(shape.a, max(paint.a, shape.a * smoothstep(0.86, 1.0, abs(across))));
    // the dark plate over the chin, behind the guards
    let chin = (at - vec2<f32>(-sin(yaw) * 0.12, -0.5)) / vec2<f32>(0.98, 1.02);
    let plate = (1.0 - smoothstep(0.96, 1.0, length(chin))) * (1.0 - smoothstep(-0.05, 0.1, at.y));
    let gloss = 0.012 + 0.05 * exp(-dot(chin - vec2<f32>(0.3, 0.1), chin - vec2<f32>(0.3, 0.1)) * 7.0);
    paint = vec4<f32>(mix(vec3<f32>(gloss), paint.rgb, cover), 1.0);
    cover = max(cover, plate);
    // the light in it takes the colour chosen; the metal stays grey
    let grey = min(paint.r, min(paint.g, paint.b));
    let neon = max(paint.r, max(paint.g, paint.b)) - grey;
    let beat = 1.0 + 0.16 * sin(frame.time * 3.1) + 0.05 * sin(frame.time * 23.0);
    let metal = vec3<f32>(grey) * vec3<f32>(0.94, 1.0, 1.06);
    // it is lit by the room: brighter in a bright picture
    let room = sample(put_back(vec2<f32>(0.0, -0.2), between()));
    let level = clamp(dot(room.rgb, vec3<f32>(0.2126, 0.7152, 0.0722)) * 2.2, 0.55, 1.7);
    let k = clamp(params.amount / 100.0, 0.0, 1.0) * params.pose.z;
    let shade = 1.0 - 0.45 * pow(abs(across), 3.0) - 0.25 * max(-at.x * sin(yaw), 0.0);
    let face = metal * level * shade * 1.25 + hued(params.hue) * neon * beat * 1.25;
    // a halo from the small copies of the outline
    let halo = drawing(at, 14.0).a * 0.55 + drawing(at, 30.0).a * 0.45;
    let light = hued(params.hue) * halo * halo * (1.0 - cover) * 0.4 * beat * k;
    let a = cover * k;
    let alpha = max(c.a, a);
    let sum = c.rgb * c.a * (1.0 - a) + face * a + light * c.a;
    return vec4<f32>(sum / max(alpha, 1e-4), alpha);
}
