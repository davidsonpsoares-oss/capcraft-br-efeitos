struct Params { amount: f32, glow: f32, darken: f32, speed: f32 }

// Neon glow. `line` finds the picture's outlines and paints each with the
// colour flowing past it; `across` and `down` spread that light; the last
// pass sets white-hot tubes and their glow on the darkened picture.
/// How wide the frame is, in frame heights: every length here is in heights.
fn wide() -> f32 {
    return frame.size.x / max(frame.size.y, 1.0);
}

/// `v` turned by `a` radians.
fn spin(v: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

/// Smooth noise in 0..1, a hill or a hollow to each unit of `p`.
fn hills(p: vec2<f32>, seed: f32) -> f32 {
    let cell = floor(p);
    let f = p - cell;
    let u = f * f * f * (f * (f * 6.0 - vec2<f32>(15.0)) + vec2<f32>(10.0));
    let top = mix(hash(cell, seed), hash(cell + vec2<f32>(1.0, 0.0), seed), u.x);
    let foot = mix(hash(cell + vec2<f32>(0.0, 1.0), seed), hash(cell + vec2<f32>(1.0, 1.0), seed), u.x);
    return mix(top, foot, u.y);
}

/// Three sizes of `hills` over each other, in 0..1.
fn cloudy(p: vec2<f32>, seed: f32) -> f32 {
    let q = vec2<f32>(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
    let r = vec2<f32>(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8);
    return hills(p, seed) * 0.55 + hills(q * 2.07, seed + 1.0) * 0.29 + hills(r * 4.21, seed + 2.0) * 0.16;
}

/// The light a colour knob stands for: 50 the house's cyan, and the rest of
/// the wheel to either side.
fn tinted(knob: f32) -> vec3<f32> {
    let hue = fract(0.515 + (knob - 50.0) / 100.0);
    let ring = clamp(abs(fract(vec3<f32>(hue) + vec3<f32>(0.0, 0.6667, 0.3333)) * 6.0 - vec3<f32>(3.0)) - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0));
    return ring * ring * 0.97 + vec3<f32>(0.03);
}

/// How far the look has taken hold at `amount` of 1: an eased climb, since
/// light mixed evenly would leave a bright day showing through a night.
fn taken(amount: f32) -> f32 {
    let left = 1.0 - clamp(amount, 0.0, 1.0);
    return 1.0 - left * left * left;
}

/// The picture at night: its light held to `level`, its darks darker still,
/// its colour half gone and what is left leaning to `lean`.
fn night(rgb: vec3<f32>, level: f32, lean: vec3<f32>) -> vec3<f32> {
    let l = max(luma(rgb), 0.0);
    let deep = l * sqrt(l / (l + 0.35)) / (1.0 + 0.4 * l);
    let grey = saturation(rgb, 0.7) / max(l, 1e-4);
    return max(grey, vec3<f32>(0.0)) * deep * level * mix(vec3<f32>(1.0), lean, 0.6);
}

/// The colour of the tubes at `uv`: a rainbow turning about the frame.
fn flowing(uv: vec2<f32>) -> vec3<f32> {
    let p = (uv - vec2<f32>(0.5)) * vec2<f32>(wide(), 1.0);
    let hue = fract(atan2(p.y, p.x) / 6.2831853 + 0.25 * length(p) + frame.time * (0.02 + 0.3 * params.speed / 100.0));
    let ring = clamp(abs(fract(vec3<f32>(hue) + vec3<f32>(0.0, 0.6667, 0.3333)) * 6.0 - vec3<f32>(3.0)) - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0));
    // Blues are dark light: lifted, so the ring glows evenly.
    return ring * ring * (1.0 + 0.5 * ring.b) + vec3<f32>(0.02, 0.03, 0.06);
}

fn shade(uv: vec2<f32>) -> vec3<f32> {
    return to_display(clamp(sample(uv).rgb, vec3<f32>(0.0), vec3<f32>(1.0)));
}

fn line(uv: vec2<f32>) -> vec4<f32> {
    let d = 0.0032;
    let x = vec2<f32>(d / wide(), 0.0);
    let y = vec2<f32>(0.0, d);
    let nw = shade(uv - x - y);
    let ne = shade(uv + x - y);
    let sw = shade(uv - x + y);
    let se = shade(uv + x + y);
    let n = shade(uv - y * 1.4);
    let s = shade(uv + y * 1.4);
    let w = shade(uv - x * 1.4);
    let e = shade(uv + x * 1.4);
    let gx = (ne + 1.4 * e + se) - (nw + 1.4 * w + sw);
    let gy = (sw + 1.4 * s + se) - (nw + 1.4 * n + ne);
    let g = sqrt(gx * gx + gy * gy);
    let edge = max(max(g.r, g.g), g.b) * 0.65 + dot(g, vec3<f32>(0.2));
    let lit = smoothstep(0.75, 1.9, edge);
    return vec4<f32>(flowing(uv) * lit, lit);
}

fn across(uv: vec2<f32>) -> vec4<f32> {
    let reach = 0.02 + 0.05 * params.glow / 100.0;
    var sum = vec4<f32>(0.0);
    var all = 0.0;
    for (var i = -7; i <= 7; i++) {
        let x = f32(i) / 7.0;
        let w = exp(-abs(x) * 3.4);
        sum += line_at(uv + vec2<f32>(x * reach / wide(), 0.0)) * w;
        all += w;
    }
    return sum / all;
}

fn down(uv: vec2<f32>) -> vec4<f32> {
    let reach = 0.02 + 0.05 * params.glow / 100.0;
    var sum = vec4<f32>(0.0);
    var all = 0.0;
    for (var i = -7; i <= 7; i++) {
        let y = f32(i) / 7.0;
        let w = exp(-abs(y) * 3.4);
        sum += across_at(uv + vec2<f32>(0.0, y * reach)) * w;
        all += w;
    }
    return sum / all;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let k = taken(params.amount / 100.0);
    let base = sample(uv);
    let tube = line_at(uv);
    let halo = down_at(uv);
    let dusk = params.darken / 100.0;
    // A slow breath, and the least of a flicker.
    let hum = 0.94 + 0.06 * sin(frame.time * 5.0) * sin(frame.time * 1.7);
    var c = mix(base.rgb, night(base.rgb, 0.03, vec3<f32>(0.6, 0.95, 1.3)), taken(dusk));
    // The light of the tubes falls on the picture too.
    c += halo.rgb * (0.1 + 0.9 * min(base.rgb, vec3<f32>(1.5))) * params.glow / 100.0 * hum;
    let core = smoothstep(0.35, 0.95, tube.a);
    c += tube.rgb * 1.5 * hum + vec3<f32>(0.75) * core * core * hum;
    c += halo.rgb * (0.4 + 1.1 * params.glow / 100.0) * hum;
    return vec4<f32>(mix(base.rgb, c, k), base.a);
}
