texture sceneTexture;
texture hudTexture;
float4 corner;
float measureFade;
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
float3 hudPixel(float2 uv, float3 background, float gain, float threshold, bool cleanEdges)
{
    float3 before = tex2D(Scene, uv).rgb;
    float3 after = tex2D(Hud, uv).rgb;
    before *= gain;
    float3 delta = after - before;
    if (dot(delta, delta) <= threshold) return background;

    // GTA already blended the black outline with scenery at the source.
    // Recover the transmitted fraction only for proportional darkening.
    // Coloured bars, digits and icons keep their own RGB.
    if (cleanEdges && corner.x > 0.5)
    {
        float energy = dot(before, before);
        float transmission = saturate(dot(after, before) / max(energy, 0.0001));
        float3 error = after - transmission * before;
        if (energy > 0.001 && transmission < 1 && dot(error, error) < 6.0 / (255.0 * 255.0))
            return background * transmission;
    }
    return after;
}

float4 composeHud(float2 uv, bool cleanEdges)
{
    float2 anchor = corner.xy;
    float2 offset = (uv - anchor) * corner.zw;
    // Use the same attenuation on the scene as on GTA's HUD capture.
    // Allow one rounding step per channel while the fade is active.
    float gain = lerp(1, tex2D(Hud, screenSize.zw * 0.5).r, measureFade);
    float threshold = lerp(0.5, 3.5, measureFade) / (255.0 * 255.0);
    float3 background = tex2D(Scene, anchor + offset).rgb * gain;
    // Scale around the HUD pivot, keeping the scene and capture rectangle fixed.
    float2 source = anchor + pivotOffset + (offset - pivotOffset) / hudScale;
    float2 pixel = max(source * screenSize.xy - 0.5, 1.5 * measureFade - 0.5);
    float2 weight = frac(pixel);
    float2 base = (floor(pixel) + 0.5) * screenSize.zw;
    float3 top = lerp(hudPixel(base, background, gain, threshold, cleanEdges),
                      hudPixel(base + float2(screenSize.z, 0), background, gain, threshold, cleanEdges), weight.x);
    float3 bottom = lerp(hudPixel(base + float2(0, screenSize.w), background, gain, threshold, cleanEdges),
                         hudPixel(base + screenSize.zw, background, gain, threshold, cleanEdges), weight.x);
    float2 origin = anchor * (1 - corner.zw);
    float2 inside = step(origin, source) * step(source, origin + corner.zw);
    float3 filtered = lerp(top, bottom, weight.y);
    return float4(lerp(background, filtered, inside.x * inside.y), 1);
}

float4 cleanHud(float2 uv : TEXCOORD0) : COLOR0 { return composeHud(uv, true); }
float4 compact(float2 uv : TEXCOORD0) : COLOR0 { return composeHud(uv, false); }

technique CleanStatusEdges
{
    pass P0 { PixelShader = compile ps_3_0 cleanHud(); }
}

// Keep the original sampling path on shader model 2 hardware.
technique CompactHud
{
    pass P0 { PixelShader = compile ps_2_0 compact(); }
}
