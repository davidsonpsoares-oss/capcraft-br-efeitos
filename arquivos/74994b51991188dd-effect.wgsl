// After "GlitchDisplace" by Matt DesLauriers, from gl-transitions (MIT). See origem.json.
struct Params { amount: f32, blocks: f32 }

/// `x` times itself: pow() is undefined below nought.
fn sq(x: f32) -> f32 {
    return x * x;
}

const PI: f32 = 3.14159265;

fn aspect() -> f32 {
    return frame.size.x / frame.size.y;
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

// Square blocks, the busy ones split in four, are pushed about by the colours
// of the picture itself, flash grey, and flip to the incoming shot in turn.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    if (progress <= 0.0) { return from_at(uv); }
    if (progress >= 1.0) { return to_at(uv); }
    let env = sq(sin(PI * progress));
    let tick = floor(progress * 14.0) + 1.0;
    let grid = vec2<f32>(params.blocks, max(round(params.blocks / aspect()), 1.0));
    var cells = grid;
    var cell = floor(uv * cells) + 1.0;
    if (hash(cell, 1.0) > 0.5) {
        cells = grid * 2.0;
        cell = floor(uv * cells) + 60.0;
        if (hash(cell, 2.0) > 0.7) {
            cells = grid * vec2<f32>(2.0, 8.0);
            cell = floor(uv * cells) + 200.0;
        }
    }
    let middle = (floor(uv * cells) + 0.5) / cells;
    let ka = clamp(to_display(from_at(middle).rgb), vec3<f32>(0.0), vec3<f32>(1.0));
    let kb = clamp(to_display(to_at(middle).rgb), vec3<f32>(0.0), vec3<f32>(1.0));
    let live = step(1.0 - 0.85 * env, hash(cell, 10.0 + tick));
    let push = (params.amount * 0.01) * env;
    let kick = vec2<f32>(hash(cell, 30.0 + tick), hash(cell, 60.0 + tick)) - 0.5;
    let da = ((ka.rg - ka.bb) * 0.35 + kick * vec2<f32>(0.5, 0.18)) * push * live;
    let db = ((kb.br - kb.gg) * 0.35 - kick * vec2<f32>(0.5, 0.18)) * push * live;

    let turn = mix(0.3, 0.7, hash(cell, 3.0));
    let incoming = progress > turn;
    let part = vec2<f32>(0.012 * push * live, 0.0);
    var c: vec4<f32>;
    if (incoming) {
        let q = uv + db;
        c = to_at(mirrored(q));
        c.r = to_at(mirrored(q + part)).r;
        c.b = to_at(mirrored(q - part)).b;
    } else {
        let q = uv + da;
        c = from_at(mirrored(q));
        c.r = from_at(mirrored(q + part)).r;
        c.b = from_at(mirrored(q - part)).b;
    }
    // Around its flip a block is caught between the two, grey and over-bright.
    let flash = (1.0 - smoothstep(0.0, 0.07, abs(progress - turn))) * params.amount * 0.01;
    let grey = min(to_display(vec3<f32>(luma(max(c.rgb, vec3<f32>(0.0))))) * 1.5 + 0.06, vec3<f32>(1.0));
    let shown = mix(to_display(c.rgb), grey * vec3<f32>(0.86, 1.0, 1.0), flash * 0.85);
    return vec4<f32>(from_display(shown), c.a);
}
