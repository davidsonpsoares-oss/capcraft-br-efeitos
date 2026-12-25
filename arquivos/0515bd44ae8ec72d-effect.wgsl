struct Params { bounce: f32, glass: f32 }

// Notification: a sheet of glass drops from the top carrying the incoming
// shot as its picture, rests with a bounce, then opens until the shot is the
// whole frame.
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
    let drop_raw = clamp(progress / 0.42, 0.0, 1.0);
    let drop = mix(ramp(0.0, 1.0, drop_raw), spring(pow(drop_raw, 1.2)), params.bounce / 100.0);
    let open = ramp(0.5, 1.0, progress);
    let small = min(a, 0.75);

    // The banner: under the top edge at rest, the frame itself once open.
    let rest = vec2<f32>(small * 0.46, small * 0.135);
    let rest_y = -0.5 + rest.y + 0.05;
    let high = -0.5 - rest.y * 1.6;
    let h = mix(rest, vec2<f32>(a * 0.5, 0.5), vec2<f32>(ramp(0.0, 0.85, open), open));
    let y = mix(mix(high, rest_y, drop), 0.0, open);
    let r = rest.y * 0.52 * (1.0 - smoothstep(0.9, 1.0, open));
    let q = p - vec2<f32>(0.0, y);
    let d = rbox(q, h, r);
    let on = select(cover(d, px * 1.5), 0.0, progress <= 0.0);

    // Its picture: a rounded square at the left that grows to fill it.
    let side = rest.y * 0.72;
    let wide_open = ramp(0.0, 0.62, open);
    let ph = mix(vec2<f32>(side), h, wide_open);
    let pc = mix(vec2<f32>(-rest.x + rest.y, 0.0), vec2<f32>(0.0), wide_open);
    let pq = q - pc;
    let pd = rbox(pq, ph, mix(side * 0.42, r, wide_open));
    let pic_on = cover(max(pd, d), px * 1.5) * step(1e-6, progress);

    var c = vec4<f32>(0.0);
    if (on < 1.0) {
        let hush = ramp(0.05, 0.4, progress);
        c = from_at((uv - vec2<f32>(0.5)) * (1.0 - 0.04 * open) + vec2<f32>(0.5));
        let shadow = exp(-max(rbox(q - vec2<f32>(0.0, 0.014), h, r), 0.0) * 24.0) * smoothstep(0.0, 0.2, drop_raw);
        c = vec4<f32>(c.rgb * (1.0 - 0.25 * hush - 0.45 * open) * (1.0 - 0.55 * shadow), c.a);
    }
    if (on > 0.0 && pic_on < 1.0) {
        // Glass: the shot behind blurred, bent at the rim and brightened.
        let turn = dither(uv);
        let rim = 1.0 - smoothstep(0.0, 0.03, -d);
        let bend = normalize(q / max(h, vec2<f32>(1e-3)) + vec2<f32>(1e-5)) * rim * rim * 0.05;
        let reach = 0.012 + params.glass / 100.0 * 0.06;
        var g = vec3<f32>(0.0);
        for (var i = 0; i < 12; i++) {
            g += from_at(clamp(uv + (tap(i, 12, turn) * reach - bend) / vec2<f32>(a, 1.0), vec2<f32>(0.0), vec2<f32>(1.0))).rgb;
        }
        g = g / 12.0;
        g = g * 0.5 + vec3<f32>(0.2, 0.21, 0.23) + vec3<f32>(0.07) * (1.0 - smoothstep(-h.y, h.y, q.y));
        // Plain bars where a message would be, and a dot for news.
        let left = -rest.x + rest.y * 2.1;
        let bar_h = rest.y * 0.105;
        let ink = vec3<f32>(0.02, 0.022, 0.03);
        let gone = 1.0 - smoothstep(0.0, 0.25, open);
        let one = rbox(q - vec2<f32>(left + rest.x * 0.36, -rest.y * 0.38), vec2<f32>(rest.x * 0.36, bar_h * 1.15), bar_h * 1.15);
        let two = rbox(q - vec2<f32>(left + rest.x * 0.56, rest.y * 0.05), vec2<f32>(rest.x * 0.56, bar_h * 0.85), bar_h * 0.85);
        let three = rbox(q - vec2<f32>(left + rest.x * 0.43, rest.y * 0.42), vec2<f32>(rest.x * 0.43, bar_h * 0.85), bar_h * 0.85);
        g = mix(g, ink, cover(one, px * 1.5) * 0.85 * gone);
        g = mix(g, ink, cover(min(two, three), px * 1.5) * 0.4 * gone);
        let dot_at = length(q - vec2<f32>(rest.x - rest.y * 0.42, -rest.y * 0.38)) - rest.y * 0.1;
        g = mix(g, vec3<f32>(0.02, 0.32, 1.0), cover(dot_at, px * 1.5) * gone);
        let lit = 0.35 + 0.65 * (1.0 - smoothstep(-1.0, 0.4, q.y / h.y));
        g += vec3<f32>(0.75) * (1.0 - smoothstep(0.0, 0.004, abs(d + 0.0025))) * lit * (1.0 - open);
        c = mix(c, vec4<f32>(g, 1.0), on);
    }
    if (pic_on > 0.0) {
        let look = max(ph.x / (a * 0.5), ph.y / 0.5);
        let pic = to_at(clamp(pq / look / vec2<f32>(a, 1.0) + vec2<f32>(0.5), vec2<f32>(0.0), vec2<f32>(1.0)));
        c = mix(c, pic, pic_on);
    }
    return c;
}
