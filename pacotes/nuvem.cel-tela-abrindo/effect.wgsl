struct Params { blur: f32, bounce: f32 }

/// A colour carrying its own cover, to be summed.
fn weighed(c: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(c.rgb * c.a, c.a);
}

/// The mean of `n` colours summed that way.
fn settled(sum: vec4<f32>, n: f32) -> vec4<f32> {
    return vec4<f32>(sum.rgb / max(sum.a, 1e-5), sum.a / n);
}

// App open: the outgoing shot falls back into a blurred wallpaper, a home
// screen of plain glossy tiles rises over it, and the one in the middle opens
// on a spring into the incoming shot.
/// How wide the frame is, in frame heights: every length here is in heights.
fn wide() -> f32 {
    return frame.size.x / max(frame.size.y, 1.0);
}

/// Distance to a box of half size `b` with corners rounded by `r`.
fn rbox(p: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
    let q = abs(p) - b + vec2<f32>(r);
    return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

/// How much of a pixel lies inside a shape `d` away, `w` the softness.
fn cover(d: f32, w: f32) -> f32 {
    return clamp(0.5 - d / max(w, 1e-5), 0.0, 1.0);
}

/// 0 to 1 as `x` goes from `a` to `b`, easing at both ends.
fn ramp(a: f32, b: f32, x: f32) -> f32 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

/// 0 to 1 like a sprung weight: past the end a little, then to rest.
fn spring(x: f32) -> f32 {
    let t = clamp(x, 0.0, 1.0);
    return 1.0 - (1.0 - t) * exp(-4.2 * t) * (cos(7.0 * t) + 0.74 * sin(7.0 * t));
}

/// The turn a pixel gives its ring of taps: a fine even dither.
fn dither(uv: vec2<f32>) -> f32 {
    let q = floor(uv * frame.size);
    return fract(52.9829189 * fract(dot(q, vec2<f32>(0.06711056, 0.00583715))));
}

/// Where tap `i` of `n` falls on a disc of radius 1, turned by `turn`.
fn tap(i: i32, n: i32, turn: f32) -> vec2<f32> {
    let a = f32(i) * 2.39996323 + turn * 6.2831853;
    return vec2<f32>(cos(a), sin(a)) * sqrt((f32(i) + 0.5) / f32(n));
}

/// A white mark for a tile, one of six plain shapes: the coverage at `q`,
/// the tile spanning -1 to 1.
fn mark(q: vec2<f32>, which: f32, w: f32) -> f32 {
    if (which < 1.0) {
        return cover(abs(length(q) - 0.36) - 0.09, w);
    }
    if (which < 2.0) {
        let bars = min(min(rbox(q - vec2<f32>(-0.32, 0.14), vec2<f32>(0.09, 0.24), 0.09), rbox(q, vec2<f32>(0.09, 0.42), 0.09)), rbox(q - vec2<f32>(0.32, -0.06), vec2<f32>(0.09, 0.32), 0.09));
        return cover(bars, w);
    }
    if (which < 3.0) {
        let tri = max(dot(q - vec2<f32>(0.4, 0.0), vec2<f32>(0.5, 0.866)), max(dot(q - vec2<f32>(0.4, 0.0), vec2<f32>(0.5, -0.866)), -q.x - 0.26));
        return cover(tri - 0.03, w);
    }
    if (which < 4.0) {
        let two = min(length(q - vec2<f32>(-0.18, -0.06)) - 0.26, length(q - vec2<f32>(0.2, 0.1)) - 0.22);
        return cover(two, w);
    }
    if (which < 5.0) {
        let a = abs(vec2<f32>(q.x + q.y, q.x - q.y) * 0.7071);
        return cover(min(rbox(a, vec2<f32>(0.44, 0.08), 0.08), rbox(a, vec2<f32>(0.08, 0.44), 0.08)), w);
    }
    let lines = min(rbox(vec2<f32>(q.x, abs(q.y) - 0.28), vec2<f32>(0.4, 0.08), 0.08), rbox(q, vec2<f32>(0.4, 0.08), 0.08));
    return cover(lines, w);
}

/// A tile's two colours by its number, as an eye would pick them.
fn paint(n: f32, down: f32) -> vec3<f32> {
    let hue = fract(n * 0.381966 + 0.55);
    let ring = clamp(abs(fract(vec3<f32>(hue + 0.06 * down) + vec3<f32>(0.0, 0.6667, 0.3333)) * 6.0 - vec3<f32>(3.0)) - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0));
    return from_display(mix(vec3<f32>(1.0), ring, 0.78 - 0.18 * down * 0.5) * mix(1.0, 0.72, down));
}

fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    // Either end is its own picture, to the last pixel.
    if (progress <= 0.0) {
        return from_at(uv);
    }
    if (progress >= 1.0) {
        return to_at(uv);
    }
    let a = wide();
    let px = 1.0 / frame.size.y;
    let p = (uv - vec2<f32>(0.5)) * vec2<f32>(a, 1.0);
    let home = ramp(0.0, 0.34, progress);
    let raw = clamp((progress - 0.3) / 0.7, 0.0, 1.0);
    let open = mix(ramp(0.0, 1.0, raw), spring(pow(raw, 1.35)), params.bounce / 100.0);
    let opened = clamp(open, 0.0, 1.0);

    // The tiles stand on a grid whose middle one is the clip's.
    let cell = min(a / 4.0, 0.2);
    let icon = cell * 0.36;
    let tile_half = mix(vec2<f32>(icon), vec2<f32>(a * 0.5, 0.5), open);
    let tile_r = mix(icon * 0.5, 0.0, smoothstep(0.93, 1.0, opened)) * (1.0 + 2.6 * opened * (1.0 - opened));
    let centre = vec2<f32>(-cell * 0.5, -cell * 0.6) * (1.0 - opened);
    let q = p - centre;
    let d = rbox(q, tile_half, tile_r);
    let grown = home * home * (3.0 - 2.0 * home);
    let shown = cover(d, px * 1.5) * smoothstep(0.35, 0.75, grown);

    var c = vec4<f32>(0.0);
    if (shown < 1.0) {
        // The wallpaper: a wide soft disc of taps, dimmed and pushed back.
        let turn = dither(uv);
        let reach = home * params.blur / 100.0 * 0.11;
        let back = (uv - vec2<f32>(0.5)) * (1.0 - 0.07 * home) + vec2<f32>(0.5);
        for (var i = 0; i < 14; i++) {
            c += weighed(from_at(clamp(back + tap(i, 14, turn) * reach / vec2<f32>(a, 1.0), vec2<f32>(0.0), vec2<f32>(1.0))));
        }
        c = settled(c, 14.0);
        let dim = mix(1.0, 0.42 - 0.2 * opened, home);
        c = vec4<f32>(c.rgb * dim, c.a);

        // The home screen, rushing outward as the tile opens.
        let zoom = mix(1.35, 1.0, grown) + 1.3 * opened;
        let g = (p - centre) / zoom + vec2<f32>(-cell * 0.5, -cell * 0.6);
        let row = vec2<f32>(cell, cell * 1.2);
        let id = floor(g / row);
        let at = (g - (id + vec2<f32>(0.5)) * row) / icon;
        let half_columns = floor(a / cell * 0.5 + 0.01);
        let rows = floor(0.42 / row.y);
        let seen = step(-half_columns, id.x) * step(id.x, half_columns - 1.0) * step(-rows, id.y) * step(id.y, rows - 1.0)
            * step(0.5, abs(id.x + 1.0) + abs(id.y + 1.0));
        if (seen > 0.5 && home > 0.2) {
            let n = id.x + 4.0 + (id.y + 6.0) * 7.0;
            let late = 0.35 * hash(id, 3.0);
            let up = smoothstep(0.25 + late, 0.65 + late, grown) * (1.0 - smoothstep(0.25, 0.7, opened));
            let w = px / icon * 1.6;
            let face = rbox(at, vec2<f32>(1.0), 0.5);
            let shadow = exp(-max(rbox(at - vec2<f32>(0.0, 0.16), vec2<f32>(0.94), 0.5), 0.0) * 5.0) * 0.4;
            c = vec4<f32>(c.rgb * (1.0 - shadow * up), c.a);
            let down = at.y * 0.5 + 0.5;
            var body = paint(n, down);
            body += vec3<f32>(0.35) * (1.0 - smoothstep(0.0, 0.09, abs(face + 0.05))) * (1.0 - down);
            body = mix(body, vec3<f32>(1.0), mark(at * 1.05, floor(hash(id, 11.0) * 6.0), w) * 0.95);
            c = vec4<f32>(mix(c.rgb, body, cover(face, w) * up), mix(c.a, 1.0, cover(face, w) * up));
        }
        // The opening tile's shadow.
        let lift = exp(-max(rbox(q - vec2<f32>(0.0, 0.012), tile_half, tile_r), 0.0) * mix(60.0, 16.0, opened));
        c = vec4<f32>(c.rgb * (1.0 - 0.6 * lift * grown), c.a);
    }
    if (shown > 0.0) {
        let look = max(tile_half.x / (a * 0.5), tile_half.y / 0.5) * mix(0.9, 1.0, opened);
        var pic = to_at(clamp(q / look / vec2<f32>(a, 1.0) + vec2<f32>(0.5), vec2<f32>(0.0), vec2<f32>(1.0)));
        let gloss = (1.0 - smoothstep(0.0, px * 4.0, abs(d + px * 2.0))) * 0.3 * (1.0 - ramp(0.5, 0.95, opened));
        pic = vec4<f32>(pic.rgb + vec3<f32>(gloss), pic.a);
        c = mix(c, pic, shown);
    }
    return c;
}
