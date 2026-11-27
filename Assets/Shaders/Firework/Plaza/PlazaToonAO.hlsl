// Toon AO (2026-11-21, user: "툰 셰이더 AO를 넣어보자"): URP's screen-space ambient occlusion (the renderer's SSAO feature
// with After Opaque off, so the shaders get its texture and the _SCREEN_SPACE_OCCLUSION keyword) taken in the toon way:
//   x = for the shade colour and the sky light: the full occlusion
//   y = for the sunlight: only the SSAO's Direct Lighting Strength of it (as URP Lit does)
// 1 where there is no SSAO (feature off, After Opaque on, or a camera without it). Include after URP's Lighting.hlsl, in the
// fragment stage. Used by ConCat/Ramp Toon, Garden/Ramp Toon, Garden/Toon Foliage Card and Plaza/Lawn Ground.
#ifndef PLAZA_TOON_AO_INCLUDED
#define PLAZA_TOON_AO_INCLUDED

float2 PlazaToonAO(float2 normalizedScreenUV)
{
#if defined(_SCREEN_SPACE_OCCLUSION)
    AmbientOcclusionFactor ao = GetScreenSpaceAmbientOcclusion(normalizedScreenUV);
    return float2(ao.indirectAmbientOcclusion, ao.directAmbientOcclusion);
#else
    return float2(1.0, 1.0);
#endif
}

#endif
