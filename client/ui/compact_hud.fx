texture sceneTexture;
texture hudTexture;
float4 corner;
float2 hudScale;
float2 pivotOffset;
float4 screenSize; // dimensions in pixels, then reciprocal dimensions

sampler Scene = sampler_state {
    Texture = <sceneTexture>;
    MinFilter = Point; MagFilter = Point;
    AddressU = Clamp; AddressV = Clamp;
};
sampler Hud = sampler_state {
    Texture = <hudTexture>;
    MinFilter = Point; MagFilter = Point;
    AddressU = Clamp; AddressV = Clamp;
};

// Replace unchanged texels with the destination scene BEFORE filtering.
// Otherwise a single HUD texel drags nearby scenery into the scaled outline.
float3 hudPixel(float2 uv, float3 background)
{
    float3 before = tex2D(Scene, uv).rgb;
    float3 after = tex2D(Hud, uv).rgb;
    float3 delta = after - before;
    return dot(delta, delta) > 0.5 / (255.0 * 255.0) ? after : background;
}

float4 compact(float2 uv : TEXCOORD0) : COLOR0
{
    float2 anchor = corner.xy;
    float2 offset = (uv - anchor) * corner.zw;
    float3 background = tex2D(Scene, anchor + offset).rgb;
    // Scale around the HUD pivot, keeping the scene and capture rectangle fixed.
    float2 source = anchor + pivotOffset + (offset - pivotOffset) / hudScale;
    float2 pixel = source * screenSize.xy - 0.5;
    float2 weight = frac(pixel);
    float2 base = (floor(pixel) + 0.5) * screenSize.zw;
    float3 top = lerp(hudPixel(base, background),
                      hudPixel(base + float2(screenSize.z, 0), background), weight.x);
    float3 bottom = lerp(hudPixel(base + float2(0, screenSize.w), background),
                         hudPixel(base + screenSize.zw, background), weight.x);
    float2 origin = anchor * (1 - corner.zw);
    float2 inside = step(origin, source) * step(source, origin + corner.zw);
    float3 filtered = lerp(top, bottom, weight.y);
    return float4(lerp(background, filtered, inside.x * inside.y), 1);
}

technique CompactHud
{
    pass P0 { PixelShader = compile ps_2_0 compact(); }
}
