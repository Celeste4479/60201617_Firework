// Simple toon-lit bark for generated tree trunks / branches; shadows take the look system's shadow colour.
Shader "ConCat/Stylized Bark"
{
    Properties
    {
        _Color ("Bark", Color) = (0.32, 0.22, 0.16, 1)
        _Softness ("Edge softness", Range(0.01, 0.4)) = 0.12
        _Ambient ("Ambient", Range(0, 1.5)) = 0.5
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" "Queue" = "Geometry" }
        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
        CBUFFER_START(UnityPerMaterial) float4 _Color; float _Softness, _Ambient; CBUFFER_END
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
            struct A { float4 pos : POSITION; float3 n : NORMAL; };
            struct V { float4 pos : SV_POSITION; float3 wp : TEXCOORD0; float3 n : TEXCOORD1; };
            V vert(A a) { V v; v.wp = TransformObjectToWorld(a.pos.xyz); v.pos = TransformWorldToHClip(v.wp); v.n = TransformObjectToWorldNormal(a.n); return v; }
            half4 frag(V i) : SV_Target
            {
                float3 N = normalize(i.n);
                Light L = GetMainLight(TransformWorldToShadowCoord(i.wp));
                float lit = smoothstep(0.5 - _Softness, 0.5 + _Softness, dot(N, L.direction) * 0.5 + 0.5) * L.shadowAttenuation;
                float3 sh = LookShadowTint();               // shade side = bark colour x shadow tint
                float3 col = _Color.rgb * lerp(sh * 0.7, L.color, lit) + _Color.rgb * SampleSH(N) * _Ambient;
                col += _Color.rgb * LookLampsAt(i.wp, GetNormalizedScreenSpaceUV(i.pos), N, 0, length(fwidth(i.wp)));   // window lights in bands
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
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"
            float3 _LightDirection;
            struct A { float4 pos : POSITION; float3 n : NORMAL; };
            float4 vert(A a) : SV_POSITION
            {
                float3 wp = TransformObjectToWorld(a.pos.xyz); float3 n = TransformObjectToWorldNormal(a.n);
                float4 cs = TransformWorldToHClip(ApplyShadowBias(wp, n, _LightDirection));
            #if UNITY_REVERSED_Z
                cs.z = min(cs.z, UNITY_NEAR_CLIP_VALUE);
            #else
                cs.z = max(cs.z, UNITY_NEAR_CLIP_VALUE);
            #endif
                return cs;
            }
            half4 frag() : SV_Target { return 0; }
            ENDHLSL
        }
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            struct A { float4 pos : POSITION; float3 n : NORMAL; };
            struct V { float4 pos : SV_POSITION; float3 n : TEXCOORD0; };
            V vert(A a) { V v; v.pos = TransformObjectToHClip(a.pos.xyz); v.n = TransformObjectToWorldNormal(a.n); return v; }
            half4 frag(V v) : SV_Target { return half4(NormalizeNormalPerPixel(v.n), 0); }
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
            float4 vert(float4 p : POSITION) : SV_POSITION { return TransformObjectToHClip(p.xyz); }
            half frag() : SV_Target { return 0; }
            ENDHLSL
        }
    }
}
