// One continuous circle in screen pixels, independent of aspect ratio or zoom.
float3 lens; // screen dimensions and clear radius in pixels
float4 scope(float2 uv : TEXCOORD0) : COLOR0
{
    float2 p = abs((uv-0.5)*lens.xy);
    float radius = lens.z;
    float d = length(p);
    float edge = saturate(d-radius+0.5);
    float rim = saturate(1.6-abs(d-radius-4));
    float inner = min(abs(d-radius*0.39),abs(d-radius*0.075));
    float rings = saturate(2.0-inner);
    float ticks = max(abs(max(p.x,p.y)-radius*0.68),min(p.x,p.y)-radius*0.029);
    float lines = saturate(1.8-min(min(p.x,p.y),ticks))*step(radius*0.39,d);
    float reticle = max(rings,lines)*(1-edge)*0.78;
    float dotAlpha = saturate(radius*0.014+0.5-d);
    float gray = max(rim*0.64,reticle);
    return float4(lerp(gray.xxx,float3(0.92,0,0),dotAlpha),max(edge,max(reticle,dotAlpha)));
}
technique Lens { pass P0 { PixelShader = compile ps_2_0 scope(); } }
