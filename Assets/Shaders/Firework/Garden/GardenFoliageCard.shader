// Garden planting in the look pack's style (2026-11-18): textured leaf / flower cards (hedge, rose vine, flower bush,
// topiary, tree crowns). The pack's own "ConCat/Stylized Foliage" draws procedural camera-facing cards built by its tree
// generator, so it cannot draw these meshes; this shader lights the garden's cards by the same rules instead:
//   shade side = colour x the look's shadow tint, lit side = colour x sunlight, plus a little sky light
//   (LookShadowTint.hlsl), lamps in bands (LookLamps.hlsl), and "leaves" (1) written to the normals buffer so the
//   bright rim draws a crown's outline and not a line round every card.
// Vertex colour, as the garden meshes carry it:
//   hedge, vine, bush, topiary : A = brightness (hedge: height, 0 foot .. 1 top), B = 1 hides the card when seen edge-on
//   trees                      : RGB = colour multiplier (deep green below, lighter above)
// Cards keep their stored normal on both faces (they are wound to match it), so a card never lights from behind.
Shader "Garden/Toon Foliage Card"
{
    Properties
    {
        [MainTexture] _BaseMap ("Leaf sheet (RGB colour, A cut-out)", 2D) = "white" {}
        [MainColor] _BaseColor ("Tint", Color) = (1, 1, 1, 1)
        _Cutoff ("Alpha cut-off (0 = solid surface)", Range(0, 1)) = 0.5
        [Enum(UnityEngine.Rendering.CullMode)] _Cull ("Cull (Off = two-sided)", Float) = 0

        [Header(Vertex colour)]
        [Toggle] _VertexBrightness ("Vertex alpha = brightness", Float) = 1
        [Toggle] _VertexTint ("Vertex RGB = colour multiplier (trees)", Float) = 0
        [Toggle] _EdgeFade ("Hide cards seen edge-on (where vertex blue = 1)", Float) = 1
        _EdgeFadeRange ("Edge-on: hidden below x, whole above y (|N.V|)", Vector) = (0.2, 0.34, 0, 0)

        [Header(Hedge mask sheet (R highlight G shade B variation A cut out))]
        [Toggle] _HedgeMask ("The texture is the hedge mask (no colour in it)", Float) = 0
        _HedgeLow ("Hedge colour at the foot", Color) = (0.12, 0.30, 0.20, 1)
        _HedgeHigh ("Hedge colour at the top", Color) = (0.40, 0.66, 0.23, 1)
        _HedgeHighlight ("Hedge leaf highlight", Color) = (0.68, 0.83, 0.38, 1)

        [Header(Toon light)]
        _Threshold ("Light / shade edge (half Lambert)", Range(0, 1)) = 0.5
        _Softness ("Edge softness", Range(0.01, 0.4)) = 0.18
        _ReceiveShadows ("Receive shadows", Range(0, 1)) = 1
        _Round ("Light the plant as one round mass (0 = each card by its own normal)", Range(0, 1)) = 0
        _RoundCentre ("Centre of that mass (object space, m)", Vector) = (0, 0.5, 0, 0)

        [Header(Greens)]
        _GreenSaturation ("Saturation of the green leaves, this material (x the time of day's, PlazaSky; flowers keep theirs)", Range(0, 1.5)) = 1
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "TransparentCutout" "Queue" = "AlphaTest" }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Color.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float4 _BaseMap_ST;
            float4 _BaseColor;
            float4 _EdgeFadeRange;
            float4 _HedgeLow, _HedgeHigh, _HedgeHighlight;
            float4 _RoundCentre;
            float _Cutoff, _Cull, _VertexBrightness, _VertexTint, _EdgeFade, _HedgeMask;
            float _Threshold, _Softness, _ReceiveShadows, _Round;
            float _GreenSaturation;
        CBUFFER_END
        TEXTURE2D(_BaseMap); SAMPLER(sampler_BaseMap);

        // cut-out: the sheet's alpha, and for flagged cards a fade as they turn edge-on to the eye
        float CardAlpha(float texA, float3 wp, float flag, bool edgeFade)
        {
            float a = texA;
            if (edgeFade && _EdgeFade > 0.5)
            {
                float3 fn = cross(ddy(wp), ddx(wp));
                float len = length(fn);
                if (len > 1e-12)
                {
                    float facing = abs(dot(fn / len, GetWorldSpaceNormalizeViewDir(wp)));
                    float f = saturate((facing - _EdgeFadeRange.x) / max(_EdgeFadeRange.y - _EdgeFadeRange.x, 1e-3));
                    a *= lerp(1.0, f, saturate(flag));
                }
            }
            return a;
        }

        // hedge: the colour is put together from the mask the way the Blender material does it
        float3 HedgeColour(float4 m, float4 vc)
        {
            float3 c = lerp(_HedgeLow.rgb, _HedgeHigh.rgb, vc.a) * (m.g + 0.3);
            c = lerp(c, _HedgeHighlight.rgb, m.r * 0.42 * (vc.a * 0.42 + 0.4));
            float3 hsv = RgbToHsv(max(c, 0));
            hsv.x = frac(hsv.x + (m.b - 0.5) * 0.06 + (vc.g - 0.5) * 0.02 + 1.0);
            hsv.z *= 0.92 + m.b * 0.1 + vc.r * 0.06;
            return HsvToRgb(hsv);
        }

        // plaza (2026-11-21, user: "초록 색부터 낮추기"): only green hues (yellow-green to blue-green, 60 - 170 deg, eased in and
        // out) move toward their luminance, so leaves calm down and the pink / white flowers on the same sheet keep their colour
        // the factor = this material's own (_GreenSaturation, 1 by default) x the time of day's (_PlazaGreenSaturation, set by
        // PlazaSky from its day / evening / night values; 0 = not set, taken as 1)
        float _PlazaGreenSaturation;
        float3 GreenSaturate(float3 c)
        {
            float k = _GreenSaturation * (_PlazaGreenSaturation > 0.0 ? _PlazaGreenSaturation : 1.0);
            if (abs(k - 1.0) < 1e-3) return c;
            float h = RgbToHsv(max(c, 0)).x * 360.0;
            float w = smoothstep(45.0, 70.0, h) * (1.0 - smoothstep(165.0, 190.0, h));
            float l = dot(c, float3(0.2126, 0.7152, 0.0722));
            return lerp(c, max(lerp(l.xxx, c, k), 0), w);
        }
        ENDHLSL

        Pass
        {
            Name "Forward"
            Tags { "LightMode" = "UniversalForward" }
            Cull [_Cull]
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile_fragment _ _SHADOWS_SOFT _SHADOWS_SOFT_LOW _SHADOWS_SOFT_MEDIUM _SHADOWS_SOFT_HIGH
            #pragma multi_compile _ _ADDITIONAL_LIGHTS
            #pragma multi_compile _ _CLUSTER_LIGHT_LOOP
            #pragma multi_compile_fragment _ _SCREEN_SPACE_OCCLUSION   // plaza (2026-11-21): toon AO
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            #include "Assets/Shaders/Firework/Look/LookLamps.hlsl"
            #include "Assets/Shaders/Firework/Look/LookShadowTint.hlsl"
            #include "Assets/Shaders/Firework/Plaza/PlazaToonAO.hlsl"

            struct A { float4 pos : POSITION; float3 n : NORMAL; float2 uv : TEXCOORD0; float4 col : COLOR; };
            struct V { float4 pos : SV_POSITION; float3 wp : TEXCOORD0; float3 n : TEXCOORD1; float2 uv : TEXCOORD2; float4 col : TEXCOORD3; float3 rn : TEXCOORD4; };

            V vert(A a)
            {
                V v;
                v.wp = TransformObjectToWorld(a.pos.xyz);
                v.pos = TransformWorldToHClip(v.wp);
                v.n = TransformObjectToWorldNormal(a.n);
                float3 away = a.pos.xyz - _RoundCentre.xyz;
                v.rn = dot(away, away) > 1e-8 ? TransformObjectToWorldNormal(away) : v.n;
                v.uv = TRANSFORM_TEX(a.uv, _BaseMap);
                v.col = a.col;
                return v;
            }

            half4 frag(V i) : SV_Target
            {
                float4 tex = SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv);
                clip(CardAlpha(tex.a, i.wp, i.col.b, true) - _Cutoff);

                float3 albedo = _HedgeMask > 0.5 ? HedgeColour(tex, i.col) : tex.rgb;
                albedo *= _BaseColor.rgb;
                albedo *= lerp(1.0.xxx, i.col.rgb, _VertexTint);
                if (_HedgeMask < 0.5) albedo *= lerp(1.0, i.col.a, _VertexBrightness);
                albedo = GreenSaturate(albedo);

                float3 N = normalize(lerp(normalize(i.n), normalize(i.rn), _Round));
                Light L = GetMainLight(TransformWorldToShadowCoord(i.wp));
                float ndl = dot(N, L.direction) * 0.5 + 0.5;
                float lit = smoothstep(_Threshold - _Softness, _Threshold + _Softness, ndl);
                lit *= lerp(1.0, L.shadowAttenuation, _ReceiveShadows);

                // plaza (2026-11-21): screen-space AO, in full on the shade tint and sky light, a little on the sunlight
                // (LookToonLight with the occlusion inside)
                float2 ao = PlazaToonAO(GetNormalizedScreenSpaceUV(i.pos));
                float3 col = albedo * (lerp(LookShadowTint() * ao.x, L.color * ao.y, saturate(lit)) + SampleSH(N) * LookToonAmbient() * ao.x);
                col += albedo * LookLampsAt(i.wp, GetNormalizedScreenSpaceUV(i.pos), N, 1, length(fwidth(i.wp)));   // lamps in bands
                return half4(col, 1);
            }
            ENDHLSL
        }

        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }
            ZWrite On ZTest LEqual ColorMask 0
            Cull [_Cull]
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"
            float3 _LightDirection;
            float3 _LightPosition;
            struct A { float4 pos : POSITION; float3 n : NORMAL; float2 uv : TEXCOORD0; };
            struct V { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };
            V vert(A a)
            {
                V v;
                float3 wp = TransformObjectToWorld(a.pos.xyz);
                float3 n = TransformObjectToWorldNormal(a.n);
            #if _CASTING_PUNCTUAL_LIGHT_SHADOW
                float3 dir = normalize(_LightPosition - wp);
            #else
                float3 dir = _LightDirection;
            #endif
                float4 cs = TransformWorldToHClip(ApplyShadowBias(wp, n, dir));
            #if UNITY_REVERSED_Z
                cs.z = min(cs.z, UNITY_NEAR_CLIP_VALUE);
            #else
                cs.z = max(cs.z, UNITY_NEAR_CLIP_VALUE);
            #endif
                v.pos = cs;
                v.uv = TRANSFORM_TEX(a.uv, _BaseMap);
                return v;
            }
            half4 frag(V i) : SV_Target
            {
                clip(SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv).a - _Cutoff);   // a card casts its leaves' shadow, whatever the eye's angle
                return 0;
            }
            ENDHLSL
        }

        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }
            Cull [_Cull]
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            struct A { float4 pos : POSITION; float3 n : NORMAL; float2 uv : TEXCOORD0; float4 col : COLOR; };
            struct V { float4 pos : SV_POSITION; float3 wp : TEXCOORD0; float3 n : TEXCOORD1; float2 uv : TEXCOORD2; float flag : TEXCOORD3; float3 rn : TEXCOORD4; };
            V vert(A a)
            {
                V v;
                v.wp = TransformObjectToWorld(a.pos.xyz);
                v.pos = TransformWorldToHClip(v.wp);
                v.n = TransformObjectToWorldNormal(a.n);
                float3 away = a.pos.xyz - _RoundCentre.xyz;
                v.rn = dot(away, away) > 1e-8 ? TransformObjectToWorldNormal(away) : v.n;
                v.uv = TRANSFORM_TEX(a.uv, _BaseMap);
                v.flag = a.col.b;
                return v;
            }
            half4 frag(V i) : SV_Target
            {
                clip(CardAlpha(SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv).a, i.wp, i.flag, true) - _Cutoff);
                float3 n = normalize(lerp(normalize(i.n), normalize(i.rn), _Round));
                return half4(n, 1);   // a = 1: leaves (bright rim and the other post passes treat a crown as one shape)
            }
            ENDHLSL
        }

        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode" = "DepthOnly" }
            ColorMask R
            Cull [_Cull]
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            struct A { float4 pos : POSITION; float2 uv : TEXCOORD0; float4 col : COLOR; };
            struct V { float4 pos : SV_POSITION; float3 wp : TEXCOORD0; float2 uv : TEXCOORD1; float flag : TEXCOORD2; };
            V vert(A a)
            {
                V v;
                v.wp = TransformObjectToWorld(a.pos.xyz);
                v.pos = TransformWorldToHClip(v.wp);
                v.uv = TRANSFORM_TEX(a.uv, _BaseMap);
                v.flag = a.col.b;
                return v;
            }
            half frag(V i) : SV_Target
            {
                clip(CardAlpha(SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv).a, i.wp, i.flag, true) - _Cutoff);
                return 0;
            }
            ENDHLSL
        }
    }
    FallBack Off
}
