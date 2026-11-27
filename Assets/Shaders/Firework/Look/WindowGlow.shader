// Window panes that glow warm in the evening / at night. Brightness comes from the look system (_LookWindow), so
// windows are dark glass by day and lit after sunset. Vertex colour R = per-window random (brightness / flicker),
// G = 1 for panes that should never light (optional). Use this material on window parts of Blender models too.
// Day glow (2026-11-18, palace ballroom): with _DayGlow alpha > 0 the glass is not dark by day but a warm vertical
// gradient (heights above the object's origin) with soft bright cores repeated along the object's x axis - the
// chandeliers behind tall windows. Off by default: every other glass material is unchanged.
Shader "ConCat/Window Glow"
{
    Properties
    {
        _DarkGlass ("Unlit glass", Color) = (0.09, 0.08, 0.1, 1)
        _Frame ("Frame / mullion colour", Color) = (0.12, 0.08, 0.06, 1)
        _Mullions ("Mullions (cross bars)", Range(0, 1)) = 1
        _Variation ("Per-window brightness variation", Range(0, 1)) = 0.45
        _Flicker ("Candle flicker", Range(0, 0.4)) = 0.08
        [Toggle] _ModelGlass ("Model glass (no UVs / vertex colours: frames are modelled; one random per object)", Float) = 0
        _LitShare ("Model glass: share of buildings with lit windows", Range(0, 1)) = 0.85
        // set per building by LookWindows (MaterialPropertyBlock) so glass and window lights agree; -1 = decide here
        [HideInInspector] _WindowOn ("Window on (-1 = random by position)", Float) = -1
        _DayGlow ("Day glow: colour at the bottom (alpha 0 = off)", Color) = (0, 0, 0, 0)
        _DayGlowTop ("Day glow: colour at the top", Color) = (0, 0, 0, 0)
        _DayGlowY ("Day glow: height of the bottom / the top above the object's origin", Vector) = (0, 10, 0, 0)
        _DayGlowSpot ("Day glow cores: spacing along x (0 = none), height, radius x, radius y", Vector) = (0, 0, 1, 1)
        _DayGlowSpotCol ("Day glow cores: colour (alpha = strength)", Color) = (1, 1, 1, 0)
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" "Queue" = "Geometry" }
        Pass
        {
            Name "Forward"
            Tags { "LightMode" = "UniversalForward" }
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            CBUFFER_START(UnityPerMaterial)
                float4 _DarkGlass, _Frame; float _Mullions, _Variation, _Flicker; float _ModelGlass, _LitShare, _WindowOn;
                float4 _DayGlow, _DayGlowTop, _DayGlowY, _DayGlowSpot, _DayGlowSpotCol;
            CBUFFER_END
            float4 _LookWindow;   // rgb = lit window colour (HDR), a = how lit (0 day … 1 night)

            struct A { float4 pos : POSITION; float2 uv : TEXCOORD0; float4 col : COLOR; };
            struct V { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; float4 col : COLOR; float2 rel : TEXCOORD1; };
            V vert(A a)
            {
                V v; v.pos = TransformObjectToHClip(a.pos.xyz); v.uv = a.uv; v.col = a.col;
                // position relative to the object's origin: along the object's x axis, and height (world units)
                float3 d = TransformObjectToWorld(a.pos.xyz) - float3(UNITY_MATRIX_M[0].w, UNITY_MATRIX_M[1].w, UNITY_MATRIX_M[2].w);
                float3 ax = normalize(float3(UNITY_MATRIX_M[0].x, UNITY_MATRIX_M[1].x, UNITY_MATRIX_M[2].x));
                v.rel = float2(dot(d, ax), d.y);
                return v;
            }

            half4 frag(V v) : SV_Target
            {
                float r = v.col.r;
                // frame border + cross mullions
                float2 uv = v.uv;
                float border = step(uv.x, 0.08) + step(0.92, uv.x) + step(uv.y, 0.06) + step(0.94, uv.y);
                float cross = (step(abs(uv.x - 0.5), 0.035) + step(abs(uv.y - 0.55), 0.03)) * _Mullions;
                float frame = saturate(border + cross);

                // some windows stay dark, the rest vary in brightness and flicker like candles
                float on = step(0.18, r) * (1 - v.col.g);
                if (_ModelGlass > 0.5)
                {
                    // glass of a modelled building: frames are geometry, one random per object (from its position)
                    float3 op = float3(UNITY_MATRIX_M[0].w, UNITY_MATRIX_M[1].w, UNITY_MATRIX_M[2].w);
                    r = frac(sin(dot(op.xz, float2(12.9898, 78.233))) * 43758.5453);
                    frame = 0;
                    on = _LitShare >= 0.999 ? 1 : (_WindowOn >= 0 ? _WindowOn : step(r, _LitShare));   // lamps (share 1) always on
                    r = frac(r * 3.7 + 0.31);
                }
                float bright = lerp(1 - _Variation, 1, frac(r * 7.13));
                float flick = 1 + _Flicker * (sin(_Time.y * (5.0 + r * 4) + r * 31) * 0.6 + sin(_Time.y * (11.3 + r * 7) + r * 17) * 0.4);
                // warmer and brighter toward the bottom of the pane (light source inside, below)
                // saturate: modelled glass carries UVs in metres (v = height); unclamped, the gradient went negative above
                // 3.3 m and every upper-floor window turned black at night (palace grounds, 2026-11-18)
                float grad = lerp(1.15, 0.8, saturate(uv.y));
                float3 lit = _LookWindow.rgb * bright * flick * grad;
                float3 dark = _DarkGlass.rgb;
                if (_DayGlow.a > 0.001)
                {
                    float t = saturate((v.rel.y - _DayGlowY.x) / max(_DayGlowY.y - _DayGlowY.x, 0.01));
                    dark = lerp(_DayGlow.rgb, _DayGlowTop.rgb, t);
                    if (_DayGlowSpot.x > 0.001)
                    {
                        float2 q = float2((frac(v.rel.x / _DayGlowSpot.x + 0.5) - 0.5) * _DayGlowSpot.x, v.rel.y - _DayGlowSpot.y) / max(_DayGlowSpot.zw, 0.01);
                        dark = lerp(dark, _DayGlowSpotCol.rgb, _DayGlowSpotCol.a * exp(-dot(q, q)));
                    }
                }
                float3 glass = lerp(dark, lit, saturate(_LookWindow.a) * on);
                return half4(lerp(glass, _Frame.rgb, frame), 1);
            }
            ENDHLSL
        }
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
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
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            float4 vert(float4 p : POSITION) : SV_POSITION { return TransformObjectToHClip(p.xyz); }
            half frag() : SV_Target { return 0; }
            ENDHLSL
        }
    }
}
