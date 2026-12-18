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
    float3 c = tex2D(World, uv).rgb;
    float3 neighbours = tex2D(World, uv + float2(pixel.x,0)).rgb
                      + tex2D(World, uv - float2(pixel.x,0)).rgb
                      + tex2D(World, uv + float2(0,pixel.y)).rgb
                      + tex2D(World, uv - float2(0,pixel.y)).rgb;
    // Limit overshoot at high-contrast edges such as wires against the sky.
    return float4(saturate(c + clamp((4*c - neighbours)*0.15,-0.05,0.05)),1);
}

technique Aim
{
    pass P0 { PixelShader = compile ps_2_0 aim(); }
}
