// Far wildflowers (flower step 4, 2026-11-16): beyond the distance where the flower meshes shrink away, the ground
// under a flower patch gets dots of that patch's petal colour, so meadows still read as white / yellow / blue / pink
// from the high game camera and from far off. MapGrassRenderer bakes a map of the patches (rgb = petal colour of the
// patch's main kind, linear; a = how full of flowers, 0..1, same rules as the flowers themselves) and publishes it.
// Used by the toon terrain (inside the lighting, so the dots are lit and shaded like the ground) and by the grass's
// far-field ground blend. Dots sit on a jittered world grid; when a pixel covers several grid cells the dots are
// replaced by their average coverage, so they never shimmer.
#ifndef LOOK_FLOWER_SPECKLE_INCLUDED
#define LOOK_FLOWER_SPECKLE_INCLUDED

TEXTURE2D(_MapFlowerMap); SAMPLER(sampler_MapFlowerMap);
float4 _MapFlowerParams;   // x 1 / map size (m), yz map origin (world x, z), w 1 = active
float4 _MapFlowerFade;     // x fade in from (m), y fully in at, z fade out from, w gone at (distance from the camera)
float4 _MapFlowerDots;     // x dot grid (m), y dot radius (x grid), z strength, w far coverage boost

float LookFlowerHash(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

// albedo with flower dots mixed in; pixelSize = world size of one pixel (e.g. length(fwidth(positionWS)))
float3 LookFlowerSpeckle(float3 positionWS, float3 albedo, float pixelSize)
{
    if (_MapFlowerParams.w < 0.5) return albedo;
    float dist = distance(_WorldSpaceCameraPos.xyz, positionWS);
    float k = smoothstep(_MapFlowerFade.x, max(_MapFlowerFade.y, _MapFlowerFade.x + 1e-3), dist)
            * (1.0 - smoothstep(_MapFlowerFade.z, max(_MapFlowerFade.w, _MapFlowerFade.z + 1e-3), dist));
    if (k <= 0) return albedo;
    float4 fm = SAMPLE_TEXTURE2D_LOD(_MapFlowerMap, sampler_MapFlowerMap, (positionWS.xz - _MapFlowerParams.yz) * _MapFlowerParams.x, 0);
    if (fm.a < 0.01) return albedo;

    float cell = max(_MapFlowerDots.x, 0.05), r = clamp(_MapFlowerDots.y, 0.05, 0.5);
    float2 g = positionWS.xz / cell, i = floor(g), f = frac(g);
    float2 c = r + (1.0 - 2.0 * r) * float2(LookFlowerHash(i + 3.1), LookFlowerHash(i + 7.7));   // dot centre, kept inside its cell
    float aa = max(pixelSize / cell, 1e-3);
    float dotMask = step(LookFlowerHash(i), fm.a) * (1.0 - smoothstep(r - aa, r + aa, length(f - c)));
    float average = fm.a * 3.14159 * r * r * _MapFlowerDots.w;
    float cover = lerp(dotMask, average, saturate(aa * 1.5 - 0.25));
    return lerp(albedo, fm.rgb, saturate(cover) * k * _MapFlowerDots.z);
}

#endif
