// After "InsideCube" by gre, from gl-transitions (MIT). See origem.json.
struct Params { direction: f32, shading: f32 }

const PI: f32 = 3.14159265;

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// The outgoing and the incoming picture with the height counted upwards.
fn out_up(p: vec2<f32>) -> vec4<f32> {
    return from_at(vec2<f32>(p.x, 1.0 - p.y));
}

fn in_up(p: vec2<f32>) -> vec4<f32> {
    return to_at(vec2<f32>(p.x, 1.0 - p.y));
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

fn corner_shadow(dist: f32, size: f32) -> f32 {
    let k = 1.0 - smoothstep(0.0, size, dist);
    return k * k;
}

// The camera stands inside a cube and turns from one wall to the next: the
// walls darken as they turn away, and into the corner between them.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let vertical = params.direction > 1.5;
    // Right and up turn one way, left and down the other.
    let s = select(1.0, -1.0, params.direction == 1.0 || params.direction == 3.0);
    let shading = params.shading * 0.01;
    let p = vec2<f32>((uv.x - 0.5) * ratio, 0.5 - uv.y);
    var q = select(p, p.yx, vertical);
    q.x *= s;
    let A = select(0.5 * ratio, 0.5, vertical);
    let B = select(0.5, 0.5 * ratio, vertical);
    let F = A;
    let e = smoothstep(0.0, 1.0, progress);
    let th = 0.5 * PI * e;
    let c = cos(th);
    let sn = sin(th);
    let amount = sin(PI * e);
    let aa = 1.5 / frame.size.y * min(1.0, 40.0 * amount) + 1e-6;
    let shadow = shading * min(1.0, 4.0 * amount);

    let d = vec2<f32>(q.x * c + F * sn, F * c - q.x * sn);
    let sc = F * (A * c - F * sn) / max(A * sn + F * c, 1e-6);
    let tf = select(1e6, F / d.y, d.y > 1e-6);
    let af = tf * d.x;
    let lf = vec2<f32>(af, q.y * tf);
    let ti = select(1e6, A / d.x, d.x > 1e-6);
    let ai = -ti * d.y;
    let li = vec2<f32>(ai, q.y * ti);

    let size = 0.8 * min(A, B);
    let edge_f = corner_shadow(A - af, size) + 0.5 * corner_shadow(B - abs(lf.y), size);
    let edge_i = corner_shadow(ai + A, size) + 0.5 * corner_shadow(B - abs(li.y), size);
    let shade_f = (1.0 - shading * 0.8 * (1.0 - c)) * (1.0 - 0.7 * shadow * min(edge_f, 1.0));
    let shade_i = (1.0 - shading * 0.8 * (1.0 - sn)) * (1.0 - 0.7 * shadow * min(edge_i, 1.0));

    // Which wall the pixel looks at, split softly along the corner.
    let wf = clamp(0.5 + (sc - q.x) / aa, 0.0, 1.0);
    let cov_f = clamp(0.5 + (B / tf - abs(q.y)) / aa, 0.0, 1.0);
    let cov_i = clamp(0.5 + (B / ti - abs(q.y)) / aa, 0.0, 1.0);

    // The floor and the ceiling of the cube, a dark grey lost in the corners.
    let tb = min(B / max(abs(q.y), 1e-6), min(tf, ti));
    let edge_b = corner_shadow(F - tb * d.y, size) + corner_shadow(A - tb * d.x, size);
    let room = vec4<f32>(from_display(vec3<f32>(0.13, 0.13, 0.15) * (1.0 - 0.6 * min(edge_b, 1.0))), 1.0);

    var wall_f = room;
    var wall_i = room;
    if (wf > 0.0 && cov_f > 0.0) {
        let h = vec2<f32>(lf.x * s, lf.y);
        let st = clamp(select(h, h.yx, vertical) / vec2<f32>(ratio, 1.0) + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
        wall_f = over(room, dim(out_up(st), shade_f), cov_f);
    }
    if (wf < 1.0 && cov_i > 0.0) {
        let h = vec2<f32>(li.x * s, li.y);
        let st = clamp(select(h, h.yx, vertical) / vec2<f32>(ratio, 1.0) + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
        wall_i = over(room, dim(in_up(st), shade_i), cov_i);
    }
    return blend(wall_i, wall_f, wf);
}
