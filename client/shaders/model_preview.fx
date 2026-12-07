// Draws a world object as a screen overlay: the object's vertices are moved to a screen region by gPreview
// (model space -> clip space), ignoring the world camera and depth, so the preview never touches the world.

float4x4 gPreview = float4x4(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1);
float3 gRotate0 = float3(1,0,0);   // model axes after spin and tilt, used only for simple lighting
float3 gRotate1 = float3(0,1,0);
float3 gRotate2 = float3(0,0,1);

texture gTexture0 < string textureState = "0,Texture"; >;

sampler Sampler0 = sampler_state
{
    Texture = (gTexture0);
    MinFilter = Linear;
    MagFilter = Linear;
    MipFilter = Linear;
    AddressU = Wrap;
    AddressV = Wrap;
};

struct VSInput
{
    float4 Position : POSITION0;
    float3 Normal : NORMAL0;
    float2 TexCoord : TEXCOORD0;
};

struct PSInput
{
    float4 Position : POSITION0;
    float2 TexCoord : TEXCOORD0;
    float Shade : TEXCOORD1;
};

PSInput VertexShaderFunction(VSInput In)
{
    PSInput Out;
    Out.Position = mul(float4(In.Position.xyz, 1.0), gPreview);
    float3 n = In.Normal.x * gRotate0 + In.Normal.y * gRotate1 + In.Normal.z * gRotate2;
    float3 light = normalize(float3(-0.35, -0.6, 0.7));
    Out.Shade = 0.45 + 0.55 * saturate(dot(normalize(n), light));
    Out.TexCoord = In.TexCoord;
    return Out;
}

float4 PixelShaderFunction(PSInput In) : COLOR0
{
    float4 texel = tex2D(Sampler0, In.TexCoord);
    clip(texel.a - 0.1);
    return float4(texel.rgb * In.Shade, 1.0);
}

technique Preview
{
    pass P0
    {
        ZEnable = false;
        ZWriteEnable = false;
        AlphaBlendEnable = false;
        AlphaTestEnable = false;
        FogEnable = false;
        Lighting = false;
        CullMode = 2;
        VertexShader = compile vs_2_0 VertexShaderFunction();
        PixelShader = compile ps_2_0 PixelShaderFunction();
    }
}
