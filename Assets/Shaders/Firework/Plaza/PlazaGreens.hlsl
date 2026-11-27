// Greens per time of day (2026-11-21, from garden\34d1, user: "초록색 기준을 34d1에서 했던것처럼 조정"): the same hue-limited
// saturation change as Garden/Toon Foliage Card's GreenSaturate - only green hues (yellow-green to blue-green, 60 - 170 deg,
// eased in over 45 - 70 and out over 165 - 190) move toward their luminance, so stone, soil, flowers and paving keep their
// colour. The factor is the global _PlazaGreenSaturation that PlazaSky sets from its day / evening / night values (0 = not
// set = 1, as painted). Used by Garden/Ramp Toon (materials with _GreenFollowsLook on: the lawns) and ConCat/Terrain Toon.
#ifndef PLAZA_GREENS_INCLUDED
#define PLAZA_GREENS_INCLUDED

#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Color.hlsl"   // RgbToHsv

float _PlazaGreenSaturation;

float PlazaGreenFactor() { return _PlazaGreenSaturation > 0.0 ? _PlazaGreenSaturation : 1.0; }

float3 PlazaGreenSaturate(float3 c, float k)
{
    if (abs(k - 1.0) < 1e-3) return c;
    float h = RgbToHsv(max(c, 0)).x * 360.0;
    float w = smoothstep(45.0, 70.0, h) * (1.0 - smoothstep(165.0, 190.0, h));
    float l = dot(c, float3(0.2126, 0.7152, 0.0722));
    return lerp(c, max(lerp(l.xxx, c, k), 0), w);
}

#endif
