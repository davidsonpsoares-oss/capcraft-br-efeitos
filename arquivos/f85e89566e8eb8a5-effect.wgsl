// After "WhipPan" by gre, from gl-transitions (MIT). See origem.json.
struct Params { direction: f32, blur: f32 }

const PI: f32 = 3.14159265;

// Past an edge the picture is met again, mirrored.
fn mirrored(p: vec2<f32>) -> vec2<f32> {
    return 1.0 - abs(1.0 - (p - 2.0 * floor(p * 0.5)));
}

const TAPS: i32 = 14;

// The outgoing shot, then the incoming one behind it, on a strip along `d`.
fn strip(q: vec2<f32>, d: vec2<f32>) -> vec4<f32> {
    if (dot(q - 0.5, -d) < 0.5) { return from_at(mirrored(q)); }
    return to_at(mirrored(q + d));
}

// The camera whips round: both shots streak past, and it comes to rest on the
// incoming one after a slight overshoot.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    var d = vec2<f32>(-1.0, 0.0);
    if (params.direction > 2.5) {
        d = vec2<f32>(0.0, 1.0);
    } else if (params.direction > 1.5) {
        d = vec2<f32>(0.0, -1.0);
    } else if (params.direction > 0.5) {
        d = vec2<f32>(1.0, 0.0);
    }
    let h = 1.0 - abs(2.0 * progress - 1.0);
    let e = 0.5 * h * (0.1 + 0.9 * h * h);
    let rest = max(progress - 0.72, 0.0) / 0.28;
    let over_by = 0.035 * sin(PI * rest) * (1.0 - rest);
    let pos = select(1.0 - e, e, progress < 0.5) + over_by;
    let len = params.blur * 0.01 * h * (0.1 + 2.7 * h * h) / 2.8;
    let q = uv - d * pos;
    let jitter = hash(floor(uv * frame.size), 6.0);
    var sum = vec4<f32>(0.0);
    for (var i = 0; i < TAPS; i++) {
        let t = (f32(i) + jitter) / f32(TAPS) - 0.5;
        let c = strip(q + d * t * len, d);
        sum += vec4<f32>(c.rgb * c.a, c.a);
    }
    return vec4<f32>(sum.rgb / max(sum.a, 1e-5), sum.a / f32(TAPS));
}
