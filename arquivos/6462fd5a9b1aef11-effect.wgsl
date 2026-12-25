// figure: the person's middle (xy, uv), their reach across and down in heights (zw).
// drift: how they move, heights a second.
struct Params { figure: vec4<f32>, drift: vec2<f32>, amount: f32, size: f32, hue: f32 }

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

/// `uv` from `origin`, in the picture's heights, y down.
fn from_point(uv: vec2<f32>, origin: vec2<f32>) -> vec2<f32> {
    return (uv - origin) * vec2<f32>(aspect(), 1.0);
}

/// The person's cut, firmer than the mask.
fn body_at(uv: vec2<f32>) -> f32 {
    return smoothstep(0.3, 0.75, person(uv));
}

/// Nought off the picture, one on it, softly.
fn on_picture(uv: vec2<f32>) -> f32 {
    let d = min(uv, vec2<f32>(1.0) - uv);
    return smoothstep(0.0, 0.015, min(d.x, d.y));
}

/// Fine bright threads, 0..1, in a field that folds over itself.
fn threads(p: vec2<f32>, t: f32, salt: u32) -> f32 {
    let fold = vec2<f32>(drifted(p * 0.9 + vec2<f32>(0.0, t), salt), drifted(p * 0.9 + vec2<f32>(5.2, t * 0.8), salt + 1u)) - 0.5;
    let q = p + fold * 1.9;
    let a = 1.0 - abs(2.0 * drifted(q + vec2<f32>(0.0, t * 1.3), salt + 2u) - 1.0);
    let b = 1.0 - abs(2.0 * drifted(q * 2.1 + vec2<f32>(3.7, t * 2.0), salt + 3u) - 1.0);
    let a4 = a * a * a * a;
    let b4 = b * b * b * b;
    return clamp(a4 * a4 * 0.8 + b4 * b4 * 0.55 + a4 * b4 * 0.35, 0.0, 1.0);
}

/// Smoke, 0..1.
fn smoke(p: vec2<f32>, t: f32, salt: u32) -> f32 {
    let bend = drifted(p * 1.1 + vec2<f32>(t * 0.4, 0.0), salt) - 0.5;
    let q = p + vec2<f32>(bend, -bend) * 1.4;
    return drifted(q, salt + 1u) * 0.5 + drifted(q * 2.1 + t, salt + 2u) * 0.3 + drifted(q * 4.3 - t, salt + 3u) * 0.2;
}

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

/// How far `p` is from the edge of its six-sided cell, 0 at the edge, .5 in
/// the middle, and the cell (yz).
fn comb(p: vec2<f32>) -> vec3<f32> {
    let s = vec2<f32>(1.0, 1.7320508);
    let ca = floor(p / s) + 0.5;
    let cb = floor((p - vec2<f32>(0.5, 0.8660254)) / s) + 0.5;
    let a = p - ca * s;
    let b = p - (cb + 0.5) * s;
    let nearer = dot(a, a) < dot(b, b);
    let q = abs(select(b, a, nearer));
    let id = select(cb * 2.0 + 1.0, ca * 2.0, nearer);
    return vec3<f32>(0.5 - max(dot(q, s * 0.5), q.x), id);
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0;
    let grow = params.size / 100.0;
    let wide = clamp(vec2<f32>(max(params.figure.z * 1.35, params.figure.w * 0.72), max(params.figure.w * 1.12, params.figure.z * 1.1)), vec2<f32>(0.1), vec2<f32>(0.7)) * grow;
    let p = from_point(uv, params.figure.xy) / wide;
    let r = length(p);
    if (r > 1.25) { return c; }
    let t = frame.time;
    let inside = 1.0 - smoothstep(0.985, 1.0, r);
    let z = sqrt(max(1.0 - r * r, 0.0));
    // the cells lie on the ball, wider in the middle
    let on_ball = p * (asin(min(r, 1.0)) / max(r, 1e-3));
    let cell = comb(on_ball * 5.2 + vec2<f32>(t * 0.10, 0.0));
    let line = exp(-sq(cell.x / 0.022)) + 0.25 * exp(-cell.x / 0.07);
    let id = vec2<i32>(cell.yz);
    let blink = pow(0.5 + 0.5 * sin(t * (0.8 + chance(id, 41u)) + chance(id, 42u) * 6.28), 6.0);
    let rimward = pow(r, 5.0);
    // two bands of light run round it
    var band = 0.0;
    for (var i = 0; i < 2; i++) {
        let lean = select(-0.55, 0.42, i == 0);
        let y = p.y - p.x * lean - 0.28 * sin(p.x * 2.3 + t * (0.9 + 0.3 * f32(i)) + f32(i) * 2.2) * z - select(-0.12, 0.3, i == 0);
        let gust = 0.35 + drifted(vec2<f32>(p.x * 2.6 - t * 2.2, f32(i) * 7.0), 47u);
        band += (0.0011 / (y * y + 0.0016) + 0.12 * exp(-abs(y) * 9.0)) * gust * inside;
    }
    let shell = exp(-sq((r - 0.985) / 0.012)) * 1.7 + exp(-abs(r - 0.985) * 24.0) * 0.55;
    let shine = pow(max(dot(vec3<f32>(p, z), normalize(vec3<f32>(-0.55, -0.62, 0.55))), 0.0), 26.0);
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.6);
    let front = mix(1.0, 0.4, body_at(uv));
    var light = colour * (line * (0.10 + 0.75 * rimward) + blink * 0.10 + rimward * 0.38) * inside * front;
    light += white * band * 0.85 * mix(1.0, 0.75, body_at(uv));
    light += white * shell + white * shine * 0.4 * inside;
    let edge = person_edge(uv);
    light += colour * exp(-abs(edge) / 0.005) * 0.4 * inside;
    return lit(vec4<f32>(mix(c.rgb, c.rgb * (0.8 + colour * 0.1), inside * k), c.a), light * k, 0.0);
}
