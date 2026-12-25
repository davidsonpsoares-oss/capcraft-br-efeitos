// After "LiquidFill" by gre, from gl-transitions (MIT). See origem.json.
struct Params { waves: f32, refraction: f32, bubbles: f32 }

const PI: f32 = 3.14159265;

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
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

const LINE: f32 = 0.006;
const CELL: f32 = 0.08;

// The surface's height across the frame: a slosh from side to side and a
// smaller wave running along it.
fn surface(x: f32, t: f32) -> f32 {
    let k = PI * 1.4;
    return 0.6 * cos(k * x) * cos(8.168 * t) + 0.4 * sin(1.7 * k * x - 9.0 * t + 1.3);
}

// The incoming shot rises like liquid filling a glass: waves, a bright line
// along the surface, the picture bent just under it, bubbles.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let t = progress;
    let p = vec2<f32>((uv.x - 0.5) * ratio, 0.5 - uv.y);
    let stir = sin(PI * t);
    let amp = params.waves * 0.0012;
    let aa = 1.0 / frame.size.y;
    let margin = amp + 0.03;
    let mean = mix(-0.5 - margin, 0.5 + margin, mix(t, smoothstep(0.0, 1.0, t), 0.5));
    let rough = amp * (0.35 + 0.65 * stir);
    let across = p.x / (0.5 * max(ratio, 0.8));
    let depth = mean + rough * surface(across, t) - p.y;
    let m = smoothstep(-aa, aa, depth);

    // A second, paler wave runs behind the first.
    let behind = mean + 0.022 * stir + rough * surface(across * 1.3 + 0.9, t + 0.21) - p.y;
    var a = from_at(uv);
    let veil = smoothstep(-aa, aa, behind) * stir;
    a = vec4<f32>(lit(a.rgb, vec3<f32>(0.25, 0.32, 0.38) * veil), a.a);
    if (m <= 0.0) { return a; }

    let bend = params.refraction * 0.0008 * stir * exp(-max(depth, 0.0) / 0.09);
    let offset = bend * vec2<f32>(cos(13.0 * p.x + 5.0 * t), -sin(18.0 * p.x - 7.0 * t));
    let b = to_at(mirrored(uv + offset / vec2<f32>(ratio, 1.0)));

    var glow = 0.0;
    let bq = vec2<f32>(p.x, p.y - mean - 0.5 * t) / CELL;
    let cell = floor(bq) + 0.5;
    let pick = hash(cell, 7.0);
    let r = (0.12 + 0.18 * hash(cell, 3.0)) * stir;
    let px = aa / CELL;
    if (pick < params.bubbles * 0.006 && r > px) {
        var c = cell + (0.42 - r - px) * (vec2<f32>(hash(cell, 1.0), hash(cell, 9.0)) * 2.0 - 1.0);
        c.x += 0.08 * sin(6.0 * t + 6.28 * pick);
        let dist = length(bq - c);
        let rim = smoothstep(0.6 * r, 0.95 * r, dist) * (1.0 - smoothstep(r - px, r + px, dist));
        let glint = 1.0 - smoothstep(0.2 * r, 0.3 * r + px, length(bq - c - 0.45 * r * vec2<f32>(-0.7, 0.7)));
        glow = max(rim * 0.55, glint) * smoothstep(0.0, 0.05, depth) * stir;
    }
    var shine = 1.0 - smoothstep(LINE - aa, LINE + aa, abs(depth - LINE));
    shine += 0.35 * stir * exp(-max(depth, 0.0) / 0.03);
    let light = 0.8 * clamp(max(shine, glow), 0.0, 1.0) * smoothstep(0.0, 0.15, stir);
    return blend(a, vec4<f32>(lit(b.rgb, vec3<f32>(light)), b.a), m);
}
