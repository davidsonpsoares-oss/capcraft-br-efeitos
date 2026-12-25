// After "HoneyDrip" by gre, from gl-transitions (MIT). See origem.json.
struct Params { gloss: f32, amber: f32 }

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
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

// Light screened on in the display encoding, up to white and no further; what
// is already brighter than white stays as it was.
fn lit(rgb: vec3<f32>, light: vec3<f32>) -> vec3<f32> {
    let level = to_display(rgb);
    let room_left = 1.0 - clamp(level, vec3<f32>(0.0), vec3<f32>(1.0));
    return from_display(level + clamp(light, vec3<f32>(0.0), vec3<f32>(1.0)) * room_left);
}

const SNAP: f32 = 0.55;

fn melt(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn capsule(p: vec2<f32>, y0: f32, y1: f32, r: f32) -> f32 {
    return length(vec2<f32>(p.x, p.y - clamp(p.y, y0, y1))) - r;
}

// Widest low, narrowing towards the thread.
fn drop_at(p: vec2<f32>, d: vec3<f32>) -> f32 {
    var q = (p - vec2<f32>(0.0, d.x)) / d.yz;
    q.x /= 1.0 + 0.22 * clamp(q.y, -1.0, 1.0);
    return (length(q) - 1.0) * min(d.y, d.z);
}

// The honey's edge: `p` from the middle of the top; `b` the band's bottom,
// the ends of the upper and lower thread and its radius; `d` the drop.
fn honey(p: vec2<f32>, b: vec4<f32>, d: vec3<f32>, k: f32, kc: f32) -> f32 {
    let upper = melt(p.y - b.x, capsule(p, min(b.x + b.w, b.y), b.y, b.w), k);
    let lower = melt(capsule(p, b.z, d.x, b.w), drop_at(p, d), k);
    return melt(upper, lower, kc);
}

// The outgoing shot sags like honey from the top of the frame, gathers into
// one heavy drop on a thinning thread, and the thread snaps.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let half_w = 0.5 * ratio;
    let u = min(progress, SNAP) / SNAP;
    let s = u * (2.0 - u);
    let after = max(progress - SNAP, 0.0) / (1.0 - SNAP);
    let a_pre = mix(1.06, 0.2, s);
    let a = mix(a_pre, -0.12, smoothstep(0.0, 1.0, after * 1.25)) - a_pre * 0.25 * sin(after * 9.0) * exp(-after * 5.0);
    let rx = mix(half_w + 0.15, min(0.5 * half_w, 0.22), s);
    let ry = mix(0.55, min(1.25 * rx + 0.04, 0.3), s);
    let c0 = mix(0.58, 0.95 - ry, s * s);
    let fall = (1.06 - c0 + ry) * after * (0.15 + 0.85 * after);
    let c = c0 + fall;
    let rn = mix(half_w, 0.013, pow(s, 0.6)) * (1.0 + 0.6 * smoothstep(0.0, 1.0, after * 2.5));
    let k = mix(0.32, 0.09, s * s);
    let ys = mix(a_pre, c0 - ry, 0.45);
    let yu = mix(ys, a, smoothstep(0.0, 1.0, after * 3.0));
    let yl = mix(ys, c0 - 0.8 * ry, smoothstep(0.0, 1.0, after * 1.2)) + fall;
    let kc = k * (1.0 - smoothstep(0.0, 1.0, after * 12.0)) + 1e-4;
    let b = vec4<f32>(a, yu, yl, rn);
    let d = vec3<f32>(c, rx, ry);

    let p = vec2<f32>((uv.x - 0.5) * ratio, uv.y);
    let sd = honey(p, b, d, k, kc);
    let gloss = params.gloss * 0.01;
    let env = s * (1.0 - smoothstep(0.0, 1.0, after));
    let inside = clamp(0.5 - sd * frame.size.y * 0.5, 0.0, 1.0);
    let ground = dim(to_at(uv), 1.0 - 0.45 * env * exp(-max(sd, 0.0) * 16.0));
    if (inside <= 0.0) { return ground; }

    let h0 = 0.002;
    let g = vec2<f32>(
        honey(p + vec2<f32>(h0, 0.0), b, d, k, kc) - honey(p - vec2<f32>(h0, 0.0), b, d, k, kc),
        honey(p + vec2<f32>(0.0, h0), b, d, k, kc) - honey(p - vec2<f32>(0.0, h0), b, d, k, kc));
    // The picture keeps its order down the honey: the band, a sliver of it in
    // the thread, and the rest in the drop.
    let top = max(c - ry, a);
    let v_top = a_pre + 0.1 * (1.0 - a_pre) * clamp((top - a) / 0.1, 0.0, 1.0);
    var v = 0.0;
    if (p.y < a) {
        v = p.y + a_pre - a;
    } else if (p.y < top) {
        v = mix(a_pre, v_top, (p.y - a) / max(top - a, 1e-4));
    } else {
        v = mix(v_top, 1.0, clamp((p.y - top) / (c + ry - top), 0.0, 1.0));
    }
    // Each row is one span about the middle: close in on its half-width.
    var lo = 0.0;
    var hi = half_w;
    for (var i = 0; i < 8; i++) {
        let mid = 0.5 * (lo + hi);
        if (honey(vec2<f32>(mid, p.y), b, d, k, kc) < 0.0) { lo = mid; } else { hi = mid; }
    }
    let wb = 0.5 * (lo + hi);
    let w = mix(half_w, wb, smoothstep(a, a + 1.5 * k, p.y));
    let sx = clamp(p.x / max(mix(w, max(w, min(rx, half_w)), 0.6), 1e-3), -1.0, 1.0);

    let depth = clamp(-sd / clamp(0.6 * wb, 0.012, 0.18), 0.0, 1.0);
    let h = sqrt(depth * (2.0 - depth));
    let away = vec2<f32>(g.x * smoothstep(0.0, 0.3 * w + 1e-3, abs(p.x)), -g.y) / max(length(g), 1e-5);
    let n = normalize(vec3<f32>(away * (1.0 - depth) * s * gloss, mix(1.0, max(h, 0.05), s * gloss)));
    let src = vec2<f32>(0.5 + 0.5 * sx, v) - vec2<f32>(n.x, -n.y) * 0.03;
    let img = from_at(clamp(mix(uv, src, s), vec2<f32>(0.0), vec2<f32>(1.0)));

    let l = normalize(vec3<f32>(-0.4, 0.55, 0.73));
    let gleam = max(reflect(-l, n).z, 0.0);
    let bulk = smoothstep(0.02, 0.12, wb) * smoothstep(a, a + k, p.y);
    let glow = bulk * smoothstep(0.0, 0.3, depth) * (1.0 - smoothstep(0.3, 1.0, depth)) * max(dot(away, -l.xy), 0.0);
    let amt = gloss * s;
    let tone = vec3<f32>(1.0, 0.6, 0.18);
    var col = to_display(img.rgb) * mix(1.0, 1.0 + 0.45 * (dot(n, l) / l.z - 1.0), amt);
    col *= exp(-s * params.amber * 0.014 * (0.12 + depth * bulk) * vec3<f32>(0.0, 0.45, 1.2));
    col *= mix(vec3<f32>(1.0), vec3<f32>(0.55, 0.32, 0.1), 0.7 * amt * (1.0 - h) * (1.0 - h));
    let shine = amt * (1.2 * glow * tone + 0.9 * pow(gleam, 50.0) + 0.12 * pow(gleam, 8.0) * tone);
    return over(ground, vec4<f32>(lit(from_display(col), shine), img.a), inside);
}
