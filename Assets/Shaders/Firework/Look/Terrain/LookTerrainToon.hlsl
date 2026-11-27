// Toon terrain lighting for 'ConCat/Terrain Toon' (post step 2). Included before URP's TerrainLitPasses.hlsl, it
// replaces UniversalFragmentPBR with the look's shading, so everything else (splat mixing, holes, layers, add
// passes, fog, depth / normals / shadow passes) stays URP's own code:
//   colour = albedo x (lerp(shadow tint, sunlight, N.L x shadow) + sky x ambient) + lamps
// i.e. the shade side is base colour x shadow tint, the same rule as Ramp Toon, reeds, leaves and bark.
#ifndef LOOK_TERRAIN_TOON_INCLUDED
#define LOOK_TERRAIN_TOON_INCLUDED

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
#include "Assets/Shaders/Firework/Look/LookShadowTint.hlsl"
#include "Assets/Shaders/Firework/Look/LookLamps.hlsl"
#include "Assets/Shaders/Firework/Look/LookFlowerSpeckle.hlsl"
#include "Assets/Shaders/Firework/Plaza/PlazaGreens.hlsl"   // 2026-11-21 (garden\34d1 greens): green hues per time of day

half4 LookTerrainToon(InputData inputData, half3 albedo, half metallic, half3 specular, half smoothness, half occlusion, half3 emission, half alpha)
{
    albedo = PlazaGreenSaturate(albedo, PlazaGreenFactor());
    // far wildflower dots (each terrain pass gets its normalised mix here and is weighted afterwards, so this blends right)
    albedo = LookFlowerSpeckle(inputData.positionWS, albedo, length(fwidth(inputData.positionWS)));
    Light L = GetMainLight(inputData.shadowCoord, inputData.positionWS, inputData.shadowMask);
    float3 N = inputData.normalWS;
    float lit = saturate(dot(N, L.direction)) * L.shadowAttenuation * L.distanceAttenuation;
    float3 shade = LookShadowTint();
    float3 sky = inputData.bakedGI * LookToonAmbient();

#if defined(_SCREEN_SPACE_OCCLUSION) && !defined(_SURFACE_TYPE_TRANSPARENT)
    AmbientOcclusionFactor ao = CreateAmbientOcclusionFactor(inputData.normalizedScreenSpaceUV, occlusion);
    sky *= ao.indirectAmbientOcclusion;
    float3 lighting = lerp(shade, L.color * ao.directAmbientOcclusion, lit) + sky;
#else
    sky *= occlusion;
    float3 lighting = lerp(shade, L.color, lit) + sky;
#endif

#if defined(_ADDITIONAL_LIGHTS)
    // lamps / window lights (Forward+ cluster loop, as URP Lit does)
    half4 shadowMask = inputData.shadowMask;
    uint pixelLightCount = GetAdditionalLightsCount();
    #if USE_CLUSTER_LIGHT_LOOP
    [loop] for (uint lightIndex = 0; lightIndex < min(URP_FP_DIRECTIONAL_LIGHTS_COUNT, MAX_VISIBLE_LIGHTS); lightIndex++)
    {
        CLUSTER_LIGHT_LOOP_SUBTRACTIVE_LIGHT_CHECK
        Light l = GetAdditionalLight(lightIndex, inputData.positionWS, shadowMask);
        lighting += l.color * l.distanceAttenuation * l.shadowAttenuation * saturate(dot(N, l.direction));
    }
    #endif
    if (LookLampBandsOn())
        lighting += LookLampsAt(inputData.positionWS, inputData.normalizedScreenSpaceUV, N, 0, length(fwidth(inputData.positionWS)));   // window lights in bands
    else
    {
    LIGHT_LOOP_BEGIN(pixelLightCount)
        Light l = GetAdditionalLight(lightIndex, inputData.positionWS, shadowMask);
        lighting += l.color * l.distanceAttenuation * l.shadowAttenuation * saturate(dot(N, l.direction));
    LIGHT_LOOP_END
    }
#endif

    return half4(albedo * lighting + emission, alpha);
}

#define UniversalFragmentPBR LookTerrainToon

#endif
