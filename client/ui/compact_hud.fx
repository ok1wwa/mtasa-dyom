texture sceneTexture;
texture hudTexture;
float4 corner;
float3 hudScale; // normal X, shared Y, radar X
float4 radar;
bool hasDisc = false;
texture discTexture;
sampler Disc = sampler_state {
    Texture = <discTexture>;
    MinFilter = Linear; MagFilter = Linear; MipFilter = Linear;
    AddressU = Clamp; AddressV = Clamp;
};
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
float3 hudPixel(float2 uv, float3 background, uniform bool enhanced)
{
    float3 before = tex2D(Scene, uv).rgb;
    float3 after = tex2D(Hud, uv).rgb;
    float3 delta = after - before;
    if (enhanced)
    {
        // Partially transparent black outlines already contain the scenery
        // under the original sprite. Recompose them over the destination.
        float ratio = saturate(dot(after,before) / max(dot(before,before),0.0001));
        float3 error = after - before*ratio;
        float range = max(before.r,max(before.g,before.b))-min(before.r,min(before.g,before.b));
        if (range > 0.06 && dot(error,error) < 0.00005 && ratio < 0.99)
            after = background*ratio;
    }
    return dot(delta, delta) > 0.5 / (255.0 * 255.0) ? after : background;
}

float4 compact(float2 uv : TEXCOORD0, uniform bool enhanced) : COLOR0
{
    float2 anchor = corner.xy;
    float2 offset = (uv - anchor) * corner.zw;
    float3 background = tex2D(Scene, anchor + offset).rgb;
    float2 scale = float2(lerp(hudScale.x,hudScale.z,anchor.y),hudScale.y);
    float2 source = anchor + offset / scale;
    float2 pixel = source * screenSize.xy - 0.5;
    float2 weight = frac(pixel);
    float2 base = (floor(pixel) + 0.5) * screenSize.zw;
    float3 top = lerp(hudPixel(base, background, enhanced),
                      hudPixel(base + float2(screenSize.z, 0), background, enhanced), weight.x);
    float3 bottom = lerp(hudPixel(base + float2(0, screenSize.w), background, enhanced),
                         hudPixel(base + screenSize.zw, background, enhanced), weight.x);
    float2 origin = anchor * (1 - corner.zw);
    float2 inside = step(origin, source) * step(source, origin + corner.zw);
    float3 filtered = lerp(top, bottom, weight.y);
    if (enhanced && hasDisc && anchor.y > 0.5)
    {
        // Mirror the HD quadrant. Rebuild the outer black feather over
        // the new background, leaving coloured blips and the map intact.
        float2 pos = (source-radar.xy)*radar.zw;
        float ink = tex2Dlod(Disc,float4(1-abs(pos),0,1)).a;
        float3 original = tex2Dlod(Hud,float4(source,0,0)).rgb;
        float3 scene = tex2Dlod(Scene,float4(source,0,0)).rgb;
        float3 diff = original-scene;
        float level = saturate(dot(original,scene)/max(dot(scene,scene),0.0001));
        float3 residue = original-level*scene;
        float radius2 = dot(pos,pos);
        if (radius2>0.90 && radius2<1.02 && dot(diff,diff)>0.0001 &&
            level<0.98 && dot(residue,residue)<0.0001)
            filtered = background*(1-ink);
    }
    return float4(lerp(background, filtered, inside.x * inside.y), 1);
}

technique CompactHD
{
    pass P0 { PixelShader = compile ps_3_0 compact(true); }
}

technique CompactHud
{
    pass P0 { PixelShader = compile ps_2_0 compact(false); }
}
