// figure: the person's middle (xy, uv), their reach across and down in heights (zw).
// drift: how they move, heights a second.
// chest: between the shoulders (xy, uv), half their span in heights (z), presence (w).
// head: the nose (xy, uv), its way from the chest in heights (z), presence (w).
// up: from the hips to the head on screen.
struct Params { figure: vec4<f32>, drift: vec2<f32>, chest: vec4<f32>, head: vec4<f32>, up: vec2<f32>, amount: f32, size: f32, hue: f32 }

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

/// The wing of the drawing at `at` (a drawing 1254 wide), folded in by
/// `fold` about where it leaves the back.
fn wing(at: vec2<f32>, fold: f32, wide: f32) -> vec4<f32> {
    // the left one is drawn; the right is its mirror
    let x = 627.0 - abs(at.x - 627.0) / fold;
    let y = at.y + (627.0 - x) * (1.0 - fold) * 0.55;
    let uv = vec2<f32>(x / 563.0, y / 1254.0);
    if (uv.x < 0.0 || uv.y < 0.0 || uv.y > 1.0) { return vec4<f32>(0.0); }
    // between the two, the last of the feathers; the glow fades out before
    // the drawing ends
    let ends = select(1.0, smoothstep(0.0, 0.16, uv.x), wide < 20.0);
    return picture(vec2<f32>(min(uv.x, 0.985), uv.y), wide) * ends * (1.0 - smoothstep(1.02, 1.13, uv.x));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let k = params.amount / 100.0 * params.chest.w;
    if (k <= 0.0) { return c; }
    let t = frame.time;
    // as wide as the shoulders; seen from the side, as the neck is long
    let unit = max(params.chest.z, params.head.z * 0.8) / 247.0 * params.size / 100.0;
    let up = params.up;
    let d = from_point(uv, params.chest.xy) / max(unit, 1e-6);
    let at = vec2<f32>(627.0 + dot(d, vec2<f32>(-up.y, up.x)), 740.0 - dot(d, up));
    let colour = hued(params.hue);
    let white = mix(colour, vec3<f32>(1.0), 0.72);
    let beat = sin(t * 2.1);
    let fold = 1.0 + 0.055 * beat;
    let feather = wing(at, fold, frame.size.y * unit * 563.0);
    let clear = 1.0 - body_at(uv);
    // a blurred reading of the same wing is its glow
    let glow = wing(at, fold, 13.0).a;
    let cover = feather.a * clear * min(k * 1.05, 1.0);
    let paint = feather.rgb * (0.92 + 0.08 * beat);
    var out = vec4<f32>(mix(c.rgb, paint, cover), max(c.a, cover));
    var light = colour * glow * (1.0 - feather.a) * 0.55 * clear;
    // the halo, over the head
    if (params.head.w > 0.0) {
        let crown = params.head.xy + up / vec2<f32>(aspect(), 1.0) * unit * 247.0 * (1.02 + 0.03 * sin(t * 1.7));
        let h = from_point(uv, crown) / max(unit * 247.0, 1e-6);
        let e = vec2<f32>(dot(h, vec2<f32>(-up.y, up.x)), dot(h, up)) / vec2<f32>(0.66, 0.15);
        let r = length(e);
        // an even band, however flat the ring lies
        let slope = length(e / vec2<f32>(0.66, 0.15)) / max(r, 1e-3);
        let off = abs(r - 1.0) / max(slope, 1e-3);
        light += (white * exp(-sq(off / 0.022)) * 2.2 + colour * (exp(-off / 0.045) * 0.55 + exp(-off / 0.16) * 0.22)) * params.head.w;
    }
    let edge = person_edge(uv);
    light += white * exp(-max(edge, 0.0) / 0.005) * exp(min(edge, 0.0) / 0.004) * 0.35 * glow;
    return lit(out, light * k, 0.0);
}
