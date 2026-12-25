// After "GlitchBands" by Yoni Maltsman, from gl-transitions (MIT). See origem.json.
struct Params { amount: f32, split: f32, bands: f32 }

const PI: f32 = 3.14159265;

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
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

fn shot(p: vec2<f32>, incoming: bool) -> vec4<f32> {
    let q = mirrored(p);
    if (incoming) { return to_at(q); }
    return from_at(q);
}

// Horizontal bands, wide and thin, jump sideways with their channels apart;
// each goes over to the incoming shot at a moment of its own.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let env = pow(max(sin(PI * progress), 0.0), 1.5);
    let tick = floor(progress * 18.0) + 1.0;
    // The bands slide and break up anew on every tick.
    let wide = floor(uv.y * params.bands + 3.0 * hash(vec2<f32>(tick, 5.0), 1.0));
    let thin = floor(uv.y * params.bands * 4.3 + hash(vec2<f32>(tick, 7.0), 2.0)) + 100.0;
    let loud = step(0.35, hash(vec2<f32>(wide, tick), 3.0));
    var jump = (hash(vec2<f32>(wide, tick), 4.0) - 0.5) * loud;
    let fine = step(0.72, hash(vec2<f32>(thin, tick), 5.0));
    jump += (hash(vec2<f32>(thin, tick), 6.0) - 0.5) * 0.8 * fine;
    let amount = params.amount * 0.01;
    let dx = jump * env * amount * 0.55;
    let part = (0.006 + 0.05 * abs(jump)) * env * params.split * 0.02;

    let own = floor(uv.y * params.bands) + 40.0;
    let turn = mix(0.36, 0.64, hash(vec2<f32>(own, 11.0), 7.0));
    let incoming = progress + 0.12 * (fine - 0.5) * env > turn;
    let p = vec2<f32>(uv.x + dx, uv.y);
    let mid = shot(p, incoming);
    let red = shot(p + vec2<f32>(part, 0.0), incoming).r;
    let blue = shot(p - vec2<f32>(part, 0.0), incoming).b;
    let rgb = vec3<f32>(red, mid.g, blue);
    // A few thin bands burn bright for a tick, and faint scan lines run over all.
    let spark = fine * step(0.8, hash(vec2<f32>(thin, tick), 8.0)) * env * amount * 0.45;
    let scan = 1.0 - 0.10 * env * step(0.5, fract(uv.y * 160.0));
    return vec4<f32>(lit(dim(vec4<f32>(rgb, 1.0), scan).rgb, vec3<f32>(0.75, 0.95, 1.0) * spark), mid.a);
}
