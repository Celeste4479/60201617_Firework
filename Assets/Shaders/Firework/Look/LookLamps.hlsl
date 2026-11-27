// Lamp / window light in steps (2026-11-16): every punctual additional light (window lights, lamps) lights a surface
// in two hard-edged bands by distance - an inner bright band and an outer dimmer one, both in the light's (orange)
// colour - and nothing beyond. Only the distance decides the band (plus whether the surface faces the light), so the
// rings read clearly on the ground, walls and props alike. Set by LookWindows (_LookLampBands); when it is off
// (y = 0) the lights fall off smoothly as before.
// Include after URP's Lighting.hlsl, in the fragment stage.
#ifndef LOOK_LAMPS_INCLUDED
#define LOOK_LAMPS_INCLUDED

float4 _LookLampBands;       // x inner edge, y outer edge (fractions of the light range), z inner level, w outer level
float4 _LookLampOuterTint;   // rgb tint of the outer band (deeper orange)
float4 _LookLampSoft;        // x = edge softness growth: an edge at distance d (fraction of range) is d * x wide, so the
                             // edges stay crisp near the light and loosen toward the rim of the pool (still two tones)
float4 _LookLampFade;        // plaza addition (2026-11-20): x = how much each band fades with distance (0 = flat bands, as
                             // the pack has them; unset = 0), y = power of that fade (1 - d / outer edge)^y. The band steps
                             // stay, so the pool still reads as three tones, but each tone dims gradually toward the rim.
float4 _LookLampScatter;     // plaza addition (2026-11-21, user: "가로등이 조금 더 산란되게, 최대 밝기범위는 유지"): x = level
                             // of a smooth glow under the bands, y = its falloff power (1 - d)^y, out to the light's range
                             // (past the outer band when the range is longer); the brighter of band and glow shows, so the
                             // bright inner band is unchanged. Unset = 0 = none.

bool LookLampBandsOn() { return _LookLampBands.y > 0; }

// distance to punctual additional light i as a fraction of its range (0 at the light, 1 at the range); 0 for directional.
// invRange = 1 / range (m), for anti-aliasing the band edges.
float LookLampDistance01(uint i, float3 positionWS, out float invRange)
{
#if USE_CLUSTER_LIGHT_LOOP
    int li = i;
#else
    int li = GetPerObjectLightIndex(i);
#endif
#if USE_STRUCTURED_BUFFER_FOR_LIGHT_DATA
    float4 p = _AdditionalLightsBuffer[li].position; float4 a = _AdditionalLightsBuffer[li].attenuation;
#else
    float4 p = _AdditionalLightsPosition[li]; float4 a = _AdditionalLightsAttenuation[li];
#endif
    invRange = sqrt(max(a.x, 0));                 // URP stores 1 / range^2
    if (p.w < 0.5) return 0;
    float3 v = p.xyz - positionWS;
    return length(v) * invRange;
}

// spot cone of light i (1 inside, 0 outside; 1 for point lights). Window lights are spots set just inside the glass and
// aimed out, so light only leaves through the window and the outside wall around it stays dark.
float LookLampCone(uint i, float3 lightDir)
{
#if USE_CLUSTER_LIGHT_LOOP
    int li = i;
#else
    int li = GetPerObjectLightIndex(i);
#endif
#if USE_STRUCTURED_BUFFER_FOR_LIGHT_DATA
    float4 a = _AdditionalLightsBuffer[li].attenuation; float4 s = _AdditionalLightsBuffer[li].spotDirection;
#else
    float4 a = _AdditionalLightsAttenuation[li]; float4 s = _AdditionalLightsSpotDir[li];
#endif
    return AngleAttenuation(s.xyz, lightDir, a.zw);
}

// band level (rgb, includes the outer tint); fw = band edge width in the same units as d (about one pixel)
float3 LookLampBand(float d, float fw)
{
    fw = max(fw, 1e-4);
    // _LookLampSoft.y (plaza addition): the outer edge loosens (1 + y) times as much as the inner one
    float wi = fw + _LookLampSoft.x * _LookLampBands.x, wo = fw + _LookLampSoft.x * _LookLampBands.y * (1 + max(_LookLampSoft.y, 0));
    float inner = 1 - smoothstep(-0.5, 0.5, (d - _LookLampBands.x) / wi);
    float outer = 1 - smoothstep(-0.5, 0.5, (d - _LookLampBands.y) / wo);
    float3 band = lerp(_LookLampBands.w * _LookLampOuterTint.rgb * outer, _LookLampBands.zzz, inner);
    // the fade runs to the outer band's edge (the same as to the range while the outer band reaches it, as before)
    float fade = pow(saturate(1 - d / max(_LookLampBands.y, 0.01)), max(_LookLampFade.y, 0.01));
    band *= lerp(1.0, fade, saturate(_LookLampFade.x));
    float3 scatter = _LookLampScatter.x * pow(saturate(1 - d), max(_LookLampScatter.y, 0.01)) * _LookLampOuterTint.rgb;
    return max(band, scatter);
}

// all lamps at a point: light colour x band level (x facing). twoSided = 1 for cards / blades (no facing test).
// px = size of one pixel in metres at this point (pass length(fwidth(positionWS)) computed outside any loop).
// Overlapping lamps don't add up: the brightest band wins, so a surface only ever shows unlit / outer / inner
// (three tones) and neighbouring pools merge into one shape instead of stacking rings.
float3 LookLampsAt(float3 positionWS, float2 screenUV, float3 N, float twoSided, float px)
{
    float3 sum = 0;
#if defined(_ADDITIONAL_LIGHTS)
    InputData inputData = (InputData)0;
    inputData.positionWS = positionWS;
    inputData.normalizedScreenSpaceUV = screenUV;
    uint pixelLightCount = GetAdditionalLightsCount();
    LIGHT_LOOP_BEGIN(pixelLightCount)
        Light l = GetAdditionalLight(lightIndex, positionWS);
        float ndl = dot(N, l.direction);
        if (LookLampBandsOn())
        {
            float invRange; float d = LookLampDistance01(lightIndex, positionWS, invRange);
            float facing = twoSided > 0.5 ? 1.0 : saturate(ndl * 8.0 + 0.4);
            float cone = smoothstep(0.3, 0.7, LookLampCone(lightIndex, l.direction));   // hard-ish cone edge
            sum = max(sum, l.color * LookLampBand(d, px * invRange) * facing * cone);
        }
        else sum += l.color * l.distanceAttenuation * (twoSided > 0.5 ? 1.0 : saturate(ndl));
    LIGHT_LOOP_END
#endif
    return sum;
}

#endif
