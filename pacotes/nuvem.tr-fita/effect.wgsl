// After "VhsTracking" by gre, from gl-transitions (MIT). See origem.json.
struct Params { noise: f32, bleed: f32, wobble: f32 }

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

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
}

// `above`, `cover` of it there, laid over `below`.
fn over(below: vec4<f32>, above: vec4<f32>, cover: f32) -> vec4<f32> {
    let k = above.a * cover;
    let rest = below.a * (1.0 - k);
    return vec4<f32>((above.rgb * k + below.rgb * rest) / max(k + rest, 1e-5), k + rest);
}

const LINES: f32 = 220.0;
const TICKS: f32 = 40.0;
const BAND: f32 = 0.11;
const STRIP: f32 = 0.06;
const TAPS: i32 = 6;

fn tape(p: vec2<f32>, fresh: bool) -> vec4<f32> {
    let q = mirrored(p);
    if (fresh) { return in_up(q); }
    return out_up(q);
}

fn density(y: f32, centre: f32, half_height: f32, jitter: f32) -> f32 {
    return 1.0 - smoothstep(0.0, 1.0, abs(y - centre) / half_height + 0.35 * jitter);
}

// Old tape: bands of snow roll down and tear the lines round them, the colour
// smears, a strip jitters at the bottom, and the incoming shot is recorded
// over the outgoing one under the thickest band.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let q0 = vec2<f32>(uv.x, 1.0 - uv.y);
    let noise = params.noise * 0.01;
    let wobble = params.wobble * 0.01;
    let env = smoothstep(0.0, 1.0, 2.5 * (1.0 - abs(2.0 * progress - 1.0)));
    let flash = smoothstep(0.0, 1.0, 1.0 - abs(progress - 0.5) / 0.04);
    let tick = floor(progress * TICKS) + 1.0;
    let row = floor(q0.y * LINES) + 1.0;
    let jitter = hash(vec2<f32>(row, tick), 7.0) - 0.5;

    let c0 = mix(1.0 + 1.2 * BAND, -1.2 * BAND, progress);
    let fresh = q0.y > c0 + 0.8 * BAND * jitter;
    var dens = density(q0.y, c0, BAND, jitter);
    var tear = 1.0 - smoothstep(0.0, 1.0, abs(q0.y - c0) / (2.5 * BAND));
    for (var i = 1; i < 3; i++) {
        let k = f32(i);
        let w = BAND * (0.35 + 0.2 * k * 0.4);
        let cy = -w + (1.0 + 2.0 * w) * fract(0.37 * k + 0.2 - (1.3 + 0.9 * k) * progress);
        dens = max(dens, 0.6 * density(q0.y, cy, w, jitter));
        tear = max(tear, 0.5 * (1.0 - smoothstep(0.0, 1.0, abs(q0.y - cy) / (2.5 * w))));
    }
    dens *= env;
    tear *= env;

    let row_tear = hash(vec2<f32>(floor(q0.y * LINES * 0.5) + 1.0, tick), 31.0) - 0.5;
    var dx = wobble * env * (0.006 * sin(q0.y * 7.0 + progress * 23.0) + 0.004 * jitter);
    dx += (0.3 + 0.7 * noise) * tear * 0.18 * row_tear;
    let strip = env * (1.0 - smoothstep(0.0, STRIP, q0.y));
    dx += strip * (0.03 + 0.06 * (1.0 - q0.y / STRIP)) * (0.6 + 0.8 * hash(vec2<f32>(tick, 1.0), 41.0));
    let q = vec2<f32>(q0.x + dx, q0.y);

    // Sharp light, smeared colour: what the tape keeps of a picture.
    let c = tape(q, fresh);
    let len = params.bleed * 0.01 * (0.02 + 0.05 * dens) * env;
    var avg = c.rgb;
    if (len > 0.0) {
        var sum = vec4<f32>(0.0);
        for (var i = 0; i < TAPS; i++) {
            let one = tape(q - vec2<f32>(len * (0.4 + (f32(i) + 0.5) / f32(TAPS)), 0.0), fresh);
            sum += vec4<f32>(one.rgb * one.a, one.a);
        }
        avg = sum.rgb / max(sum.a, 1e-5);
    }
    let weights = vec3<f32>(0.299, 0.587, 0.114);
    let sharp = to_display(c.rgb);
    let soft = to_display(avg);
    let light = dot(sharp, weights);
    let mixed = mix(sharp, vec3<f32>(light) + soft - dot(soft, weights), min(env * 4.0, 1.0));
    var rgb = mix(mixed, vec3<f32>(dot(mixed, weights)), 0.6 * dens);

    // Snow: short streaks along the lines, never lined up from one to the next.
    let cell = vec2<f32>(floor(q0.x * LINES * 0.3 * ratio + 40.0 * jitter) + 30.0, row);
    let amount = clamp(noise * max(1.3 * dens, 0.8 * strip) + 0.35 * flash, 0.0, 1.0);
    if (amount > 0.0) {
        let n = hash(cell, tick);
        var snow = smoothstep(1.0 - amount, 1.0 - 0.6 * amount, n) * (0.55 + 0.45 * hash(cell, tick + 50.0));
        let g = hash(vec2<f32>(floor(q0.x * LINES * ratio) + 1.0, row), tick + 100.0);
        snow = max(snow, 0.7 * smoothstep(1.0 - 0.4 * amount, 1.0, g));
        let group = floor(q0.y * LINES / 3.0) + 1.0;
        let drop = step(1.0 - 0.15 * flash, hash(vec2<f32>(group, floor(q0.x * 6.0 + 5.0 * hash(vec2<f32>(group, tick), 9.0)) + 1.0), tick));
        let speck = clamp((snow + drop * step(0.01, flash)) * min(10.0 * amount, 1.0) + 0.12 * flash, 0.0, 1.0);
        rgb *= 1.0 - 0.5 * step(g, 0.1 * amount);
        rgb = max(rgb, rgb + speck * (vec3<f32>(0.95) - rgb));
    }
    return vec4<f32>(from_display(rgb), c.a);
}
