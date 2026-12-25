// After "DreamyZoom" by Zeh Fernando, from gl-transitions (MIT). See origem.json.
struct Params { rotation: f32, zoom: f32, glow: f32 }

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
}

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
}

// Light screened on in the display encoding, up to white and no further; what
// is already brighter than white stays as it was.
fn lit(rgb: vec3<f32>, light: vec3<f32>) -> vec3<f32> {
    let level = to_display(rgb);
    let room_left = 1.0 - clamp(level, vec3<f32>(0.0), vec3<f32>(1.0));
    return from_display(level + clamp(light, vec3<f32>(0.0), vec3<f32>(1.0)) * room_left);
}

const TAPS: i32 = 8;

// The picture leans and swells into a soft bright haze, and the incoming shot
// swings level out of it.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let before = progress < 0.5;
    let near = 1.0 - abs(2.0 * progress - 1.0);
    let phase = near * near * (2.0 - near);
    let angle = radians(params.rotation) * phase * select(-1.0, 1.0, before);
    let scale = 1.0 + params.zoom * 0.01 * phase;
    let q = (uv - 0.5) * vec2<f32>(ratio, 1.0) / scale;
    let c = cos(angle);
    let s = sin(angle);
    let at = vec2<f32>(q.x * c - q.y * s, q.x * s + q.y * c) / vec2<f32>(ratio, 1.0) + 0.5;
    var base = vec4<f32>(0.0);
    var haze = vec3<f32>(0.0);
    if (before) { base = from_at(mirrored(at)); } else { base = to_at(mirrored(at)); }
    let radius = 0.05 * phase;
    let turn = hash(floor(uv * frame.size), 4.0) * 6.2831853;
    for (var i = 0; i < TAPS; i++) {
        let a = f32(i) * 2.39996 + turn;
        let o = mirrored(at + vec2<f32>(cos(a) / ratio, sin(a)) * radius * sqrt((f32(i) + 0.5) / f32(TAPS)));
        var one = vec4<f32>(0.0);
        if (before) { one = from_at(o); } else { one = to_at(o); }
        haze += one.rgb * one.a;
    }
    haze = clamp(to_display(max(haze / f32(TAPS), vec3<f32>(0.0))), vec3<f32>(0.0), vec3<f32>(1.0));
    let glow = params.glow * 0.01;
    let soft = lit(base.rgb, haze * haze * 0.8 * phase * glow);
    let flash = vec3<f32>(1.0, 0.985, 0.96) * 0.97 * pow(phase, 2.5);
    return vec4<f32>(lit(soft, flash), base.a);
}
