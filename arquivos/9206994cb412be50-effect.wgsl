// After "BookFlip" by hong, from gl-transitions (MIT). See origem.json.
struct Params { perspective: f32, shading: f32, curl: f32 }

const PI: f32 = 3.14159265;

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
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

const CURL_PART: f32 = 0.45;
const LIGHT: vec2<f32> = vec2<f32>(-0.447214, 0.894427);

fn cross2(a: vec2<f32>, b: vec2<f32>) -> f32 {
    return a.x * b.y - a.y * b.x;
}

// The page seen end on, from the spine: a straight part at `a`, then an arc
// of curvature `k` about `c` to its free edge. The nearest place the ray from
// the eye meets it: the ray's length, how far along the page, its angle there.
fn hit_page(eye: vec2<f32>, dir: vec2<f32>, a: f32, k: f32, straight: f32, c: vec2<f32>, w: f32) -> vec3<f32> {
    var best = vec3<f32>(-1.0, 0.0, 0.0);
    let d = vec2<f32>(cos(a), sin(a));
    let den = cross2(d, dir);
    if (abs(den) > 1e-7) {
        let u = cross2(eye, dir) / den;
        let t = cross2(eye, d) / den;
        if (t > 0.0 && u >= 0.0 && u <= straight) { best = vec3<f32>(t, u, a); }
    }
    if (k != 0.0) {
        let r = 1.0 / k;
        let oc = eye - c;
        let qa = dot(dir, dir);
        let qb = dot(oc, dir);
        let disc = qb * qb - qa * (dot(oc, oc) - r * r);
        if (disc >= 0.0) {
            let sq = sqrt(disc);
            for (var i = 0; i < 2; i++) {
                let t = (-qb + select(sq, -sq, i == 0)) / qa;
                if (t > 0.0 && (best.x < 0.0 || t < best.x)) {
                    let v = (oc + t * dir) * k;
                    var db = atan2(v.x, -v.y) - a;
                    db -= 2.0 * PI * floor((db + PI) / (2.0 * PI));
                    let s = db / k;
                    if (s >= 0.0 && s <= w - straight) { best = vec3<f32>(t, straight + s, a + db); }
                }
            }
        }
    }
    return best;
}

fn curl_point(c: vec2<f32>, k: f32, b: f32) -> vec2<f32> {
    return c + vec2<f32>(sin(b), -cos(b)) / k;
}

// The right half of the outgoing shot is a page that turns over on the spine
// down the middle, bending as it goes, the incoming shot on its back.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let ratio = aspect();
    let shading = params.shading * 0.01;
    let a = PI * progress * (0.35 + progress * (1.95 - 1.3 * progress));
    let lift = sin(a);
    let w = 0.5 * ratio;
    let x = uv.x * ratio - w;
    let dist = w * (1.0 + 1.5 / max(params.perspective * 0.01, 0.05));
    let eye = vec2<f32>(0.0, dist);
    let dir = vec2<f32>(x, -dist);
    let d = vec2<f32>(cos(a), sin(a));
    var k = -params.curl * 0.01 * lift / (CURL_PART * w);
    if (abs(k) * CURL_PART * w <= 1e-3) { k = 0.0; }
    let bent = k != 0.0;
    let kd = select(1.0, k, bent);
    let straight = select(w, (1.0 - CURL_PART) * w, bent);
    let c = straight * d + vec2<f32>(-d.y, d.x) / kd;
    let bend = straight * d;
    let middle = select(bend, curl_point(c, kd, a + 0.5 * k * (w - straight)), bent);
    let edge = select(bend, curl_point(c, kd, a + k * (w - straight)), bent);

    let aa = 1.2 / frame.size.y * min(20.0 * lift, 1.0);
    var page = vec4<f32>(0.0);
    var m = 0.0;
    let hit = hit_page(eye, dir, a, k, straight, c, w);
    if (hit.x > 0.0) {
        let u = hit.y;
        let pt = eye + hit.x * dir;
        // Off the top or the bottom of the page the frame behind it shows.
        let v = 0.5 + (uv.y - 0.5) * hit.x;
        let edge_x = edge.x * dist / max(dist - edge.y, 1e-4);
        m = 1.0;
        if (aa > 0.0) {
            m = clamp(min(v, 1.0 - v) / aa + 0.5, 0.0, 1.0);
            if (u > select(0.5 * w, straight, bent)) { m *= clamp(abs(x - edge_x) / aa, 0.0, 1.0); }
        }
        let normal = vec2<f32>(-sin(hit.z), cos(hit.z));
        let front = dot(normal, eye - pt) > 0.0;
        let y = clamp(v, 0.0, 1.0);
        if (front) {
            page = from_at(vec2<f32>(clamp(w + u, w, ratio) / ratio, y));
        } else {
            page = to_at(vec2<f32>(clamp(w - u, 0.0, w) / ratio, y));
        }
        let diffuse = max(dot(select(-normal, normal, front), LIGHT), 0.0) / LIGHT.y;
        // Only as far as the page has lifted: flat, it is the picture itself.
        var shade = mix(1.0, min(0.35 + 0.65 * diffuse, 1.08), shading * min(1.0, 3.0 * lift));
        shade *= 1.0 - 0.35 * shading * lift * exp(-u / (0.04 * w));
        page = dim(page, shade);
        if (m >= 1.0) { return page; }
    }

    var below = vec4<f32>(0.0);
    if (x < 0.0) { below = from_at(uv); } else { below = to_at(uv); }
    let to_edge = edge - vec2<f32>(x, 0.0);
    let facing = to_edge.x / max(length(to_edge), 1e-6);
    let blocked = 0.5 * abs(select(-1.0, 1.0, x < 0.0) - facing);
    let slope = -LIGHT.x / LIGHT.y;
    let reach = vec3<f32>(bend.x, middle.x, edge.x) + slope * vec3<f32>(bend.y, middle.y, edge.y);
    let lo = min(0.0, min(reach.x, min(reach.y, reach.z)));
    let hi = max(0.0, max(reach.x, max(reach.y, reach.z)));
    let soft = max(0.25 * edge.y, 1e-5);
    let thrown = 0.75 * clamp(min(x - lo, hi - x) / soft + 0.5, 0.0, 1.0);
    let shadow = max(0.5 * smoothstep(0.0, 1.0, blocked), thrown) * min(4.0 * lift, 1.0);
    return over(dim(below, 1.0 - shading * shadow), page, m);
}
