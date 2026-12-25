// After "SimpleZoom" by 0gust1, from gl-transitions (MIT). See origem.json.
struct Params { zoom: f32, blur: f32 }

/// A colour carrying its own cover, to be summed.
fn weighed(c: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(c.rgb * c.a, c.a);
}

/// The mean of `n` colours summed that way.
fn settled(sum: vec4<f32>, n: f32) -> vec4<f32> {
    return vec4<f32>(sum.rgb / max(sum.a, 1e-5), sum.a / n);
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

const TAPS: i32 = 8;

// The camera dives into the outgoing shot and out at the incoming one, the
// two joined at full speed in a blur drawn from the middle.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let speed = 1.0 - abs(2.0 * progress - 1.0);
    let half_way = 0.5 * speed * speed * speed;
    let travel = select(1.0 - half_way, half_way, progress < 0.5);
    let deep = log(1.0 + params.zoom * 0.05);
    let scale_a = exp(-deep * travel);
    let scale_b = exp(deep * (1.0 - travel));
    let m = smoothstep(0.43, 0.57, progress);
    let len = params.blur * 0.004 * speed * speed;
    let jitter = hash(floor(uv * frame.size), 2.0);
    let d = uv - 0.5;
    var a = vec4<f32>(0.0);
    var b = vec4<f32>(0.0);
    for (var i = 0; i < TAPS; i++) {
        let k = 1.0 - len * ((f32(i) + jitter) / f32(TAPS) - 0.5);
        if (m < 1.0) { a += weighed(from_at(mirrored(d * scale_a * k + 0.5))); }
        if (m > 0.0) { b += weighed(to_at(mirrored(d * scale_b * k + 0.5))); }
    }
    return blend(settled(a, f32(TAPS)), settled(b, f32(TAPS)), m);
}
