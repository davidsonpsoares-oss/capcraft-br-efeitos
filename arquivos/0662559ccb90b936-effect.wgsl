struct Params { amount: f32 }

// Escurece a imagem.
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    return vec4<f32>(c.rgb * (1.0 - params.amount * 0.01), c.a);
}
// muda
