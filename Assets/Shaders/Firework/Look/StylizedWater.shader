// Stylized water for rivers / ponds: depth-tinted colour (shallow → deep), reflection of the look system's sky
// colours (warm toward the sun, cool away), toon sun glints, shoreline foam and flow streaks.
// River meshes from the map importer: uv.x = across (0–1), uv.y = along the flow (in river widths).
Shader "ConCat/Stylized Water"
{
    Properties
    {
        [Header(Colour)]
        _Shallow ("Shallow", Color) = (0.32, 0.62, 0.62, 1)
        _Deep ("Deep", Color) = (0.08, 0.22, 0.32, 1)
        _DepthRange ("Depth for full deep colour (m)", Float) = 2.2
        _ShallowAlpha ("Opacity at the edge", Range(0, 1)) = 0.35
        _Reflection ("Sky reflection", Range(0, 1)) = 0.65

        [Header(Surface)]
        _FlowSpeed ("Flow speed", Float) = 0.35
        _RippleScale ("Ripple scale", Float) = 2.5
        _RippleStrength ("Ripple strength", Range(0, 1)) = 0.35

        [Header(Highlights)]
        _Glint ("Sun glints", Range(0, 4)) = 1.6
        _GlintSize ("Glint threshold", Range(0.8, 0.999)) = 0.965
        _FoamColor ("Foam", Color) = (0.95, 0.93, 0.88, 1)
        _FoamDistance ("Shore foam width (m)", Float) = 0.45
        _Streaks ("Flow streaks", Range(0, 1)) = 0.35
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Transparent" "Queue" = "Transparent-10" }
        Pass
        {
            Name "Forward"
            Tags { "LightMode" = "UniversalForward" }
            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off
            Cull Back
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Shallow, _Deep, _FoamColor;
                float _DepthRange, _ShallowAlpha, _Reflection, _FlowSpeed, _RippleScale, _RippleStrength;
                float _Glint, _GlintSize, _FoamDistance, _Streaks;
            CBUFFER_END
            // sky colours from the look system (linear)
            float4 _LookSkyHorizonSun, _LookSkyHorizonAway, _LookSkyHighSun, _LookSkyHighAway, _LookSkyZenith;
            float4 _LookSunDir;

            struct A { float4 pos : POSITION; float2 uv : TEXCOORD0; };
            struct V { float4 pos : SV_POSITION; float3 wp : TEXCOORD0; float2 uv : TEXCOORD1; float4 sp : TEXCOORD2; };

            V vert(A a)
            {
                V v; v.wp = TransformObjectToWorld(a.pos.xyz); v.pos = TransformWorldToHClip(v.wp);
                v.uv = a.uv; v.sp = ComputeScreenPos(v.pos); return v;
            }

            float h2(float2 p) { p = frac(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return frac(p.x * p.y); }
            float vn(float2 p) { float2 i = floor(p), f = frac(p); f = f * f * (3 - 2 * f);
                return lerp(lerp(h2(i), h2(i + float2(1, 0)), f.x), lerp(h2(i + float2(0, 1)), h2(i + 1), f.x), f.y); }
            float ripples(float2 p, float t)
            {
                return vn(p + float2(0, -t)) * 0.6 + vn(p * 2.3 + float2(3.1, -t * 1.7)) * 0.4;
            }

            float3 SkyAt(float3 dir)
            {
                float2 dh = normalize(dir.xz + 1e-5), sh = normalize(_LookSunDir.xz + 1e-5);
                float side = smoothstep(0, 1, saturate(dot(dh, sh) * 0.5 + 0.5));
                float3 hor = lerp(_LookSkyHorizonAway.rgb, _LookSkyHorizonSun.rgb, side);
                float3 high = lerp(_LookSkyHighAway.rgb, _LookSkyHighSun.rgb, side);
                float e = saturate(dir.y) * 0.45;   // stylized: favour the warm horizon colours in reflections
                float3 c = lerp(hor, high, smoothstep(0, 0.3, e));
                return lerp(c, _LookSkyZenith.rgb, smoothstep(0.3, 0.8, e));
            }

            half4 frag(V i) : SV_Target
            {
                float2 suv = i.sp.xy / i.sp.w;
                float sceneEye = LinearEyeDepth(SampleSceneDepth(suv), _ZBufferParams);
                float surfEye = LinearEyeDepth(i.pos.z, _ZBufferParams);
                float depth = max(sceneEye - surfEye, 0);   // water thickness along the view ray

                float3 V = normalize(_WorldSpaceCameraPos.xyz - i.wp);
                float t = _Time.y * _FlowSpeed;

                // ripple normal from noise slopes in uv space, mapped to world via screen derivatives
                float2 p = i.uv * float2(1, 1) * _RippleScale;
                float e = 0.05;
                float hC = ripples(p, t), hX = ripples(p + float2(e, 0), t), hY = ripples(p + float2(0, e), t);
                float2 g = float2(hX - hC, hY - hC) / e * _RippleStrength * 0.1;
                float3 dpdx = ddx(i.wp), dpdy = ddy(i.wp); float2 duvdx = ddx(i.uv), duvdy = ddy(i.uv);
                float det = duvdx.x * duvdy.y - duvdx.y * duvdy.x;
                float3 T = normalize((dpdx * duvdy.y - dpdy * duvdx.y) * sign(det) + 1e-5);
                float3 B = normalize((dpdy * duvdx.x - dpdx * duvdy.x) * sign(det) + 1e-5);
                float3 N = normalize(float3(0, 1, 0) - T * g.x - B * g.y);

                Light L = GetMainLight();
                // body colour: shallow → deep, lit by the sun colour and ambient
                float3 body = lerp(_Shallow.rgb, _Deep.rgb, saturate(depth / max(_DepthRange, 0.01)));
                body *= L.color * 0.35 * saturate(dot(N, L.direction) + 0.3) + SampleSH(N) * 0.9;

                // sky reflection (stronger at grazing angles)
                float3 R = reflect(-V, N);
                // stylized: a strong base reflection so water reads as a mirror of the sky from any angle
                float fres = 0.45 + 0.55 * pow(1 - saturate(dot(N, V)), 3);
                float3 col = lerp(body, SkyAt(R), fres * _Reflection);

                // toon sun glints: hard-edged sparkles where the reflection points at the sun
                float spec = saturate(dot(R, L.direction));
                float sparkle = step(_GlintSize, spec) * step(0.45, vn(p * 3 + t * 2));
                col += L.color * _Glint * sparkle;

                // flow streaks: thin light lines stretched along the current
                float streak = smoothstep(0.78, 0.82, vn(float2(i.uv.x * 7, i.uv.y * 0.6 - t * 1.4)));
                col = lerp(col, _FoamColor.rgb * (L.color * 0.5 + SampleSH(N)), streak * _Streaks * 0.5);

                // shoreline foam (toon band) where the water gets thin
                float foamN = vn(i.wp.xz * 2 + t);
                float foam = step(depth, _FoamDistance * (0.6 + 0.8 * foamN));
                col = lerp(col, _FoamColor.rgb * (L.color * 0.6 + SampleSH(float3(0, 1, 0))), foam * 0.85);

                float alpha = lerp(_ShallowAlpha, 1, saturate(depth / max(_DepthRange * 0.6, 0.01)));
                alpha = max(alpha, foam * 0.9);
                alpha = max(alpha, fres * _Reflection);
                return half4(col, saturate(alpha));
            }
            ENDHLSL
        }
    }
}
