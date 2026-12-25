struct Params { distance: f32, tilt: f32 }

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

// 3D phone spin: the outgoing shot shrinks onto a phone, which spins half
// about - glass, metal wall and all - and shows the incoming shot on its
// other face before it fills the frame.
/// How wide the frame is, in frame heights: every length here is in heights.
fn wide() -> f32 {
    return frame.size.x / max(frame.size.y, 1.0);
}

/// Distance to a box of half size `b` with corners rounded by `r`.
fn rbox(p: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
    let q = abs(p) - b + vec2<f32>(r);
    return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

/// How much of a pixel lies inside a shape `d` away, `w` the softness.
fn cover(d: f32, w: f32) -> f32 {
    return clamp(0.5 - d / max(w, 1e-5), 0.0, 1.0);
}

/// 0 to 1 as `x` goes from `a` to `b`, easing at both ends.
fn ramp(a: f32, b: f32, x: f32) -> f32 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

/// 0 to 1 like a sprung weight: past the end a little, then to rest.
fn spring(x: f32) -> f32 {
    let t = clamp(x, 0.0, 1.0);
    return 1.0 - (1.0 - t) * exp(-4.2 * t) * (cos(7.0 * t) + 0.74 * sin(7.0 * t));
}

/// The turn a pixel gives its ring of taps: a fine even dither.
fn dither(uv: vec2<f32>) -> f32 {
    let q = floor(uv * frame.size);
    return fract(52.9829189 * fract(dot(q, vec2<f32>(0.06711056, 0.00583715))));
}

/// Where tap `i` of `n` falls on a disc of radius 1, turned by `turn`.
fn tap(i: i32, n: i32, turn: f32) -> vec2<f32> {
    let a = f32(i) * 2.39996323 + turn * 6.2831853;
    return vec2<f32>(cos(a), sin(a)) * sqrt((f32(i) + 0.5) / f32(n));
}

const CAMERA: f32 = 1.6;
/// Half the size of the phone's screen when it stands back: the frame's own
/// shape, held to a phone's where the frame is squarer than one.
fn screen_half(height: f32) -> vec2<f32> {
    let a = wide();
    if (a <= 1.05) {
        return vec2<f32>(height * clamp(a, 0.42, 0.5625), height);
    }
    let w = min(a * 0.5, 0.95) * height / 0.5;
    return vec2<f32>(w, w / max(a, 1.7));
}

/// Where on a picture a point of a screen of half size `h` looks, the
/// picture covering the screen.
fn on_screen(q: vec2<f32>, h: vec2<f32>) -> vec2<f32> {
    let half = vec2<f32>(wide() * 0.5, 0.5);
    let scale = max(h.x / half.x, h.y / half.y);
    return clamp(q / scale / vec2<f32>(wide(), 1.0) + vec2<f32>(0.5), vec2<f32>(0.0), vec2<f32>(1.0));
}

/// Studio light on polished metal facing `n`: soft boxes left, right and above.
fn metal(n: vec2<f32>) -> vec3<f32> {
    let a = n.x * 0.8 - n.y * 0.6;
    let strip = pow(max(a, 0.0), 6.0) * 0.9 + pow(max(-a, 0.0), 14.0) * 0.5;
    let floor_light = 0.10 + 0.12 * (0.5 - 0.5 * n.y);
    return vec3<f32>(0.93, 0.96, 1.0) * (floor_light + strip);
}
/// What a ray met of the phone: `at` on its face or wall, `face` 1 the
/// front, -1 the back, 0 the wall; `n` the wall's normal; `d` how far the
/// ray passed outside, zero or less where it hit.
struct Met { at: vec2<f32>, face: f32, n: vec2<f32>, d: f32, away: vec3<f32> }

/// The ray through `p` of the frame against a slab phone of half size `b`,
/// corners `r`, half thickness `h`, its near face where the frame is, turned
/// by `yaw` and `pitch` before a camera `CAMERA` heights away.
fn meet(p: vec2<f32>, b: vec2<f32>, r: f32, h: f32, yaw: f32, pitch: f32) -> Met {
    let cy = cos(yaw);
    let sy = sin(yaw);
    let cp = cos(pitch);
    let sp = sin(pitch);
    // The ray in the phone's own axes: turned back by pitch, then by yaw.
    let o1 = vec3<f32>(0.0, CAMERA * sp, -CAMERA * cp);
    let d1 = vec3<f32>(p.x, p.y * cp - CAMERA * sp, p.y * sp + CAMERA * cp);
    let o = vec3<f32>(o1.x * cy - o1.z * sy, o1.y, o1.x * sy + o1.z * cy);
    let v = vec3<f32>(d1.x * cy - d1.z * sy, d1.y, d1.x * sy + d1.z * cy);
    let vz = select(v.z, select(-1e-4, 1e-4, v.z >= 0.0), abs(v.z) < 1e-4);
    let ta = (-h - o.z) / vz;
    let tb = (h - o.z) / vz;
    let near = min(ta, tb);
    let far = max(ta, tb);
    var met: Met;
    met.away = v;
    met.at = o.xy + v.xy * near;
    met.face = select(-1.0, 1.0, vz > 0.0);
    met.n = vec2<f32>(0.0);
    met.d = rbox(met.at, b, r);
    if (met.d <= 0.0) {
        return met;
    }
    // Past the face: along the ray between the two planes, to the wall.
    let speed = max(length(v.xy), 1e-4);
    var t = near;
    var least = met.d;
    for (var i = 0; i < 14; i++) {
        let q = o.xy + v.xy * min(t, far);
        let d = rbox(q, b, r);
        least = min(least, d);
        if (d < 2e-4 || t >= far) {
            break;
        }
        t += d / speed;
    }
    let q = o.xy + v.xy * min(t, far);
    let e = vec2<f32>(1e-3, 0.0);
    met.n = normalize(vec2<f32>(
        rbox(q + e.xy, b, r) - rbox(q - e.xy, b, r),
        rbox(q + e.yx, b, r) - rbox(q - e.yx, b, r)) + vec2<f32>(1e-6));
    met.at = vec2<f32>((o.z + vz * min(t, far)) / max(h, 1e-5), 0.0);
    met.face = 0.0;
    // A hit is well inside; a near miss fades out over a pixel.
    met.d = select(least, -1.0, least < 6e-4);
    return met;
}
/// The phone's front at `q`: `picture` on its screen, black glass round it
/// and a bright bevel at the rim. `bezel` 0 is a bare picture.
fn front(q: vec2<f32>, h: vec2<f32>, corner: f32, bezel: f32, px: f32, picture: vec3<f32>) -> vec3<f32> {
    let edge = rbox(q, h + vec2<f32>(bezel), corner + bezel);
    let e = vec2<f32>(0.002, 0.0);
    let n = vec2<f32>(rbox(q + e.xy, h, corner) - rbox(q - e.xy, h, corner), rbox(q + e.yx, h, corner) - rbox(q - e.yx, h, corner));
    let rim = metal(normalize(n + vec2<f32>(1e-6))) + vec3<f32>(0.05);
    let glass = vec3<f32>(0.004, 0.0045, 0.006);
    var c = mix(rim, glass, cover(edge + bezel * 0.32, px * 1.5));
    // The speaker: a slit in the glass over the screen.
    let slit = rbox(q + vec2<f32>(0.0, h.y + bezel * 0.36), vec2<f32>(h.x * 0.16, bezel * 0.07), bezel * 0.07);
    c = mix(c, vec3<f32>(0.03), cover(slit, px) * step(1e-4, bezel));
    return mix(c, picture, cover(rbox(q, h, corner), px));
}

fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    // Either end is its own picture, to the last pixel.
    if (progress <= 0.0) {
        return from_at(uv);
    }
    if (progress >= 1.0) {
        return to_at(uv);
    }
    let a = wide();
    let px = 1.0 / frame.size.y;
    let p = (uv - vec2<f32>(0.5)) * vec2<f32>(a, 1.0);
    let away = ramp(0.0, 0.34, progress) * (1.0 - ramp(0.66, 1.0, progress));
    let half = vec2<f32>(a * 0.5, 0.5);
    let small = screen_half(mix(0.4, 0.25, params.distance / 100.0));
    let h = half * pow(small / half, vec2<f32>(away));
    let least = min(small.x, small.y);
    let bezel = least * 0.08 * smoothstep(0.0, 0.25, away);
    let corner = least * 0.2 * smoothstep(0.0, 0.4, away);
    let thick = least * 0.085 * smoothstep(0.0, 0.5, away);

    let turned = ramp(0.14, 0.86, progress);
    let yaw = 3.14159265 * turned;
    let pitch = -0.32 * params.tilt / 100.0 * away * sin(progress * 5.2 + 0.4);
    let body = h + vec2<f32>(bezel);
    let met = meet(p, body, corner + bezel, thick, yaw, pitch);
    let inside = cover(met.d, px * 1.6);
    let edge_on = sin(yaw);

    var c = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    if (inside < 1.0) {
        let turn = dither(uv);
        let other = smoothstep(0.4, 0.6, progress);
        for (var i = 0; i < 14; i++) {
            let at = clamp((uv - vec2<f32>(0.5)) * 0.75 + vec2<f32>(0.5 + 0.1 * (turned - 0.5), 0.5) + tap(i, 14, turn) * 0.11 / vec2<f32>(a, 1.0), vec2<f32>(0.0), vec2<f32>(1.0));
            if ((f32(i) + 0.5) / 14.0 < other) {
                c += to_at(at);
            } else {
                c += from_at(at);
            }
        }
        c = vec4<f32>(saturation(c.rgb / 14.0, 1.45), 1.0);
        let fall = 1.0 - smoothstep(0.1, 0.8, length(p / max(vec2<f32>(a, 1.0), vec2<f32>(0.7))));
        let slim = vec2<f32>(mix(body.x, thick, edge_on), body.y);
        let near = max(rbox(p, slim, min(corner, slim.x)), 0.0);
        let shadow = exp(-max(rbox(p - vec2<f32>(0.0, 0.04), slim, min(corner, slim.x)), 0.0) * 16.0);
        c = vec4<f32>(c.rgb * (0.14 + 0.32 * fall + 0.4 * exp(-near * 7.0)) * (1.0 - 0.6 * shadow), 1.0);
    }
    if (inside > 0.0) {
        var face: vec4<f32>;
        if (met.face == 0.0) {
            // The wall: brushed metal, a seam each side and lights sliding by.
            let facing = met.n.x * cos(yaw) + 0.25;
            let light = metal(vec2<f32>(facing, met.n.y)) + vec3<f32>(0.55) * sq(max(1.0 - abs(met.at.x), 0.0)) * (0.4 + 0.6 * edge_on);
            let seam = 1.0 - 0.75 * (1.0 - smoothstep(0.0, 0.12, abs(abs(met.at.x) - 0.78)));
            face = vec4<f32>(light * seam * 0.6, 1.0);
        } else {
            let q = vec2<f32>(met.at.x * met.face, met.at.y);
            let at = on_screen(q, h);
            var pic: vec4<f32>;
            if (met.face > 0.0) {
                pic = from_at(at);
            } else {
                pic = to_at(at);
            }
            // The glass takes the room's light more the more it turns away.
            let graze = pow(clamp(edge_on, 0.0, 1.0), 3.0);
            let band = 1.0 - smoothstep(0.0, 0.16, abs(q.x * 0.9 + q.y * 0.4 - (0.5 - turned) * 1.6));
            let light = pic.rgb * (1.0 - 0.55 * graze) + vec3<f32>(0.75, 0.85, 1.0) * away * (band * 0.16 * smoothstep(0.02, 0.3, edge_on) + graze * 0.07);
            let grain = 1.6 / max(abs(cos(yaw)), 0.25);
            face = vec4<f32>(front(q, h, corner, bezel, px * grain, light), mix(1.0, pic.a, cover(rbox(q, h, corner), px)));
        }
        c = mix(c, face, inside);
    }
    return c;
}
