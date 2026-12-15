texture sceneTexture;
texture hudTexture;
float4 corner;
float2 hudScale;

sampler Scene = sampler_state {
    Texture = <sceneTexture>;
    MinFilter = Linear; MagFilter = Linear;
    AddressU = Clamp; AddressV = Clamp;
};
sampler Hud = sampler_state {
    Texture = <hudTexture>;
    MinFilter = Linear; MagFilter = Linear;
    AddressU = Clamp; AddressV = Clamp;
};

float4 compact(float2 uv : TEXCOORD0) : COLOR0
{
    float2 anchor = corner.xy;
    float2 offset = (uv - anchor) * corner.zw;
    float3 background = tex2D(Scene, anchor + offset).rgb;
    float2 source = anchor + offset / hudScale;
    float3 before = tex2D(Scene, source).rgb;
    float3 after = tex2D(Hud, source).rgb;
    float3 delta = abs(after - before);
    float changed = saturate(max(delta.r, max(delta.g, delta.b)) * 255);
    float2 inside = step(abs(offset), corner.zw * hudScale);
    return float4(lerp(background, after, changed * inside.x * inside.y), 1);
}

technique CompactHud
{
    pass P0 { PixelShader = compile ps_2_0 compact(); }
}
