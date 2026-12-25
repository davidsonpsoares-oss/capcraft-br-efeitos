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

fn bright(c: vec3<f32>) -> f32 {
    return dot(to_display(max(c, vec3<f32>(0.0))), vec3<f32>(0.299, 0.587, 0.114));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let at = seen_from(uv, between()) - vec2<f32>(-sin(params.pose.x) * 0.35, -0.12);
    let half = vec2<f32>(1.22, 1.62) * params.size / 100.0;
    let d = length(at / half);
    let glow = exp(-max(d - 1.0, 0.0) * 9.0) * smoothstep(0.96, 1.03, d);
    if (d > 1.7) { return c; }
    // flat paint: of four corners, the calmest one's mean
    let step_uv = max(params.pose.y * 0.017, 1.2 / max(frame.size.y, 1.0)) / vec2<f32>(aspect(), 1.0);
    var paint = vec3<f32>(0.0);
    var calm = 1e9;
    for (var q = 0; q < 4; q++) {
        let way = vec2<f32>(select(-1.0, 1.0, (q & 1) == 1), select(-1.0, 1.0, (q & 2) == 2));
        var sum = vec3<f32>(0.0);
        var square = 0.0;
        for (var n = 0; n < 9; n++) {
            let p = sample(uv + way * vec2<f32>(f32(n % 3), f32(n / 3)) * step_uv).rgb;
            sum += p;
            square += dot(p, p);
        }
        sum /= 9.0;
        let spread = square / 9.0 - dot(sum, sum);
        if (spread < calm) {
            calm = spread;
            paint = sum;
        }
    }
    // few shades, each with a soft edge, and richer colour
    var shown = to_display(max(paint, vec3<f32>(0.0)));
    let l = dot(shown, vec3<f32>(0.299, 0.587, 0.114));
    let tall = l * 5.0;
    let stepped = (floor(tall) + smoothstep(0.42, 0.58, fract(tall))) / 5.0;
    shown = mix(vec3<f32>(l), shown, 1.45) * (stepped + 0.06) / max(l, 0.03);
    var drawn = from_display(clamp(shown, vec3<f32>(0.0), vec3<f32>(1.0)));
    // ink where the light changes quickly
    let e = step_uv * 1.3;
    let gx = bright(sample(uv + vec2<f32>(e.x, 0.0)).rgb) - bright(sample(uv - vec2<f32>(e.x, 0.0)).rgb);
    let gy = bright(sample(uv + vec2<f32>(0.0, e.y)).rgb) - bright(sample(uv - vec2<f32>(0.0, e.y)).rgb);
    let ink = smoothstep(0.13, 0.32, length(vec2<f32>(gx, gy)));
    drawn = mix(drawn, vec3<f32>(0.006, 0.005, 0.01), ink * 0.92);
    // the outline of the drawing, ink with light outside it
    let line = exp(-pow((d - 0.985) / 0.014, 2.0));
    let k = params.amount / 100.0 * params.pose.z;
    let inside = (1.0 - smoothstep(0.985, 1.0, d)) * k;
    var out = mix(c.rgb, drawn, inside);
    out = mix(out, vec3<f32>(0.004), line * k);
    out += hued(params.hue) * glow * 0.85 * k;
    return vec4<f32>(out, c.a);
}
