// After "Hexagonalize" by Fernando Kuteken, from gl-transitions (MIT). See origem.json.
struct Params { size: f32, border: f32, stagger: f32 }

/// A colour carrying its own cover, to be summed.
fn weighed(c: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(c.rgb * c.a, c.a);
}

/// The mean of `n` colours summed that way.
fn settled(sum: vec4<f32>, n: f32) -> vec4<f32> {
    return vec4<f32>(sum.rgb / max(sum.a, 1e-5), sum.a / n);
}

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
}

// Darkened to `s` of its level as the eye reads it: the display encoding's
// 2.4 power, taken straight to the light.
fn dim(c: vec4<f32>, s: f32) -> vec4<f32> {
    return vec4<f32>(c.rgb * pow(max(s, 0.0), 2.4), c.a);
}

// `above`, `cover` of it there, laid over `below`.
fn over(below: vec4<f32>, above: vec4<f32>, cover: f32) -> vec4<f32> {
    let k = above.a * cover;
    let rest = below.a * (1.0 - k);
    return vec4<f32>((above.rgb * k + below.rgb * rest) / max(k + rest, 1e-5), k + rest);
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

const ROOT3: f32 = 1.7320508;

// The picture breaks into hexagons that grow, turn over to the incoming shot
// one by one, and sharpen again.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let square = vec2<f32>(aspect(), 1.0);
    let near = 1.0 - abs(2.0 * progress - 1.0);
    // A few steady sizes rather than a crawl: the cells hold still between.
    let grown = ceil(smoothstep(0.0, 0.8, near) * 8.0) / 8.0;
    let r = max(params.size * 0.0011 * grown, 1e-4);
    let p = (uv - 0.5) * square / r;
    // The nearest of the two rectangular lattices that make up the hexagons.
    let step_by = vec2<f32>(ROOT3, 3.0);
    let ca = round(p / step_by) * step_by;
    let cb = (floor(p / step_by) + 0.5) * step_by;
    let near_a = dot(p - ca, p - ca) < dot(p - cb, p - cb);
    let cell = select(cb, ca, near_a);
    let o = p - cell;
    let id = round(cell / vec2<f32>(0.5 * ROOT3, 1.5)) + 500.0;

    // Three places in the cell stand for its colour, so it does not flicker.
    let mixed = smoothstep(0.0, 0.25, near);
    let at = mix(uv, mirrored(cell * r / square + 0.5), mixed);
    let w = 0.35 * r * mixed / square;
    let turn = 0.5 + (hash(id, 3.0) - 0.5) * params.stagger * 0.004;
    let m = smoothstep(turn - 0.07, turn + 0.07, progress);
    var a = vec4<f32>(0.0);
    var b = vec4<f32>(0.0);
    for (var i = 0; i < 3; i++) {
        let an = f32(i) * 2.0943951;
        let q = mirrored(at + vec2<f32>(cos(an), sin(an)) * w);
        if (m < 1.0) { a += weighed(from_at(q)); }
        if (m > 0.0) { b += weighed(to_at(q)); }
    }
    let c = blend(settled(a, 3.0), settled(b, 3.0), m);

    // A bevel: the upper left sides catch the light, the lower right lose it.
    let t = abs(o);
    let inside = 0.5 * ROOT3 - max(t.x, 0.5 * t.x + 0.5 * ROOT3 * t.y);
    let fine = 1.5 / (frame.size.y * r);
    let shown = params.border * 0.01 * mixed * smoothstep(0.02, 0.06, params.size * 0.0011 * grown * 4.0);
    let rim = 1.0 - smoothstep(0.03, 0.05 + fine, inside);
    let slant = (1.0 - smoothstep(0.0, 0.32, inside)) * dot(o, vec2<f32>(-0.6, -0.8));
    let flip = 4.0 * m * (1.0 - m);
    let shaded = dim(c, 1.0 - shown * (0.4 * rim + 0.22 * max(-slant, 0.0)));
    return vec4<f32>(lit(shaded.rgb, vec3<f32>(shown * 0.28 * max(slant, 0.0) + 0.16 * flip * params.stagger * 0.01)), c.a);
}
