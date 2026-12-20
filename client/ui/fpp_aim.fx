texture scene;
float2 pixel;
float3 viewport;
sampler World = sampler_state {
    Texture = <scene>;
    MinFilter = Linear; MagFilter = Linear;
    AddressU = Clamp; AddressV = Clamp;
};

float4 aim(float2 uv : TEXCOORD0) : COLOR0
{
    uv = viewport.xy + uv * viewport.z;
    // Narrow the linear blend between source texels without snapping to
    // nearest neighbours. Preserve texel centres and reduce scaling blur.
    float2 phase = frac(uv / pixel - 0.5);
    uv += (smoothstep(0.0, 1.0, phase) - phase) * pixel;
    return float4(tex2D(World, uv).rgb,1);
}

technique Aim
{
    pass P0 { PixelShader = compile ps_2_0 aim(); }
}
