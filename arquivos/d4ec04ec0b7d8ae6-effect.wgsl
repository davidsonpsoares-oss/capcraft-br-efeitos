// After "Swap" by gre, from gl-transitions (MIT). See origem.json.
struct Params { reflection: f32, spread: f32, tilt: f32 }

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

const EYE: f32 = 1.6;

// The ray through the screen point `s` against a card at (x, z) turned by
// `yaw`: the ray's length, then the place on the card in the unit square.
fn card_hit(s: vec2<f32>, centre: vec2<f32>, yaw: f32, w: f32) -> vec3<f32> {
    let c = cos(yaw);
    let n = sin(yaw);
    let t = (centre.x * n + (EYE + centre.y) * c) / max(s.x * n + EYE * c, 1e-4);
    let u = (s.x * t - centre.x) * c - (EYE * (t - 1.0) - centre.y) * n;
    return vec3<f32>(t, u / w + 0.5, s.y * t + 0.5);
}

// How much of the card is there at a place on it, with soft edges.
fn cover(p: vec2<f32>, soft: vec2<f32>) -> f32 {
    let m = clamp(min(p, 1.0 - p) / soft + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
    return m.x * m.y;
}

fn card(below: vec4<f32>, h: vec3<f32>, incoming: bool, soft: vec2<f32>, light: f32) -> vec4<f32> {
    var c = below;
    let shine = params.reflection * 0.01;
    let r = vec2<f32>(h.y, -0.03 - h.z);
    let k = cover(r, soft);
    if (k > 0.0) {
        let q = clamp(r, vec2<f32>(0.0), vec2<f32>(1.0));
        let f = shine * (1.0 - q.y);
        var g = vec4<f32>(0.0);
        if (incoming) { g = in_up(q); } else { g = out_up(q); }
        c = over(c, vec4<f32>(dim(g, light * f).rgb, g.a), k * (1.0 - smoothstep(0.5, 1.0, q.y)));
    }
    let m = cover(h.yz, soft);
    if (m > 0.0) {
        let q = clamp(h.yz, vec2<f32>(0.0), vec2<f32>(1.0));
        var g = vec4<f32>(0.0);
        if (incoming) { g = in_up(q); } else { g = out_up(q); }
        c = over(c, dim(g, light), m);
    }
    return c;
}

// The two shots are cards on a carousel: the front one swings aside and to
// the back as the other comes round in front, over a polished floor.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let w = aspect();
    let s = vec2<f32>((uv.x - 0.5) * w, 0.5 - uv.y);
    let th = PI * smoothstep(0.0, 1.0, progress);
    let lift = sin(th);
    let far = 1.9;
    let reach = params.spread * 0.01 * w * lift;
    let yaw = params.tilt * 0.01 * lift;
    let za = far * 0.5 * (1.0 - cos(th));
    let zb = far * 0.5 * (1.0 + cos(th));
    let ha = card_hit(s, vec2<f32>(-reach, za), yaw, w);
    let hb = card_hit(s, vec2<f32>(reach, zb), -yaw, w);
    let px = 1.5 / frame.size.y * min(1.0, 8.0 * lift) + 1e-6;
    let la = 1.0 - 0.45 * za / far;
    let lb = 1.0 - 0.45 * zb / far;
    var c = VOID;
    if (progress < 0.5) {
        c = card(c, hb, true, vec2<f32>(px / w, px) * hb.x, lb);
        c = card(c, ha, false, vec2<f32>(px / w, px) * ha.x, la);
    } else {
        c = card(c, ha, false, vec2<f32>(px / w, px) * ha.x, la);
        c = card(c, hb, true, vec2<f32>(px / w, px) * hb.x, lb);
    }
    return c;
}
