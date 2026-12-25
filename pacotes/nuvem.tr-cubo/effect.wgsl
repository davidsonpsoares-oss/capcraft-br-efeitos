// After "Cube" by gre, from gl-transitions (MIT). See origem.json.
struct Params { reflection: f32, shading: f32, depth: f32 }

const PI: f32 = 3.14159265;

// Where neither picture is: black.
const VOID: vec4<f32> = vec4<f32>(0.0, 0.0, 0.0, 1.0);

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

// Where the view ray meets the box turned by (c, s) about its upright axis:
// the distance along the ray, the place on the face, the height, and which
// face (0 the outgoing picture's, 1 the incoming one's). Negative: a miss.
fn hit_box(eye: vec3<f32>, dir: vec3<f32>, w: f32, c: f32, s: f32) -> vec4<f32> {
    let miss = vec4<f32>(-1.0);
    let pivot = vec2<f32>(0.5 * w);
    let e = eye.xz - pivot;
    let o = vec2<f32>(e.x * c + e.y * s, -e.x * s + e.y * c) + pivot;
    let d = vec2<f32>(dir.x * c + dir.z * s, -dir.x * s + dir.z * c);
    let inv = 1.0 / select(max(d, vec2<f32>(1e-6)), min(d, vec2<f32>(-1e-6)), d < vec2<f32>(0.0));
    let t0 = -o * inv;
    let t1 = (vec2<f32>(w) - o) * inv;
    let tn = min(t0, t1);
    let tf = max(t0, t1);
    let tin = max(tn.x, tn.y);
    if (tin <= 0.0 || tin > min(tf.x, tf.y)) { return miss; }
    let hit = o + tin * d;
    let y = eye.y + tin * dir.y;
    if (y < 0.0 || y > 1.0) { return miss; }
    if (tn.y >= tn.x) {
        if (d.y <= 0.0) { return miss; }
        return vec4<f32>(tin, hit.x / w, y, 0.0);
    }
    if (d.x <= 0.0) { return miss; }
    return vec4<f32>(tin, 1.0 - hit.y / w, y, 1.0);
}

fn face_at(h: vec4<f32>) -> vec4<f32> {
    if (h.w < 0.5) { return out_up(h.yz); }
    return in_up(h.yz);
}

// The two shots are neighbouring faces of a box that turns a quarter turn
// above a polished floor; the camera steps back midway to keep it in frame.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let w = aspect();
    let p = vec2<f32>(uv.x, 1.0 - uv.y);
    let a = 0.5 * PI * smoothstep(0.0, 1.0, progress);
    let c = cos(a);
    let s = sin(a);
    let motion = sin(PI * progress);
    let shading = params.shading * 0.01;
    let dist = 0.8 * max(w, 1.0) / clamp(params.depth * 0.01, 0.05, 1.0);
    let eye = vec3<f32>(0.5 * w, 0.5, -dist);
    let zoom = 1.0 + 0.32 * motion * motion;
    let sp = (p - 0.5) * zoom + 0.5;
    let dir = vec3<f32>(sp.x * w, sp.y, 0.0) - eye;
    let px = 1.5 / frame.size.y * zoom * min(10.0 * motion, 1.0) + 1e-6;
    let shade0 = 1.0 - shading * (1.0 - c);
    let shade1 = 1.0 - shading * (1.0 - s);

    var ground = VOID;
    let gap = 0.015;
    if (dir.y < 0.0) {
        let r = hit_box(vec3<f32>(eye.x, -2.0 * gap - eye.y, eye.z), vec3<f32>(dir.x, -dir.y, dir.z), w, c, s);
        if (r.x > 0.0) {
            let k = params.reflection * 0.01 * (1.0 - r.z) * (1.0 - r.z);
            ground = vec4<f32>(dim(face_at(r), select(shade1, shade0, r.w < 0.5)).rgb * k * k, 1.0);
        }
    }
    let b = hit_box(eye, dir, w, c, s);
    if (b.x <= 0.0) { return ground; }
    let e = px * b.x;
    let normal = select(vec3<f32>(-c, 0.0, -s), vec3<f32>(s, 0.0, -c), b.w < 0.5);
    let fore = max(abs(dot(normal, normalize(dir))), 0.05);
    let edge = select(b.y, 1.0 - b.y, b.w < 0.5);
    let m = clamp(min(b.z, 1.0 - b.z) / e, 0.0, 1.0) * clamp(edge * w * fore / e, 0.0, 1.0);
    return over(ground, dim(face_at(b), select(shade1, shade0, b.w < 0.5)), m);
}
