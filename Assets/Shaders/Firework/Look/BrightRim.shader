// Bright rim (test, 2026-11-16). The reference look: no dark outline, a thin near-white line on the silhouette, only
// where the surface is lit by the main light (gone in the shade band and in cast shadow), thicker where it faces the
// light. A pixel is on a silhouette when any of 8 neighbours at the line width is clearly farther (or sky), so outer
// outlines and inner overlaps (a tube in front of a tube) both get it and contact with the ground does not.
// The line colour is the main light's colour pulled toward white, times its brightness: white by day, a faint pale
// blue under the moon, warm at sunset. Width in 1080p pixels; fades with distance; grass has its own strength.
// Lamps (up to 16 nearest point / spot lights) draw the line too where their bands light a surface facing them, in the
// lamp's colour pulled toward white by the same rule; where several lights reach, the brightest line wins.
Shader "Hidden/ConCat/Bright Rim"
{
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }
        ZTest Always ZWrite Off Cull Off
        Pass
        {
            Name "BrightRim"
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Color.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareNormalsTexture.hlsl"

            TEXTURE2D_X(_ScreenSpaceShadowmapTexture);   // ray-traced sun shadow (1 lit, 0 shadowed), when present

            float4 _BRParams;   // x depth gap (fraction of this pixel's depth), y internal px per 1080p px, z min width, w max width (1080p px)
            float4 _BRParams2;  // x N.L where the line starts, y N.L where it is full width, z grass strength, w 1 = shadow texture bound
            float4 _BRFade;     // x fade start, y gone (m); zw the same for grass
            float4 _BRTexel;    // 1 / target size, zw = target size
            float4 _BRSun;      // xyz toward the main light
            float4 _BRColor;    // rgb line colour (linear), a opacity
            float4 _BRFoliage;  // x depth gap for leaves (fraction), y leaf strength
            float4 _BRStyle;    // x line from the surface (0 = light colour toward white, 1 = the surface's own lit colour lifted),
                                // y lift (x surface colour), z pull of the lifted colour toward the light's line colour, w strength where only sky is behind
            float4 _BRRoof;     // x depth gap when this pixel and the neighbour are both roof (tile rows), fraction
            float4 _BRTone;     // x whiteness, y brightness (x light), z max brightness - same rule for lamps as for the main light; w terrain strength
            // lamps (point / spot): the line also shows where a lamp's bands light the surface, in that lamp's colour
            #define BR_MAX_LAMPS 16
            float4 _BRLampParams;              // x count, y strength (0 = lamps ignored)
            float4 _BRLampPos[BR_MAX_LAMPS];   // xyz position, w 1 / range
            float4 _BRLampCol[BR_MAX_LAMPS];   // rgb colour x intensity (linear), w spot cone scale 1 / (cos inner - cos outer), 0 = point
            float4 _BRLampSpot[BR_MAX_LAMPS];  // xyz spot forward, w cos outer
            float4 _LookLampBands;             // lamp system globals (LookLamps.hlsl): x inner edge, y outer edge (fraction of range), z inner level, w outer level
            float4 _LookLampOuterTint;

            float LitRamp(float ndl) { return saturate((ndl - _BRParams2.x) / max(_BRParams2.y - _BRParams2.x, 1e-3)); }
            float3 LineColour(float3 light)
            {
                float lum = max(light.r, max(light.g, light.b));
                float3 hue = lum > 1e-4 ? light / lum : 1;
                return lerp(hue, 1, _BRTone.x) * min(lum * _BRTone.y, _BRTone.z);
            }

            // a neighbour behind a silhouette: clearly farther AND off this surface's own plane. The plane test keeps
            // flat ground seen at a low angle from counting (there the depth grows fast from pixel to pixel, which
            // turned whole fields white in the main scene, 2026-11-16) and corners of one object too.
            // returns 0 = not behind, 1 = an object behind, 2 = sky behind
            float Farther(float2 uv, float d0, float3 p0, float3 n0, float gap, bool roof0)
            {
                float raw = SampleSceneDepth(uv);
            #if UNITY_REVERSED_Z
                if (raw <= 0) return 2;                                         // sky
            #else
                if (raw >= 1) return 2;
            #endif
                // roof against roof (the next tile row): needs a bigger step, so tile rows get no dots
                if (roof0)
                {
                    float tk = SAMPLE_TEXTURE2D_X(_CameraNormalsTexture, sampler_CameraNormalsTexture, UnityStereoTransformScreenSpaceTex(uv)).a;
                    if (tk > 0.6 && tk < 0.7) gap = max(gap, _BRRoof.x);
                }
                if (LinearEyeDepth(raw, _ZBufferParams) <= d0 * (1 + gap)) return 0;
                float3 pk = ComputeWorldSpacePosition(uv, raw, UNITY_MATRIX_I_VP);
                return abs(dot(pk - p0, n0)) > 0.05 + 0.012 * d0 ? 1 : 0;
            }

            half4 Frag(Varyings i) : SV_Target
            {
                float2 uv = i.texcoord;
                half4 col = SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_PointClamp, uv);
                float raw = SampleSceneDepth(uv);
            #if UNITY_REVERSED_Z
                if (raw <= 0) return col;
            #else
                if (raw >= 1) return col;
            #endif
                float d0 = LinearEyeDepth(raw, _ZBufferParams);

                float4 n4 = SAMPLE_TEXTURE2D_X(_CameraNormalsTexture, sampler_CameraNormalsTexture, UnityStereoTransformScreenSpaceTex(uv));
                if (dot(n4.xyz, n4.xyz) < 0.25) return col;
                bool grass = n4.a > 0.2 && n4.a < 0.6;
                bool terrain = n4.a > 0.1 && n4.a < 0.2;                       // toon terrain writes 0.15
                bool foliage = n4.a > 0.7;                                     // leaves write 1
                float kind = grass ? _BRParams2.z : (terrain ? _BRTone.w : (foliage ? _BRFoliage.y : 1));
                if (kind <= 0) return col;
                float2 f = grass ? _BRFade.zw : _BRFade.xy;
                float keep = 1 - smoothstep(f.x, max(f.y, f.x + 1e-3), d0);
                if (keep <= 0) return col;

                // lit side only: N.L ramps the line in, cast shadow removes it
                float3 N = normalize(n4.xyz);
                float lit = LitRamp(dot(N, _BRSun.xyz));
                if (_BRParams2.w > 0.5)
                {
                    float sh = SAMPLE_TEXTURE2D_X(_ScreenSpaceShadowmapTexture, sampler_LinearClamp, uv).r;
                    lit *= saturate((sh - 0.5) / 0.3);
                }
                float3 lineCol = _BRColor.rgb;
                float best = lit * Luminance(lineCol);

                // lamps: inside a lamp's bands (same edges and levels as the lamp shading) and facing it
                if (_BRLampParams.x > 0 && _BRLampParams.y > 0)
                {
                    float3 wp = ComputeWorldSpacePosition(uv, raw, UNITY_MATRIX_I_VP);
                    [loop] for (int li = 0; li < BR_MAX_LAMPS; li++)
                    {
                        if (li >= (int)_BRLampParams.x) break;
                        float3 dl = _BRLampPos[li].xyz - wp;
                        float dist = length(dl);
                        float d = dist * _BRLampPos[li].w;
                        if (d >= 1) continue;
                        float3 L = dl / max(dist, 1e-4);
                        float level; float3 tint = 1;
                        if (_LookLampBands.y > 0)
                        {
                            bool inner = d < _LookLampBands.x;
                            level = inner ? _LookLampBands.z : (d < _LookLampBands.y ? _LookLampBands.w : 0);
                            tint = inner ? 1 : _LookLampOuterTint.rgb;
                        }
                        else level = (1 - d) * (1 - d);
                        if (level <= 0) continue;
                        float cone = 1;
                        if (_BRLampCol[li].w > 0)
                        {
                            float c = saturate((dot(_BRLampSpot[li].xyz, -L) - _BRLampSpot[li].w) * _BRLampCol[li].w);
                            cone = smoothstep(0.3, 0.7, c * c);
                        }
                        float l = LitRamp(dot(N, L)) * cone;
                        if (l <= 0) continue;
                        float3 lc = LineColour(_BRLampCol[li].rgb * tint * level * _BRLampParams.y);
                        float w = l * Luminance(lc);
                        if (w > best) { best = w; lineCol = lc; }
                        lit = max(lit, l);
                    }
                }
                if (lit <= 0) return col;

                // silhouette: any of 8 neighbours at the line width clearly farther
                float r = lerp(_BRParams.z, _BRParams.w, lit) * _BRParams.y;
                const float2 dirs[8] = { float2(1, 0), float2(-1, 0), float2(0, 1), float2(0, -1),
                                         float2(0.707, 0.707), float2(-0.707, 0.707), float2(0.707, -0.707), float2(-0.707, -0.707) };
                bool anyObject = false, anySky = false;
                float3 p0 = ComputeWorldSpacePosition(uv, raw, UNITY_MATRIX_I_VP);
                // leaves: a bigger gap, so only the crown's outline is drawn, not every leaf card in front of another
                float gap = foliage ? _BRFoliage.x : _BRParams.x;
                bool roof0 = n4.a > 0.6 && n4.a < 0.7;
                [unroll] for (int k = 0; k < 8; k++)
                {
                    float b = Farther(uv + dirs[k] * r * _BRTexel.xy, d0, p0, N, gap, roof0);
                    anyObject = anyObject || b == 1; anySky = anySky || b == 2;
                }
                if (!anyObject && !anySky) return col;

                // line colour: the light's colour toward white, or (x) the surface's own lit colour lifted and pulled a
                // little toward that light colour - a green crown gets a light-green edge, a white wall a near-white one
                float3 lifted = lerp(col.rgb * _BRStyle.y, lineCol, _BRStyle.z);
                float lm = max(lifted.r, max(lifted.g, lifted.b));
                lifted *= lm > _BRTone.z ? _BRTone.z / lm : 1;
                lineCol = lerp(lineCol, lifted, _BRStyle.x);

                float a = _BRColor.a * keep * kind * smoothstep(0, 0.15, lit) * (anyObject ? 1 : _BRStyle.w);
                return half4(lerp(col.rgb, lineCol, a), col.a);
            }
            ENDHLSL
        }
    }
}
