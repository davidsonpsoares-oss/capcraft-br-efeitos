struct Params { distance: f32, tilt: f32 }

// Into the phone: the camera pulls back and the outgoing shot turns out to be
// playing on a phone; a swipe brings the incoming one up its screen, and the
// camera dives into it.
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
    let away = ramp(0.0, 0.42, progress) * (1.0 - ramp(0.6, 1.0, progress));
    let swipe = ramp(0.38, 0.66, progress);
    let half = vec2<f32>(a * 0.5, 0.5);
    let small = screen_half(mix(0.42, 0.27, params.distance / 100.0));
    // Sizes shrink by ratio, so the pull back and the dive keep one pace.
    let h = half * pow(small / half, vec2<f32>(away));
    let px = 1.0 / frame.size.y;
    let lean = params.tilt / 100.0 * away * sin((progress - 0.5) * 5.0 + 0.9);
    let p = (uv - vec2<f32>(0.5)) * vec2<f32>(a, 1.0);
    // A flat phone turned a little about its upright: the ray meets a plane.
    let yaw = lean * 0.75;
    let roll = lean * 0.16;
    let camera = 1.7;
    let t = camera / (camera * cos(yaw) + p.x * sin(yaw));
    let flat_at = vec2<f32>(p.x * t, p.y * (1.0 + (t * cos(yaw) - 1.0) + (1.0 - cos(yaw)) * t));
    let q = vec2<f32>(flat_at.x * cos(roll) + flat_at.y * sin(roll), flat_at.y * cos(roll) - flat_at.x * sin(roll));

    let least = min(small.x, small.y);
    let bezel = least * 0.085 * smoothstep(0.0, 0.25, away);
    let corner = least * 0.2 * smoothstep(0.0, 0.4, away);
    let body = rbox(q, h + vec2<f32>(bezel), corner + bezel);
    let inside = cover(body, px * 1.4);

    var c = vec4<f32>(0.0, 0.0, 0.0, 1.0);
    if (inside < 1.0) {
        // The room: the two shots, blurred, one giving way to the other.
        let turn = dither(uv);
        let zoom = 0.8 - 0.1 * away;
        for (var i = 0; i < 14; i++) {
            let at = clamp((uv - vec2<f32>(0.5)) * zoom + vec2<f32>(0.5) + tap(i, 14, turn) * 0.1 / vec2<f32>(a, 1.0), vec2<f32>(0.0), vec2<f32>(1.0));
            if ((f32(i) + 0.5) / 14.0 < swipe) {
                c += to_at(at);
            } else {
                c += from_at(at);
            }
        }
        c = vec4<f32>(saturation(c.rgb / 14.0, 1.45), 1.0);
        let fall = 1.0 - smoothstep(0.1, 0.75, length(p / max(vec2<f32>(a, 1.0), vec2<f32>(0.7))));
        let glow = exp(-max(body, 0.0) * 9.0);
        let shadow = exp(-max(rbox(q - vec2<f32>(0.015, 0.035), h + vec2<f32>(bezel), corner + bezel), 0.0) * 22.0);
        c = vec4<f32>(c.rgb * (0.16 + 0.3 * fall + 0.35 * glow) * (1.0 - 0.75 * shadow), 1.0);
    }
    if (inside > 0.0) {
        // The swipe: the incoming shot comes up under the outgoing one.
        let line = h.y * (1.0 - 2.0 * swipe);
        let push = vec2<f32>(0.0, 2.0 * h.y);
        var pic: vec4<f32>;
        if (q.y > line && swipe > 0.0) {
            pic = to_at(on_screen(q - push * (1.0 - swipe), h));
        } else {
            pic = from_at(on_screen(q + push * swipe, h));
        }
        let seam = smoothstep(0.0, 0.05, swipe) * (1.0 - smoothstep(0.95, 1.0, swipe));
        pic = vec4<f32>(pic.rgb * (1.0 - seam * 0.85 * (1.0 - smoothstep(px * 2.0, px * 5.0, abs(q.y - line)))), pic.a);
        let sheen = (1.0 - smoothstep(0.0, 0.05, abs(q.x * 0.8 + q.y * 0.35 - lean * 0.9 + 0.05) - 0.05)) * 0.05 * away;
        let light = pic.rgb + vec3<f32>(sheen);
        let face = front(q, h, corner, bezel, px * 1.4, light);
        c = mix(c, vec4<f32>(face, mix(1.0, pic.a, cover(rbox(q, h, corner), px))), inside);
    }
    return c;
}
