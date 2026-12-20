// Mirror one HD quadrant in a separate pass. Keep live blips above the ink.
texture quadrant;
texture nativeHud;
float4 bounds;
sampler Quarter = sampler_state {
    Texture=<quadrant>;
    AddressU=Clamp; AddressV=Clamp;
    MinFilter=Linear; MagFilter=Linear; MipFilter=Linear;
};
sampler Native = sampler_state {
    Texture=<nativeHud>;
    AddressU=Clamp; AddressV=Clamp;
    MinFilter=Linear; MagFilter=Linear;
};
float4 ring(float2 uv : TEXCOORD0) : COLOR0
{
    float ink = tex2D(Quarter, 1-abs(2*uv-1)).a;
    float3 c = tex2D(Native, bounds.xy + uv*bounds.zw).rgb;
    float marker = smoothstep(0.18,0.48,max(c.r,max(c.g,c.b)));
    return float4(0,0,0,ink*(1-marker));
}
technique Disc { pass P0 { PixelShader = compile ps_2_0 ring(); } }
