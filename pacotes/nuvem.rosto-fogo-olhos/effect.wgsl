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

/// A tongue of fire of `length` along y from the origin, one wide at its
/// root: light (rgb) and what it hides (a). `burn` widens it on its way.
fn blaze(at: vec2<f32>, tall: f32, burn: f32, speed: f32, salt: u32) -> vec4<f32> {
    let t = frame.time * speed;
    let climb = max(at.y, 0.0) / tall;
    var x = at.x;
    let sway = drifted(vec2<f32>(t * 1.1, at.y * 0.22 - t * 1.3), salt) - 0.5;
    let curl = drifted(vec2<f32>(x * 0.75, at.y * 0.62 - t * 4.2), salt + 1u) - 0.5;
    let lick = drifted(vec2<f32>(x * 1.7 + curl, at.y * 1.15 - t * 6.8), salt + 2u) - 0.5;
    let fine = drifted(vec2<f32>(x * 3.9 - curl * 2.0, at.y * 2.3 - t * 10.5), salt + 3u) - 0.5;
    let loose = smoothstep(-0.3, 1.8, at.y);
    x += (sway * 1.4 + curl * 2.0 + lick * 0.9) * loose * (0.4 + climb * (0.8 + burn));
    let height = 0.76 + 0.44 * drifted(vec2<f32>(t * 2.3, 7.5), salt + 4u);
    let up = climb / height;
    let wide = 1.15 * (1.0 + burn * up * 2.6) * pow(max(1.0 - up, 0.0), 0.6);
    let below = length(vec2<f32>(at.x / 1.15, min(at.y, 0.0) / 0.8));
    let edge = select(abs(x) / max(wide, 0.02), below, at.y < 0.0);
    let eaten = (curl * 0.45 + lick * 0.85 + fine * 0.6) * (0.25 + 1.2 * min(up, 1.0)) * loose;
    let deep = 1.0 - edge - eaten;
    let body = smoothstep(0.0, 0.4, deep) * (1.0 - smoothstep(0.72, 1.0, up));
    let streak = drifted(vec2<f32>(x * 2.4 + curl, at.y * 0.85 - t * 7.6), salt + 10u);
    let inner = clamp(0.4 + 0.9 * streak + fine * 0.6, 0.0, 1.25);
    let heat = clamp(deep * 1.2 * mix(1.0, inner, loose), 0.0, 1.0) * (1.0 - 0.6 * min(up, 1.0)) * body;
    var spark = 0.0;
    for (var i = 0; i < 6; i++) {
        let n = f32(i);
        let turn = t * (0.5 + 0.13 * n) + chance(vec2<i32>(i, 1), salt + 9u);
        let life = fract(turn);
        let lot = vec2<i32>(i + 11, i32(floor(turn)));
        let side = chance(lot, salt + 5u) * 2.0 - 1.0;
        let rise = life * tall * (0.75 + 0.6 * chance(lot, salt + 6u));
        let sx = side * (0.7 + (1.5 + burn * 2.5) * life) + sin(life * 9.0 + side * 6.0) * 0.3;
        let off = vec2<f32>(at.x - sx, (at.y - rise) * 0.75);
        let grain = 0.07 + 0.06 * chance(lot, salt + 7u);
        spark += exp(-dot(off, off) / (grain * grain)) * sin(life * 3.14159) * (1.0 - life);
    }
    let rim = hued(params.hue - 12.0);
    let mid = hued(params.hue + 14.0);
    let core = mix(hued(params.hue + 30.0), vec3<f32>(1.0), 0.45);
    var light = rim * body * 0.75;
    light += mid * smoothstep(0.1, 0.6, heat) * 1.2;
    light += core * smoothstep(0.45, 1.0, heat) * 2.1;
    light += (mid + core) * spark * 2.6;
    return vec4<f32>(light, clamp(body * 0.5 + heat * 0.6 + spark * 0.4, 0.0, 1.0));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    var fire = vec4<f32>(0.0);
    var hot = 0.0;
    for (var i = 0; i < 2; i++) {
        let eye = select(params.eye_b, params.eye_a, i == 0);
        if (eye.w <= 0.0) { continue; }
        let side = select(1.0, -1.0, i == 0);
        let unit = params.pose.y * 0.17 * params.size / 100.0;
        let near = seen_from(uv, eye.xy) * params.pose.y / max(unit, 1e-5);
        if (abs(near.x) > 9.0 || near.y < -4.0 || near.y > 10.0) { continue; }
        // blown outwards and up, and left behind by a head that moves
        let trail = clamp(params.face.zw * 0.5, vec2<f32>(-1.4), vec2<f32>(1.4));
        let lean = side * 0.62 - trail.x * 0.4;
        let climb = max(near.y, 0.0);
        var at = vec2<f32>(near.x - lean * climb * (1.0 - 0.035 * climb), near.y);
        let one = blaze(vec2<f32>(at.x * 1.05, at.y), 6.6, 0.25, 1.0, u32(i) * 32u + 5u) * eye.w;
        fire = vec4<f32>(fire.rgb + one.rgb, max(fire.a, one.a));
        // the eye itself, white hot, and its light on the face
        let iris = exp(-dot(near / vec2<f32>(0.95, 0.42), near / vec2<f32>(0.95, 0.42)));
        hot += iris * eye.w;
        let far = max(1.0 - dot(near, near) / 16.0, 0.0);
        fire = vec4<f32>(fire.rgb + hued(params.hue) * far * far * far * 0.28 * eye.w, fire.a);
    }
    let k = params.amount / 100.0;
    let light = fire.rgb + (mix(hued(params.hue + 34.0), vec3<f32>(1.0), 0.5) * 2.4) * hot;
    return lit(c, light * k, clamp(max(fire.a * 0.75, hot), 0.0, 1.0) * min(k * 1.2, 1.0));
}
