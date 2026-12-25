// After "Doorway" by gre, from gl-transitions (MIT). See origem.json.
struct Params { reflection: f32, depth: f32, shading: f32 }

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

// The view ray through `x` onto a leaf hinged on the left edge and turned
// towards the viewer by `a`: the ray's length (1 in the frame's plane) and
// the place along the leaf.
fn leaf_hit(x: f32, w: f32, eye: f32, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    let t = (eye * c - 0.5 * w * s) / (s * (x - 0.5 * w) + eye * c);
    let hit = vec2<f32>(0.5 * w + t * (x - 0.5 * w), eye * (t - 1.0));
    return vec2<f32>(t, hit.x * c - hit.y * s);
}

fn project(p: vec2<f32>, w: f32, eye: f32) -> f32 {
    return 0.5 * w + (p.x - 0.5 * w) * eye / (eye + p.y);
}

// The dark room behind the doors, the incoming shot coming forward in it
// over a polished floor.
fn room(uv: vec2<f32>, x: f32, left: f32, right: f32, shut: f32, dolly: f32) -> vec4<f32> {
    let size = mix(max(params.depth, 1.0), 1.0, dolly);
    let p = (uv - 0.5) * size + 0.5;
    let soft = 0.004 * (size - 1.0) + 1e-6;
    let m = smoothstep(vec2<f32>(-soft), vec2<f32>(soft), p) * smoothstep(vec2<f32>(-soft), vec2<f32>(soft), 1.0 - p);
    var c = VOID;
    if (p.y < 0.0) {
        let r = vec2<f32>(p.x, -1.2 * p.y - 0.02);
        let f = params.reflection * 0.01 * max(1.0 - r.y, 0.0) * smoothstep(0.0, 0.01, r.y);
        c = vec4<f32>(in_up(clamp(r, vec2<f32>(0.0), vec2<f32>(1.0))).rgb * f * f * m.x, 1.0);
    }
    c = over(c, in_up(clamp(p, vec2<f32>(0.0), vec2<f32>(1.0))), m.x * m.y);
    let wl = 0.03 + 0.12 * shut;
    let shadow = (1.0 - smoothstep(0.0, wl, x - left)) + (1.0 - smoothstep(0.0, wl, right - x));
    return dim(c, 1.0 - 0.7 * shut * params.shading * 0.02 * min(shadow, 1.0));
}

fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let q = vec2<f32>(uv.x, 1.0 - uv.y);
    let w = aspect();
    let x = q.x * w;
    let eye = max(w, 1.0);
    let swing = smoothstep(0.0, 1.0, progress);
    let shut = 1.0 - swing;
    let a = min(atan(2.0 * eye / w) + 0.1, 0.5 * PI) * swing;
    let dolly = 1.0 - pow(1.0 - progress, 3.0) * (1.0 + 0.5 * progress);
    let hw = 0.5 * w;
    let front = hw * vec2<f32>(cos(a), -sin(a));
    let thick = 0.05 * w * swing * (1.0 - smoothstep(0.8, 1.0, swing));
    let edge = project(front, w, eye);
    let back = project(front + thick * vec2<f32>(sin(a), cos(a)), w, eye);
    let inside = room(q, x, back, w - back, shut, dolly);

    let left = x < hw;
    let lx = select(w - x, x, left);
    let aa = 1.5 / frame.size.y * min(1.0, 20.0 * min(a, shut)) + 1e-6;
    if (lx > back + aa && lx > edge + aa) { return inside; }
    let hit = leaf_hit(lx, w, eye, a);
    let s = clamp(hit.y, 0.0, hw);
    let v = 0.5 + (q.y - 0.5) * hit.x;
    let vin = clamp(v, 0.0, 1.0);
    let tall = smoothstep(-0.002, 0.002, v) * smoothstep(-0.002, 0.002, 1.0 - v);
    let k = params.shading * 0.02;
    let leaf = dim(out_up(vec2<f32>(select(1.0 - s / w, s / w, left), vin)), 1.0 - k * (0.5 * (1.0 - cos(a)) + 0.25 * sin(a) * s / hw));
    // The door's thickness catches the room's light.
    let rim = out_up(vec2<f32>(select(0.501, 0.499, left), vin));
    let side = vec4<f32>(from_display(clamp(to_display(rim.rgb), vec3<f32>(0.0), vec3<f32>(1.0)) * 0.45 + 0.12), rim.a);
    let c = over(inside, side, smoothstep(-aa, aa, back - lx) * tall);
    return over(c, leaf, smoothstep(-aa, aa, edge - lx) * tall);
}
