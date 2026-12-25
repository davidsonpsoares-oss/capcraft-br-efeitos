// After "LightningRift" by gre, from gl-transitions (MIT). See origem.json.
struct Params { strikes: f32, jag: f32, glow: f32 }

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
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

fn roll_at(n: f32) -> f32 {
    return hash(vec2<f32>(n, 17.0), 1.0);
}

// Straight from one hashed value to the next: the kinks are what makes a bolt
// read as lightning.
fn zigzag(x: f32) -> f32 {
    let i = floor(x);
    return mix(roll_at(i), roll_at(i + 1.0), x - i) - 0.5;
}

fn bolt_x(y: f32, s: f32, x0: f32, fine: f32) -> f32 {
    let a = 0.4 + params.jag * 0.01;
    return x0 + (roll_at(s * 3.0 + 500.0) - 0.5) * 0.25 * (1.0 - y)
        + a * (0.07 * zigzag(y * 5.0 + s * 11.0) + fine * (0.03 * zigzag(y * 16.0 + s * 29.0) + 0.01 * zigzag(y * 47.0 + s * 71.0)));
}

// How far a point is from a bolt and its two forks, still striking downwards
// while it is young.
fn bolt(p: vec2<f32>, s: f32, x0: f32, age: f32, wide: f32) -> f32 {
    let tip = 1.02 - age * 22.0;
    let fine = 1.0 - wide;
    var d = max(abs(p.x - bolt_x(p.y, s, x0, fine)) * 0.8, tip - p.y);
    for (var k = 0; k < 2; k++) {
        let f = f32(k);
        let sk = s * 13.0 + f + 900.0;
        let yb = 0.8 - 0.33 * f - 0.1 * roll_at(sk);
        if (yb < tip) { continue; }
        let side = select(1.0, -1.0, roll_at(sk + 100.0) < 0.5);
        let th = side * (0.45 + 0.5 * roll_at(sk + 200.0));
        let dir = vec2<f32>(sin(th), -cos(th));
        let len = min(0.42 - 0.08 * f, (yb - tip) / cos(th));
        let q = p - vec2<f32>(bolt_x(yb, s, x0, fine), yb);
        let u = dot(q, dir);
        let v = dot(q, vec2<f32>(-dir.y, dir.x)) - (0.4 + params.jag * 0.01) * 0.05 * zigzag(u * 14.0 + sk * 5.0) * clamp(u * 8.0, 0.0, 1.0);
        d = min(d, length(vec2<f32>(max(-u, 0.0) + max(u - len, 0.0), v)) * 1.7 + 0.004);
    }
    return d;
}

// Bolts crack down one after another, white-hot slits with the incoming shot
// behind them, and the slits widen until they swallow the frame.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let p = vec2<f32>(uv.x * ratio, 1.0 - uv.y);
    let n = clamp(params.strikes, 1.0, 4.0);
    let x = clamp((progress - 0.3) / 0.7, 0.0, 1.0);
    let grow = x * x * (0.6 * ratio / n + 0.04 * ratio + 0.05);
    let wide = smoothstep(0.0, 0.08, grow);
    var e = 9.0;
    var heat = 0.0;
    for (var i = 0; i < 4; i++) {
        let k = f32(i);
        if (k >= n) { break; }
        // Three flashes at the most: a fourth bolt strikes with the third.
        let age = progress - (0.04 + 0.3 * min(k, 2.0) / max(min(n, 3.0) - 1.0, 1.0));
        if (age <= 0.0) { break; }
        // The middle first, then to either side of it.
        let slot = floor((n - 1.0) * 0.5) + select(-k * 0.5, (k + 1.0) * 0.5, (i & 1) == 1);
        let x0 = ratio * (slot + 0.5 + 0.4 * (roll_at(k + 40.0) - 0.5)) / n;
        let d = bolt(p, k + 1.0, x0, age, wide);
        let w = 0.003 + 0.022 * sqrt(age);
        e = min(e, d - w);
        let flicker = 0.75 + 0.15 * zigzag(age * 12.0 + k * 7.0 + 300.0);
        heat += smoothstep(0.0, 0.008, age) * exp(-age * 9.0) * flicker * (exp(-max(d - w, 0.0) * 22.0) + 0.16);
    }
    e -= grow;
    let fine = 1.2 / frame.size.y;
    let settle = smoothstep(0.9, 1.0, progress);
    let hole = max(1.0 - smoothstep(-fine, fine, e), settle);
    let ends = 1.0 - smoothstep(0.7, 0.95, progress);
    let glow = params.glow * 0.01;
    let rim = exp(-abs(e) * 200.0) + 0.45 * exp(-abs(e) * 28.0) * glow;
    let c = blend(from_at(uv), to_at(uv), hole);
    let blue = mix(vec3<f32>(0.42, 0.62, 1.0), vec3<f32>(0.93, 0.97, 1.0), clamp(rim, 0.0, 1.0));
    let light = blue * (rim * ends + heat * glow * 1.4);
    return vec4<f32>(lit(c.rgb, light), c.a);
}
