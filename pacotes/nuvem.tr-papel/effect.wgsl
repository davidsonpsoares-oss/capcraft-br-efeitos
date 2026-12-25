// After "PaperTear" by gre, from gl-transitions (MIT). See origem.json.
struct Params { roughness: f32, tilt: f32, shading: f32 }

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// The outgoing and the incoming picture with the height counted upwards.
fn out_up(p: vec2<f32>) -> vec4<f32> {
    return from_at(vec2<f32>(p.x, 1.0 - p.y));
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

const RIM: f32 = 0.013;

fn saw(x: f32) -> f32 {
    return abs(fract(x) - 0.5) - 0.25;
}

// Where the tear runs at a height: slow meanders, then sharp jags.
fn meander(y: f32) -> f32 {
    return 0.5 * aspect() + params.roughness * 0.0024 * (0.5 * sin(y * 4.7 + 1.3) + 0.25 * sin(y * 11.3 + 4.1));
}

fn tear_at(y: f32) -> f32 {
    return meander(y) + params.roughness * 0.0024 * (0.1 * sin(y * 29.0 + 0.7) + 0.35 * saw(y * 19.0 + sin(y * 7.0)) + 0.12 * saw(y * 47.0 + 0.6 * sin(y * 13.0)));
}

fn fibres(y: f32, seed: f32) -> f32 {
    return RIM * (0.7 + 0.3 * sin(y * 37.0 + seed) + 0.4 * saw(y * 83.0 + seed) + 0.25 * saw(y * 211.0 + seed));
}

// A torn half over `below`: past its torn edge the white fibres show.
fn torn(below: vec4<f32>, half_shot: vec4<f32>, e: f32, limit: f32, aa: f32) -> vec4<f32> {
    let grain = 0.93 + 0.05 * saw(e * 900.0);
    let paper = from_display(vec3<f32>(1.0, 0.98, 0.94) * grain);
    let c = vec4<f32>(mix(half_shot.rgb, paper, clamp(0.5 + e / aa, 0.0, 1.0)), half_shot.a);
    return over(below, c, clamp(0.5 - (e - limit) / aa, 0.0, 1.0));
}

// The outgoing shot tears in two down a ragged line, from the top, and the
// halves are pulled apart, their shadow on the incoming one.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let p = progress;
    let away = p * p * (0.5 * ratio + 0.16 + params.roughness * 0.0024);
    let lean = params.tilt * 0.004 * p * p * (3.0 - 2.0 * p);
    let fibre = smoothstep(0.0, 0.15, p);
    let aa = 1.2 / frame.size.y * fibre + 1e-6;
    let q = vec2<f32>(uv.x * ratio, 1.0 - uv.y);
    let l = q.x + away + lean * q.y;
    let r = ratio - q.x + away + lean * q.y;
    let el = l - tear_at(q.y);
    let er = r - (ratio - tear_at(q.y));
    // The shadow falls a little to the right, along the slow line alone.
    let dl = l - 0.01 - meander(q.y);
    let dr = r + 0.01 - (ratio - meander(q.y));
    let shadow = params.shading * 0.01 * (1.0 - smoothstep(-0.02, 0.09, min(dl, dr)));
    var c = dim(to_at(uv), 1.0 - 0.75 * shadow);
    // Each half bends up towards its torn edge and takes the light there.
    let lift = params.shading * 0.01 * 0.3 * fibre;
    if (r >= 0.0 && er < 0.05) {
        let s = dim(out_up(vec2<f32>(1.0 - min(r, ratio) / ratio, q.y)), 1.0 - lift * exp(er * 14.0));
        c = torn(c, s, er, fibres(q.y, 2.0) * 1.5 * fibre, aa);
    }
    if (l >= 0.0 && el < 0.05) {
        let s = dim(out_up(vec2<f32>(min(l, ratio) / ratio, q.y)), 1.0 - 0.5 * lift * exp(el * 14.0));
        c = torn(c, s, el, fibres(q.y, 0.0) * fibre, aa);
    }
    return c;
}
