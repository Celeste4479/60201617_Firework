// Painterly foliage: each leaf mass is a cloud of camera-facing cards with a lobed, procedural silhouette (no
// textures). Cards carry the normal of their leaf mass, so the whole crown shades like soft round clumps with a
// two-tone (toon) light, violet/cool shadows from the look system and a warm rim when backlit.
// Vertex data (built by LookTrees): position = card centre, normal = clump normal, uv = card corner (0–1),
// uv2 = (size, seed), colour = rgb tint, a = how deep inside the crown (0 = outer, 1 = inner).
Shader "ConCat/Stylized Foliage"
{
    Properties
    {
        _Lit ("Lit colour", Color) = (0.42, 0.55, 0.2, 1)
        _Shade ("Shade colour", Color) = (0.1, 0.2, 0.14, 1)
        _Highlight ("Top highlight colour (yellow-green)", Color) = (0.62, 0.86, 0.3, 1)
        _Threshold ("Light / shade edge", Range(0, 1)) = 0.5
        _Softness ("Edge softness", Range(0.01, 0.4)) = 0.08
        _HiThreshold ("Highlight edge", Range(0, 1)) = 0.8
        _HiSoftness ("Highlight softness", Range(0.01, 0.4)) = 0.1
        _CardBulge ("Card bulge (clump detail)", Range(0, 1)) = 0.45
        _InnerDark ("Inner crown darkness", Range(0, 1)) = 0.45
        _Rim ("Backlit rim", Range(0, 3)) = 1.2
        _Ambient ("Ambient", Range(0, 1.5)) = 0.5
        _LobeAmount ("Leaf-edge lobes", Range(0, 0.3)) = 0.16
        _LeafTips ("Leaf tips on the card edge", Range(0, 0.4)) = 0
        _LeafCount ("Leaf tips per card", Range(5, 24)) = 13
        _CardVariation ("Value variation between cards", Range(0, 0.4)) = 0
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "TransparentCutout" "Queue" = "AlphaTest" }
        Cull Off

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float4 _Lit, _Shade, _Highlight; float _Threshold, _Softness, _HiThreshold, _HiSoftness, _CardBulge, _InnerDark, _Rim, _Ambient, _LobeAmount;
            float _LeafTips, _LeafCount, _CardVariation;
        CBUFFER_END

        struct A { float4 pos : POSITION; float3 n : NORMAL; float2 uv : TEXCOORD0; float2 uv2 : TEXCOORD1; float4 col : COLOR; };

        // expand the card around its centre, facing the current view (works for the shadow pass too)
        float3 CardWS(A a, out float3 right, out float3 up)
        {
            float3 c = TransformObjectToWorld(a.pos.xyz);
            right = normalize(UNITY_MATRIX_V[0].xyz); up = normalize(UNITY_MATRIX_V[1].xyz);
            float ang = a.uv2.y * 6.2831;
            float s = sin(ang), co = cos(ang);
            float2 q = (a.uv - 0.5) * a.uv2.x;
            q = float2(q.x * co - q.y * s, q.x * s + q.y * co);
            return c + right * q.x + up * q.y;
        }

        // lobed blob silhouette with pointed leaf tips round the rim; returns signed distance-ish (>0 inside)
        float Shape(float2 uv, float seed)
        {
            float2 p = uv * 2 - 1;
            float r = length(p), ang = atan2(p.y, p.x);
            float edge = 0.8 + _LobeAmount * sin(ang * 5 + seed * 40) + _LobeAmount * 0.6 * sin(ang * 9 + seed * 17);
            // 1 - |sin| has sharp peaks (leaf tips) and round notches between them; integer count keeps the seam closed
            float k = floor(_LeafCount + frac(seed * 13.7) * 5);
            float tip = 1 - abs(sin(ang * k * 0.5 + seed * 23));
            edge += _LeafTips * (tip * tip - 0.33);
            return edge - r;
        }
        ENDHLSL

        Pass
        {
            Name "Forward"
            Tags { "LightMode" = "UniversalForward" }
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile _ _SHADOWS_SOFT
            #pragma multi_compile _ _ADDITIONAL_LIGHTS
            #pragma multi_compile _ _CLUSTER_LIGHT_LOOP
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            #include "Assets/Shaders/Firework/Look/LookLamps.hlsl"
            #include "Assets/Shaders/Firework/Look/LookShadowTint.hlsl"

            struct V { float4 pos : SV_POSITION; float3 wp : TEXCOORD0; float3 n : TEXCOORD1; float2 uv : TEXCOORD2; float2 uv2 : TEXCOORD3; float4 col : COLOR; float3 r : TEXCOORD4; float3 u : TEXCOORD5; };
            V vert(A a)
            {
                V v; float3 r, u; v.wp = CardWS(a, r, u); v.pos = TransformWorldToHClip(v.wp);
                v.n = TransformObjectToWorldNormal(a.n); v.uv = a.uv; v.uv2 = a.uv2; v.col = a.col; v.r = r; v.u = u; return v;
            }
            half4 frag(V i) : SV_Target
            {
                float d = Shape(i.uv, i.uv2.y);
                clip(d);
                float2 p = i.uv * 2 - 1;
                // each card bulges a little so clumps get painted detail inside the mass
                float3 N = normalize(normalize(i.n) + (i.r * p.x + i.u * p.y) * _CardBulge);
                Light L = GetMainLight(TransformWorldToShadowCoord(i.wp));
                float ndl = dot(N, L.direction) * 0.5 + 0.5;
                float lit = smoothstep(_Threshold - _Softness, _Threshold + _Softness, ndl) * L.shadowAttenuation;

                float3 albedoLit = _Lit.rgb * i.col.rgb, albedoShade = _Shade.rgb * i.col.rgb;
                float3 shadowLight = LookShadowTint();      // shade side = shade colour x shadow tint
                float3 col = lerp(albedoShade * shadowLight, albedoLit * L.color, lit);
                // third tone: the sunniest tops of each leaf mass turn yellow-green
                float hi = smoothstep(_HiThreshold - _HiSoftness, _HiThreshold + _HiSoftness, ndl) * L.shadowAttenuation;
                col = lerp(col, _Highlight.rgb * i.col.rgb * L.color, hi);
                col += albedoShade * SampleSH(N) * _Ambient;
                col *= 1 - i.col.a * _InnerDark;
                col *= 1 + (frac(i.uv2.y * 7.31) - 0.5) * _CardVariation;   // leaf clusters read apart

                // warm rim where the light comes from behind the crown
                float3 V = normalize(_WorldSpaceCameraPos.xyz - i.wp);
                float back = pow(saturate(dot(V, -L.direction)), 3);
                float rim = pow(1 - saturate(dot(normalize(i.n), V)), 2);
                col += L.color * _Lit.rgb * back * rim * _Rim * (1 - i.col.a);
                col += albedoLit * LookLampsAt(i.wp, GetNormalizedScreenSpaceUV(i.pos), N, 1, length(fwidth(i.wp)));   // window lights in bands
                return half4(col, 1);
            }
            ENDHLSL
        }
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }
            ColorMask 0
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            struct V { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float seed : TEXCOORD1; };
            V vert(A a)
            {
                V v; float3 r, u; float3 wp = CardWS(a, r, u);
                v.pos = TransformWorldToHClip(wp);
            #if UNITY_REVERSED_Z
                v.pos.z = min(v.pos.z, UNITY_NEAR_CLIP_VALUE);
            #else
                v.pos.z = max(v.pos.z, UNITY_NEAR_CLIP_VALUE);
            #endif
                v.uv = a.uv; v.seed = a.uv2.y; return v;
            }
            half4 frag(V i) : SV_Target { clip(Shape(i.uv, i.seed)); return 0; }
            ENDHLSL
        }
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode" = "DepthOnly" }
            ColorMask R
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            struct V { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float seed : TEXCOORD1; };
            V vert(A a) { V v; float3 r, u; v.pos = TransformWorldToHClip(CardWS(a, r, u)); v.uv = a.uv; v.seed = a.uv2.y; return v; }
            half frag(V i) : SV_Target { clip(Shape(i.uv, i.seed)); return 0; }
            ENDHLSL
        }
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            struct V { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float seed : TEXCOORD1; float3 n : TEXCOORD2; };
            V vert(A a) { V v; float3 r, u; v.pos = TransformWorldToHClip(CardWS(a, r, u)); v.uv = a.uv; v.seed = a.uv2.y; v.n = TransformObjectToWorldNormal(a.n); return v; }
            // a = 1 marks leaf pixels for the ray-traced shadows (their rays start past their own sun-facing card)
            half4 frag(V i) : SV_Target { clip(Shape(i.uv, i.seed)); return half4(NormalizeNormalPerPixel(i.n), 1); }
            ENDHLSL
        }
    }
}
