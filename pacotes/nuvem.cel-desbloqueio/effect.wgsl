struct Params { blur: f32, depth: f32 }

/// A colour carrying its own cover, to be summed.
fn weighed(c: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(c.rgb * c.a, c.a);
}

/// The mean of `n` colours summed that way.
fn settled(sum: vec4<f32>, n: f32) -> vec4<f32> {
    return vec4<f32>(sum.rgb / max(sum.a, 1e-5), sum.a / n);
}

// Unlock: the outgoing shot frosts over as a lock screen, a padlock springs
// open on it, and the sheet of glass is flicked up off the incoming shot,
// which comes forward from behind.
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

/// The padlock at `q`, about 1 high: its coverage, the shackle lifted by `up`.
fn padlock(q: vec2<f32>, up: f32, w: f32) -> f32 {
    let body = rbox(q - vec2<f32>(0.0, 0.2), vec2<f32>(0.34, 0.27), 0.09);
    let hole = length(q - vec2<f32>(0.0, 0.2)) - 0.065;
    let s = q - vec2<f32>(0.0, -0.1 - 0.12 * up);
    // An arch and its two legs, the right one short once it is free.
    let arch = abs(length(vec2<f32>(s.x, min(s.y, 0.0))) - 0.21) - 0.05;
    let leg = max(abs(abs(s.x) - 0.21) - 0.05, max(-s.y, s.y - select(0.26, 0.05, s.x > 0.0 && up > 0.02)));
    let ring = select(arch, leg, s.y > 0.0);
    return max(cover(body, w) * (1.0 - cover(hole, w)), cover(ring, w));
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
    let frost = ramp(0.0, 0.3, progress);
    let flick = clamp((progress - 0.36) / 0.64, 0.0, 1.0);
    // The sheet leaves like a flick: quick away, settling as it goes.
    let gone = ramp(0.0, 1.0, pow(flick, 0.85)) * 1.12;
    let q = vec2<f32>((uv.x - 0.5) * a, uv.y + gone);
    let corner = 0.07 * smoothstep(0.0, 0.12, gone);
    let sheet = rbox(q - vec2<f32>(0.0, 0.5), vec2<f32>(a * 0.5, 0.5), corner);
    // Only the foot is ever seen: the sides and head are the frame's own.
    let d = select(sheet, max(sheet, q.y - 1.0), corner > 0.0);
    let on = select(cover(d, px * 1.5), 1.0, flick <= 0.0) * (1.0 - step(1.0, progress));
    let turn = dither(uv);

    var under = vec4<f32>(0.0);
    if (on < 1.0) {
        let come = 1.0 - pow(1.0 - flick, 3.0);
        let deep = params.depth / 100.0 * (1.0 - come);
        let at = (uv - vec2<f32>(0.5)) * (1.0 - 0.28 * deep) + vec2<f32>(0.5);
        let soft = deep * 0.03;
        for (var i = 0; i < 12; i++) {
            under += weighed(to_at(clamp(at + tap(i, 12, turn) * soft / vec2<f32>(a, 1.0), vec2<f32>(0.0), vec2<f32>(1.0))));
        }
        under = settled(under, 12.0);
        let shade = 0.65 * exp(-max(d, 0.0) * 9.0) * (1.0 - ramp(0.7, 1.0, flick));
        under = vec4<f32>(under.rgb * (1.0 - 0.55 * deep) * (1.0 - shade), under.a);
    }
    if (on <= 0.0) {
        return under;
    }

    // The glass: the shot behind it blurred, cooled and lit from above.
    let at = vec2<f32>(uv.x, q.y);
    var c = vec4<f32>(0.0);
    let reach = frost * params.blur / 100.0 * 0.075;
    // Near its foot the sheet is a thick lens, and bends what is behind.
    let lip = (1.0 - smoothstep(0.0, 0.05, -d)) * smoothstep(0.0, 0.1, gone);
    let bent = at - vec2<f32>(0.0, 0.06 * lip * lip);
    for (var i = 0; i < 14; i++) {
        c += weighed(from_at(clamp(bent + tap(i, 14, turn) * reach / vec2<f32>(a, 1.0), vec2<f32>(0.0), vec2<f32>(1.0))));
    }
    c = settled(c, 14.0);
    // Frosted, the glass covers what is clear too, and that lends it no light.
    let whole = mix(c.a, 1.0, frost);
    var g = c.rgb * (c.a / max(whole, 1e-5)) * mix(1.0, 0.55, frost) + vec3<f32>(0.02, 0.025, 0.035) * frost;
    g *= 1.0 + 0.35 * frost * (0.5 - at.y);

    let small = min(a, 0.7);
    let shown = smoothstep(0.35, 1.0, frost);
    let up = spring(clamp((progress - 0.24) / 0.16, 0.0, 1.0));
    let size = small * 0.17 * mix(0.6, 1.0, spring(clamp(progress / 0.3, 0.0, 1.0)));
    let lock_at = vec2<f32>(q.x, at.y - 0.2) / size;
    let w = px / size * 1.5;
    // A round of clearer glass for the padlock to sit on.
    let disc = length(lock_at) - 0.95;
    g = mix(g, g * 1.25 + vec3<f32>(0.05), cover(disc, w) * shown);
    g += vec3<f32>(0.4) * cover(abs(disc + 0.02) - 0.012, w) * shown * (0.3 + 0.7 * (1.0 - smoothstep(-0.9, 0.6, lock_at.y)));
    g = mix(g, vec3<f32>(0.95), padlock(lock_at * 1.25 + vec2<f32>(0.0, 0.02), up, w * 1.25) * shown);
    // The bar a thumb flicks up, and two chevrons urging it.
    let bar = rbox(vec2<f32>(q.x, at.y - 0.967), vec2<f32>(small * 0.17, 0.0036), 0.0036);
    g = mix(g, vec3<f32>(0.95), cover(bar, px * 1.5) * shown);
    for (var i = 0; i < 2; i++) {
        let y = at.y - 0.9 - 0.022 * f32(i);
        let v = max(abs(y + 0.008 - abs(q.x) * 0.45) - 0.0022, abs(q.x) - 0.026);
        g = mix(g, vec3<f32>(0.95), cover(v, px * 1.5) * shown * (0.85 - 0.45 * f32(i)));
    }
    // The bright cut edge at its foot.
    g += vec3<f32>(0.9, 0.96, 1.0) * (1.0 - smoothstep(0.0, 0.006, abs(d + 0.003))) * 0.75 * smoothstep(0.0, 0.05, gone);
    return mix(under, vec4<f32>(g, whole), on);
}
