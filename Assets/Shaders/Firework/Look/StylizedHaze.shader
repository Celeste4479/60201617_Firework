// Aerial perspective for the look system: distance haze + low-lying height haze, coloured warm toward the sun and
// cool away from it (matching the sky), with a glow where the haze is lit by the sun.
// Runs as a URP Full Screen Pass (needs the depth texture). All values are globals set by LookController.
Shader "ConCat/Stylized Haze"
{
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" }
        ZWrite Off ZTest Always Cull Off Blend Off

        Pass
        {
            Name "Haze"
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"

            float4 _LookSunDir;       // toward the main light
            float4 _LookFogSun;       // rgb haze colour toward the sun, a = 1 when the look system is active
            float4 _LookFogAway;      // rgb haze colour away from the sun, a = sun-side spread
            float4 _LookFogGlow;      // rgb in-scatter glow toward the sun, a = glow power
            float4 _LookFogParams;    // x distance density (/m), y start distance (m), z height density, w height falloff (/m)
            float4 _LookFogParams2;   // x height-haze base height (m), y max opacity, z far distance where haze reaches max

            half4 Frag(Varyings i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                float2 uv = i.texcoord;
                half4 col = SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, uv);
                if (_LookFogSun.a < 0.5) return col;

                float raw = SampleSceneDepth(uv);
            #if UNITY_REVERSED_Z
                if (raw <= 1e-6) return col;          // sky: already painted by the skybox
            #else
                if (raw >= 1 - 1e-6) return col;
            #endif
                float3 posWS = ComputeWorldSpacePosition(uv, raw, UNITY_MATRIX_I_VP);
                float3 ray = posWS - _WorldSpaceCameraPos.xyz;
                float dist = length(ray);
                float3 dir = ray / max(dist, 1e-4);

                // distance haze
                float d = max(dist - _LookFogParams.y, 0);
                float optical = d * _LookFogParams.x;

                // exponential height haze integrated along the ray (thick near the base height, thin above)
                float k = max(_LookFogParams.w, 1e-4);
                float camH = _WorldSpaceCameraPos.y - _LookFogParams2.x;
                float dy = ray.y;
                float heightTerm = _LookFogParams.z * exp(-k * camH) * dist;
                heightTerm *= abs(dy) > 1e-3 ? (1 - exp(-k * dy)) / (k * dy) : 1;
                // below the base height the haze is no thicker than at the base (otherwise it explodes exponentially)
                heightTerm = min(max(heightTerm, 0), _LookFogParams.z * dist);
                optical += heightTerm;

                float amount = 1 - exp(-optical);
                amount *= _LookFogParams2.y;

                // colour: warm toward the sun, cool away (same split as the sky), glow around the sun
                float3 sun = normalize(_LookSunDir.xyz + float3(0, 1e-4, 0));
                float2 dh = normalize(dir.xz + 1e-5), sh = normalize(sun.xz + 1e-5);
                float side = smoothstep(0, 1, pow(saturate(dot(dh, sh) * 0.5 + 0.5), _LookFogAway.a));
                float3 fogCol = lerp(_LookFogAway.rgb, _LookFogSun.rgb, side);
                fogCol += _LookFogGlow.rgb * pow(saturate(dot(dir, sun)), _LookFogGlow.a);

                col.rgb = lerp(col.rgb, fogCol, saturate(amount));
                return col;
            }
            ENDHLSL
        }
    }
}
