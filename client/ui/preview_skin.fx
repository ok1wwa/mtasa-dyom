// Display the skin texture with neutral light instead of San Andreas time-of-day lighting.
// The game keeps its original texture, geometry and blending state.
technique PreviewSkin
{
    pass P0
    {
        Lighting = false;
        ColorOp[0] = SelectArg1;
        ColorArg1[0] = Texture;
        AlphaOp[0] = Modulate;
        AlphaArg1[0] = Texture;
        AlphaArg2[0] = Diffuse;
        ColorOp[1] = Disable;
        AlphaOp[1] = Disable;
    }
}
