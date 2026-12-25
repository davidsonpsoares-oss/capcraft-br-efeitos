// After "CylinderRoll" by gre, from gl-transitions (MIT). See origem.json.
struct Params { curvature: f32, blur: f32, shading: f32 }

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

// Darkened to `s` of its level as the eye reads it: the display encoding's
// 2.4 power, taken straight to the light.
fn dim(c: vec4<f32>, s: f32) -> vec4<f32> {
    return vec4<f32>(c.rgb * pow(max(s, 0.0), 2.4), c.a);
}

const TAPS: i32 = 14;
const MAX_ANGLE: f32 = 1.1;
const DIST: f32 = 2.6;
const ARC: f32 = 0.12;

fn fold(v: f32) -> f32 {
    return 1.0 - abs(1.0 - (v - 2.0 * floor(v * 0.5)));
}

// The two shots, one below the other on a strip.
fn strip(x: f32, v: f32) -> vec4<f32> {
    if (v < 0.0) { return in_up(vec2<f32>(x, fold(v + 1.0))); }
    return out_up(vec2<f32>(x, fold(v)));
}

fn angle_at(level: f32) -> f32 {
    let most = 0.98 / sqrt(DIST * DIST - 1.0);
    let c = clamp(level, -most, most);
    return asin(c * DIST / sqrt(1.0 + c * c)) - atan(c);
}

// The frame wraps round a drum that rolls up in a blur, its channels parting
// with the speed, and unrolls flat on the incoming shot.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let h = 1.0 - abs(2.0 * progress - 1.0);
    let e = 0.5 * h * (0.1 + 0.9 * h * h);
    let roll = select(1.0 - e, e, progress < 0.5);
    let peak = pow(h, 6.0);
    let bend = params.curvature * 0.01 * select(h * h * (3.0 - 2.0 * h), h * (2.0 - h), progress < 0.5);
    let phi = MAX_ANGLE * bend + 1e-3;
    let arc = ARC * bend;
    let edge = sin(phi) / (DIST - cos(phi));

    let n = vec2<f32>(2.0 * uv.x - 1.0, 1.0 - 2.0 * uv.y);
    let xr = n.x * ratio;
    let theta = angle_at(n.y * (1.0 + arc * xr * xr) * edge);
    let corner = angle_at((1.0 + arc * ratio * ratio) * edge);
    let x = 0.5 + 0.5 * n.x * (DIST - cos(theta)) / (DIST - cos(corner));
    let facing = (DIST * cos(theta) - 1.0) / sqrt(1.0 + DIST * DIST - 2.0 * DIST * cos(theta));
    let light = mix(1.0, clamp(facing, 0.0, 1.0), params.shading * 0.01);

    let v = 0.5 * (theta / phi + 1.0) - roll;
    let len = 0.5 * params.blur * 0.01 * peak;
    let split = 0.5 * peak;
    let jitter = hash(floor(uv * frame.size), 3.0);
    var color = vec3<f32>(0.0);
    var weight = vec3<f32>(0.0);
    var alpha = 0.0;
    for (var i = 0; i < TAPS; i++) {
        let t = (f32(i) + jitter) / f32(TAPS) - 0.5;
        let c = strip(x, v + t * len);
        let w = max(vec3<f32>(1.0 - 4.0 * split * t, 1.0, 1.0 + 4.0 * split * t), vec3<f32>(0.0));
        color += c.rgb * c.a * w;
        weight += c.a * w;
        alpha += c.a;
    }
    return dim(vec4<f32>(color / max(weight, vec3<f32>(1e-5)), alpha / f32(TAPS)), light);
}
