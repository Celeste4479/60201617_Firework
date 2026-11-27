// GARDEN COPY of the look pack's "ConCat/Ramp Toon" (Assets/Look/Shaders/RampToon.shader), made 2026-11-18 by
// make_garden_ramp_toon.ps1. Everything is the pack's shader, unchanged, plus three additions for the garden pieces:
//   _BumpMap / _BumpScale : the normal map baked from the high poly (the pack's shader has none)
//   _EmissionMap / _EmissionColor : a glow map (lamp glass); with _GlowFollowsLook it is lit only when the look's lamps are
//   _VertexTint : albedo x vertex colour RGB (tree bark)
// With none of these set it draws exactly like the pack's shader. Re-make it from the pack if RampToon.shader changes.
// Ramp cel shading for buildings and props: a diffuse ramp decides how light falls off into shadow,
// a specular ramp turns the highlight into hard painted bands.
// Shade side = albedo x shade colour. The shade colour is the daytime value (0.42, 0.42, 0.50 by user instruction
// 2026-11-15); at sunset / night the look system's shadow colour (_LookGrassShadow) shifts it relative to Look_Day.
// When no LookController is active the shade colour is used as is.
// Ramp textures: left edge = facing away / in shadow, right edge = facing the light. Bake them with
// Tools > ConCat > Ramp Baker (linear, clamp, no mipmaps).
Shader "Garden/Ramp Toon"
{
    Properties
    {
        [MainTexture] _BaseMap ("Albedo", 2D) = "white" {}
        [MainColor] _BaseColor ("Color", Color) = (1, 1, 1, 1)

        [Header(Garden additions)]
        [Normal] [NoScaleOffset] _BumpMap ("Normal map (baked from the high poly)", 2D) = "bump" {}
        _BumpScale ("Normal map strength", Range(0, 2)) = 1
        [NoScaleOffset] _EmissionMap ("Glow map", 2D) = "black" {}
        [HDR] _EmissionColor ("Glow colour", Color) = (0, 0, 0, 1)
        [Toggle] _GlowFollowsLook ("Glow follows the look's lamps (off by day)", Float) = 1
        [Toggle] _VertexTint ("Multiply by vertex colour (RGB)", Float) = 0
        [Toggle] _GreenFollowsLook ("Greens follow the time of day - PlazaSky green saturation", Float) = 0

        [Header(Diffuse Ramp)]
        [NoScaleOffset] _RampTex ("Diffuse ramp (left shadow, right lit)", 2D) = "white" {}
        _RampOffset ("Terminator offset", Range(-0.5, 0.5)) = 0
        _ShadeColor ("Shade colour (day)", Color) = (0.42, 0.42, 0.50, 1)
        // a Vector, not a Color: LookController sends _LookGrassShadow unconverted, so the reference must stay unconverted too
        _LookDayShadow ("Look day shadow (reference = Look_Day.grassShadow)", Vector) = (0.55, 0.6, 0.75, 1)
        _ReceiveShadows ("Receive shadows", Range(0, 1)) = 1
        _TerminatorFade ("Self-shadow fade at terminator", Range(0.01, 0.5)) = 0.2
        _Ambient ("Ambient (sky fill)", Range(0, 1.5)) = 0.3

        [Header(Light bands (instead of the ramp texture))]
        // per-material light levels (2026-11-16): two thresholds on N.L give shade / mid / lit, like a 3-step ramp,
        // but set as numbers per material. Cast shadows always drop straight to the shade band (no mid-tone stripe).
        [Toggle] _UseBands ("Use light bands (ignore the ramp texture)", Float) = 0
        _BandCount ("Bands (2 = shade / lit, 3 = shade / mid / lit)", Range(2, 3)) = 3
        _Band1 ("Shade -> mid threshold (N.L, -1..1)", Range(-1, 1)) = -0.1
        _Band2 ("Mid -> lit threshold (N.L, -1..1)", Range(-1, 1)) = 0.45
        _MidLevel ("Mid tone (0 = shade, 1 = lit)", Range(0, 1)) = 0.55
        _BandSoftness ("Band edge softness (pixels)", Range(0.5, 8)) = 1
        // 2026-11-16: hard 1-pixel band edges looked cheap; a little N.L gradient between the tones (edges stay where they are)
        _BandBlend ("Band edge gradient (width in N.L, 0 = 1 pixel)", Range(0, 0.4)) = 0
        // cast shadows in three tones: where the soft shadow edge is below y it drops to the mid tone, below x to shade
        _ShadowBands ("Cast shadow: mid below y, shade below x (0 shadowed .. 1 lit)", Vector) = (0.3, 0.7, 0, 0)
        _ShadowBlend ("Cast shadow: gradient between the tones", Range(0, 0.5)) = 0.15

        [Header(Roof bend (lighting only))]
        // flat roof planes light as one tone; for the lighting only, each sloped face is treated as part of a cylinder
        // round its ridge: the normal tilts toward up near the ridge and toward the eave below, so light bands flow from
        // ridge to eave like on a rounded shape. Heights are in the mesh's own space (eave / ridge of this roof).
        _RoofBend ("Roof bend (degrees, 0 = off)", Range(0, 45)) = 0
        _BendYMin ("Eave height (mesh space)", Float) = 0
        _BendYMax ("Ridge height (mesh space)", Float) = 1
        // roofs are stacks of tile slabs; each slab's riser faces down the slope and was a thin dark stripe that
        // stair-stepped and flickered with distance (2026-11-16). With this on, slab tops and risers are lit with the
        // roof plane's normal baked into UV4 on import (RoofNormals.cs); undersides and gable ends keep their own.
        _RoofFlatten ("Roof: light the tile slabs as the whole roof (0 = off)", Range(0, 1)) = 0
        // farther away every roof face takes the roof plane - also the slab undersides seen from below, which are a
        // pixel thin there and stripe the same way (close up they keep their own dark tone)
        _RoofFlattenFar ("Roof: all faces from x to y metres", Vector) = (10, 25, 0, 0)

        [Header(Normals buffer)]
        // what kind of surface this is, for the post passes: 0.65 = roof (edge lines draw no tile creases far away,
        // ray-traced shadows start further out so slabs don't shade each other). Leaves 1, grass 0.4 are taken.
        _NormalsTag ("Kind tag in the normals buffer (0 = default, 0.65 = roof)", Range(0, 1)) = 0

        [Header(Faces)]
        // models with one-sided pieces (roof gable ends, turret floors, porch roof edges) show holes from behind; Off draws
        // the back faces too, lit with the normal turned toward the camera (2026-11-16: the dark outline hull used to cover these)
        [Enum(UnityEngine.Rendering.CullMode)] _Cull ("Cull (Off = two-sided)", Float) = 2

        [Header(Specular Ramp)]
        [NoScaleOffset] _SpecRampTex ("Specular ramp (black = off)", 2D) = "black" {}
        [NoScaleOffset] _SpecMask ("Specular mask (R)", 2D) = "white" {}
        [HDR] _SpecularColor ("Specular colour", Color) = (1, 0.96, 0.88, 1)
        _SpecIntensity ("Specular intensity", Range(0, 4)) = 1
        _Glossiness ("Glossiness", Range(1, 256)) = 48

        [Header(Outline (inverted hull))]
        // defaults = variant C chosen by the user 2026-11-15 (4 px, saturation x0.85, brightness x0.45, half width at 150 m)
        _OutlineWidth ("Outline width (px of a 1080p frame, 0 = off)", Range(0, 8)) = 4
        _OutlineFadeDistance ("Distance where the line is half as wide (m)", Range(5, 500)) = 150
        _OutlineSaturation ("Line saturation (x object colour)", Range(0, 1.5)) = 0.85
        _OutlineValue ("Line brightness (x object colour)", Range(0, 1.5)) = 0.45
        _OutlineHueShift ("Line hue shift", Range(-0.5, 0.5)) = 0
        _OutlineDepthPush ("Line pushed back from camera (m)", Range(0, 1)) = 0.15
        // user instruction 2026-11-15: no outlines in the distance. Per object, lines fade out and then are not drawn at all
        _OutlineFadeStart ("Line fades out from (m)", Range(5, 500)) = 50
        _OutlineMaxDistance ("No line beyond (m)", Range(5, 500)) = 80
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" "Queue" = "Geometry" }
        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float4 _BaseMap_ST;
            float4 _BaseColor;
            float4 _ShadeColor;
            float4 _LookDayShadow;
            float4 _SpecularColor;
            float _RampOffset, _ReceiveShadows, _TerminatorFade, _Ambient;
            float _SpecIntensity, _Glossiness;
            float _OutlineWidth, _OutlineFadeDistance, _OutlineSaturation, _OutlineValue, _OutlineHueShift, _OutlineDepthPush;
            float _OutlineFadeStart, _OutlineMaxDistance;
            float _UseBands, _BandCount, _Band1, _Band2, _MidLevel, _BandSoftness, _BandBlend;
            float4 _ShadowBands; float _ShadowBlend;
            float _RoofBend, _BendYMin, _BendYMax;
            float _RoofFlatten, _NormalsTag;
            float4 _RoofFlattenFar;
            float4 _EmissionColor;
            float _BumpScale, _GlowFollowsLook, _VertexTint, _GreenFollowsLook;
        CBUFFER_END
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Color.hlsl"   // SRGBToLinear / LinearToSRGB / RgbToHsv

        float4 _LookGrassShadow;   // rgb shadow colour, a = 1 while the look system drives it
        float4 _LookWindow;        // garden: rgb window / lamp colour, a = how lit the lamps are (0 by day)

        // how the look system's shadow colour differs from day (1 when the look is off)
        float3 LookShift() { return _LookGrassShadow.a > 0.5 ? _LookGrassShadow.rgb / max(_LookDayShadow.rgb, 0.01) : 1.0.xxx; }

        // multiply a linear colour by the look shift in display space, so day shows the picked value exactly
        float3 ShiftByLook(float3 linearColour)
        {
        #if defined(UNITY_COLORSPACE_GAMMA)
            return linearColour * LookShift();
        #else
            return SRGBToLinear(LinearToSRGB(linearColour) * LookShift());
        #endif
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
            #pragma multi_compile _ _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _ADDITIONAL_LIGHT_SHADOWS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT _SHADOWS_SOFT_LOW _SHADOWS_SOFT_MEDIUM _SHADOWS_SOFT_HIGH
            #pragma multi_compile _ _CLUSTER_LIGHT_LOOP
            #pragma multi_compile_fragment _ _SCREEN_SPACE_OCCLUSION   // plaza (2026-11-21): toon AO
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            #include "Assets/Shaders/Firework/Look/LookLamps.hlsl"   // window lights in bands
            #include "Assets/Shaders/Firework/Plaza/PlazaToonAO.hlsl"
            #include "Assets/Shaders/Firework/Plaza/PlazaGreens.hlsl"   // 2026-11-21: lawn greens per time of day

            TEXTURE2D(_BaseMap);     SAMPLER(sampler_BaseMap);
            TEXTURE2D(_RampTex);
            TEXTURE2D(_SpecRampTex);
            TEXTURE2D(_SpecMask);
            TEXTURE2D(_BumpMap);
            TEXTURE2D(_EmissionMap);
            SAMPLER(sampler_RampLinearClamp);   // inline sampler: ramps never wrap, whatever the import settings

            struct A { float4 pos : POSITION; float3 n : NORMAL; float2 uv : TEXCOORD0; float3 roofN : TEXCOORD4; float4 t : TANGENT; float4 col : COLOR; };
            struct V { float4 pos : SV_POSITION; float3 wp : TEXCOORD0; float3 n : TEXCOORD1; float2 uv : TEXCOORD2; float oy : TEXCOORD3; float3 roofN : TEXCOORD4; float4 t : TEXCOORD5; float4 col : TEXCOORD6; };

            // roof plane: tile slab tops and risers take the roof's normal (UV4); faces far from it (undersides looking
            // down, gable ends looking sideways) keep their own
            float3 RoofFlattenNormal(float3 N, float3 roofN, float dist)
            {
                if (_RoofFlatten <= 0 || dot(roofN, roofN) < 0.25) return N;
                float3 R = normalize(roofN);
                float w = smoothstep(0.17, 0.42, dot(N, R));   // within ~65-80 deg of the roof plane
                w = max(w, smoothstep(_RoofFlattenFar.x, max(_RoofFlattenFar.y, _RoofFlattenFar.x + 1e-3), dist));   // far: every face
                return normalize(lerp(N, R, w * _RoofFlatten));
            }

            // roof bend: tilt a sloped face's normal from its pitch toward up (ridge) / outward (eave), by height
            float3 RoofBendNormal(float3 N, float oy)
            {
                if (_RoofBend <= 0) return N;
                float3 up = float3(0, 1, 0);
                float3 h = float3(N.x, 0, N.z);
                float hl = length(h);
                float w = smoothstep(0.15, 0.3, N.y) * (1 - smoothstep(0.97, 0.995, N.y)) * step(1e-3, hl);   // sloped faces only
                if (w <= 0) return N;
                h /= hl;
                float t = saturate((oy - _BendYMin) / max(_BendYMax - _BendYMin, 1e-3));   // 0 eave .. 1 ridge
                float pitch = acos(saturate(N.y));
                float a = clamp(pitch + radians(_RoofBend) * (1 - 2 * t), 0, 1.55);
                float3 bent = up * cos(a) + h * sin(a);
                return normalize(lerp(N, bent, w));
            }

            V vert(A a)
            {
                V v;
                v.wp = TransformObjectToWorld(a.pos.xyz);
                v.pos = TransformWorldToHClip(v.wp);
                v.n = TransformObjectToWorldNormal(a.n);
                v.uv = TRANSFORM_TEX(a.uv, _BaseMap);
                v.oy = a.pos.y;
                v.roofN = dot(a.roofN, a.roofN) > 0.25 ? TransformObjectToWorldNormal(a.roofN) : float3(0, 0, 0);
                v.t = float4(TransformObjectToWorldDir(a.t.xyz), a.t.w * GetOddNegativeScale());
                v.col = a.col;
                return v;
            }

            float3 SampleRamp(TEXTURE2D_PARAM(tex, smp), float x)
            {
                return SAMPLE_TEXTURE2D_LOD(tex, smp, float2(saturate(x), 0.5), 0).rgb;
            }

            // diffuse ramp value and specular ramp value for one light (light colour applied by the caller)
            void RampLight(Light l, float3 N, float3 Vdir, out float3 diff, out float3 spec)
            {
                float ndl = dot(N, l.direction);
                // shadow-map texels are coarse where the surface turns away from the light; the ramp already darkens
                // that zone, so self-shadowing fades in only once the surface faces the light (no jagged terminator)
                float sh = lerp(1.0, l.shadowAttenuation, _ReceiveShadows * smoothstep(0.0, _TerminatorFade, ndl));
                if (_UseBands > 0.5)
                {
                    // bands from N.L alone; each edge is a short gradient (_BandBlend wide in N.L), at least ~1 pixel
                    float x = ndl + _RampOffset * 2.0;
                    float fw = max(max(fwidth(x), 1e-4) * _BandSoftness, _BandBlend);
                    float lit = smoothstep(-0.5, 0.5, (x - _Band2) / fw);
                    float band = _BandCount > 2.5
                        ? lerp(smoothstep(-0.5, 0.5, (x - _Band1) / fw) * _MidLevel, 1.0, lit)
                        : lit;
                    // cast shadow in three tones (2026-11-16): across the (softened) shadow edge the surface walks
                    // lit -> mid -> shade with a short gradient between, instead of one hard step to the shade band.
                    // v: 1 lit .. 0 fully shadowed, with the light's shadow strength taken out
                    float str = _MainLightShadowParams.x > 0.01 ? _MainLightShadowParams.x : 1.0;
                    float v = saturate((sh - (1.0 - str)) / str);
                    float gw = max(max(fwidth(v), 1e-4) * _BandSoftness, _ShadowBlend);
                    float litS = smoothstep(-0.5, 0.5, (v - _ShadowBands.y) / gw);
                    float midS = smoothstep(-0.5, 0.5, (v - _ShadowBands.x) / gw);
                    float shTone = _BandCount > 2.5 ? lerp(midS * _MidLevel, 1.0, litS) : litS;
                    diff = min(band, shTone).xxx;
                }
                else
                    diff = SampleRamp(TEXTURE2D_ARGS(_RampTex, sampler_RampLinearClamp), (ndl * 0.5 + 0.5 + _RampOffset) * sh);
                float3 H = SafeNormalize(l.direction + Vdir);
                float s = pow(saturate(dot(N, H)), _Glossiness) * sh * step(0.0, ndl);
                spec = SampleRamp(TEXTURE2D_ARGS(_SpecRampTex, sampler_RampLinearClamp), s);
            }

            half4 frag(V i, bool front : SV_IsFrontFace) : SV_Target
            {
                float3 n0 = normalize(i.n);
                if (!front) { n0 = -n0; i.roofN = -i.roofN; }               // back face (two-sided): light the side we see
                // garden: detail from the baked normal map (a mesh without tangents keeps its own normal)
                float3 tn = UnpackNormalScale(SAMPLE_TEXTURE2D(_BumpMap, sampler_BaseMap, i.uv), _BumpScale);
                float3 tanW = i.t.xyz - n0 * dot(i.t.xyz, n0);
                if (dot(tanW, tanW) > 1e-6)
                {
                    tanW = normalize(tanW);
                    float3 bitW = cross(n0, tanW) * i.t.w;
                    n0 = normalize(tn.x * tanW + tn.y * bitW + tn.z * n0);
                }
                float3 N = RoofBendNormal(RoofFlattenNormal(n0, i.roofN, distance(_WorldSpaceCameraPos.xyz, i.wp)), i.oy);
                float3 Vdir = GetWorldSpaceNormalizeViewDir(i.wp);
                float4 albedo = SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv) * _BaseColor;
                albedo.rgb *= lerp(1.0.xxx, i.col.rgb, _VertexTint);   // garden: vertex colour (tree bark)
                // 2026-11-21: lawns (_GreenFollowsLook on) take the time of day's green saturation, like the leaves
                if (_GreenFollowsLook > 0.5) albedo.rgb = PlazaGreenSaturate(albedo.rgb, PlazaGreenFactor());
                float specMask = SAMPLE_TEXTURE2D(_SpecMask, sampler_BaseMap, i.uv).r;
                // shade colour is the daytime value; the look system shifts it by how its shadow colour differs from day
                // (day: exactly _ShadeColor, sunset/night: darker and tinted the way the profile tints grass and trees)
                float3 shadowTint = ShiftByLook(_ShadeColor.rgb);

                float3 dr, sr;
                Light mainLight = GetMainLight(TransformWorldToShadowCoord(i.wp));
                RampLight(mainLight, N, Vdir, dr, sr);
                // plaza (2026-11-21): screen-space AO, in full on the shade colour and sky light, a little on the sunlight
                float2 ao = PlazaToonAO(GetNormalizedScreenSpaceUV(i.pos));
                float3 lighting = lerp(shadowTint * ao.x, mainLight.color * ao.y, dr);   // ramp walks from the look's shadow colour to sunlight
                float3 spec = sr * mainLight.color;

            #if defined(_ADDITIONAL_LIGHTS)
                // lamps / window lights add on top through the same ramps (Forward+ cluster loop, as URP Lit does)
                InputData inputData = (InputData)0;
                inputData.positionWS = i.wp;
                inputData.normalizedScreenSpaceUV = GetNormalizedScreenSpaceUV(i.pos);
                half4 shadowMask = half4(1, 1, 1, 1);
                uint pixelLightCount = GetAdditionalLightsCount();
                #if USE_CLUSTER_LIGHT_LOOP
                [loop] for (uint lightIndex = 0; lightIndex < min(URP_FP_DIRECTIONAL_LIGHTS_COUNT, MAX_VISIBLE_LIGHTS); lightIndex++)
                {
                    CLUSTER_LIGHT_LOOP_SUBTRACTIVE_LIGHT_CHECK
                    Light l = GetAdditionalLight(lightIndex, i.wp, shadowMask);
                    RampLight(l, N, Vdir, dr, sr);
                    float3 c = l.color * l.distanceAttenuation;
                    lighting += dr * c; spec += sr * c;
                }
                #endif
                if (LookLampBandsOn())
                    lighting += LookLampsAt(i.wp, inputData.normalizedScreenSpaceUV, N, 0, length(fwidth(i.wp)));   // window lights in bands
                else
                {
                LIGHT_LOOP_BEGIN(pixelLightCount)
                    Light l = GetAdditionalLight(lightIndex, i.wp, shadowMask);
                    RampLight(l, N, Vdir, dr, sr);
                    float3 c = l.color * l.distanceAttenuation;
                    lighting += dr * c; spec += sr * c;
                LIGHT_LOOP_END
                }
            #endif

                float3 col = albedo.rgb * (lighting + SampleSH(N) * _Ambient * ao.x)
                           + spec * _SpecularColor.rgb * _SpecIntensity * specMask;
                // garden: glow map (lamp glass); follows the look's lamps when a LookController is driving
                float glow = (_GlowFollowsLook > 0.5 && _LookGrassShadow.a > 0.5) ? saturate(_LookWindow.a) : 1.0;
                col += SAMPLE_TEXTURE2D(_EmissionMap, sampler_BaseMap, i.uv).rgb * _EmissionColor.rgb * glow;
                return half4(col, 1);
            }
            ENDHLSL
        }

        // Inverted hull outline: the mesh again, pushed out along its normals, front faces discarded, so only a rim of
        // back faces shows around the silhouette. Width is constant on screen (px of a 1080p frame, so render scale
        // and resolution don't change it) and halves at _OutlineFadeDistance. Hard-edged meshes need smoothed normals in
        // TEXCOORD3 (Tools > ConCat > Bake Outline Normals / the map import hook), otherwise corners crack open.
        // Colour: the object's own colour with saturation and brightness lowered, shifted with the time of day like the shade.
        Pass
        {
            Name "Outline"
            Tags { "LightMode" = "SRPDefaultUnlit" }
            Cull Front
            ZWrite On
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex vert
            #pragma fragment frag
            TEXTURE2D(_BaseMap); SAMPLER(sampler_BaseMap);
            struct A { float4 pos : POSITION; float3 n : NORMAL; float2 uv : TEXCOORD0; float3 smoothN : TEXCOORD3; };
            struct V { float4 pos : SV_POSITION; float2 uv : TEXCOORD0; };

            V vert(A a)
            {
                V v;
                float3 nOS = dot(a.smoothN, a.smoothN) > 0.25 ? a.smoothN : a.n;   // baked smooth normal when present
                float3 wp = TransformObjectToWorld(a.pos.xyz);
                // push the hull a little away from the camera: it still shows at the silhouette (the background is far
                // behind) but can no longer poke through a surface just in front of it (e.g. a wall under its roof)
                float3 vp = TransformWorldToView(wp);
                vp.z -= _OutlineDepthPush;
                float4 cs = TransformWViewToHClip(vp);
                float2 nCS = mul((float3x3)GetWorldToHClipMatrix(), TransformObjectToWorldNormal(nOS)).xy;
                float aspect = _ScreenParams.x / _ScreenParams.y;
                float2 dir = nCS * float2(aspect, 1);          // to square (pixel-proportional) space
                float len = length(dir);
                dir = len > 1e-5 ? dir / len : 0;
                float dist = length(wp - GetCameraPositionWS());
                // distance cut-off per OBJECT (its pivot), so a whole object's line fades / disappears together
                float objDist = length(TransformObjectToWorld(float3(0, 0, 0)) - GetCameraPositionWS());
                float keep = 1.0 - smoothstep(_OutlineFadeStart, max(_OutlineMaxDistance, _OutlineFadeStart + 1e-3), objDist);
                float px = _OutlineWidth / (1.0 + dist / max(_OutlineFadeDistance, 1e-3)) * keep;
                cs.xy += float2(dir.x / aspect, dir.y) * px * (2.0 / 1080.0) * cs.w;
                v.pos = keep > 0.0 ? cs : float4(2, 2, 2, 1);                  // beyond the cut-off: off screen, never rasterised
                v.uv = TRANSFORM_TEX(a.uv, _BaseMap);
                return v;
            }

            half4 frag(V i) : SV_Target
            {
                float3 alb = (SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, i.uv) * _BaseColor).rgb;
            #if defined(UNITY_COLORSPACE_GAMMA)
                float3 c = alb;
            #else
                float3 c = LinearToSRGB(alb);                  // adjust hue/saturation/brightness as the colour is seen
            #endif
                float3 hsv = RgbToHsv(c);
                hsv.x = frac(hsv.x + _OutlineHueShift);
                hsv.y = saturate(hsv.y * _OutlineSaturation);
                hsv.z *= _OutlineValue;
                c = HsvToRgb(hsv);
            #if !defined(UNITY_COLORSPACE_GAMMA)
                c = SRGBToLinear(c);
            #endif
                return half4(ShiftByLook(c), 1);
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
            struct A { float4 pos : POSITION; float3 n : NORMAL; };
            float4 vert(A a) : SV_POSITION
            {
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
                return cs;
            }
            half4 frag() : SV_Target { return 0; }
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
            struct A { float4 pos : POSITION; float3 n : NORMAL; };
            struct V { float4 pos : SV_POSITION; float3 n : TEXCOORD0; };
            V vert(A a) { V v; v.pos = TransformObjectToHClip(a.pos.xyz); v.n = TransformObjectToWorldNormal(a.n); return v; }
            half4 frag(V v, bool front : SV_IsFrontFace) : SV_Target
            {
                float3 n = NormalizeNormalPerPixel(v.n);
                return half4(front ? n : -n, _NormalsTag);   // a = kind (0.65 roof)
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
            float4 vert(float4 p : POSITION) : SV_POSITION { return TransformObjectToHClip(p.xyz); }
            half frag() : SV_Target { return 0; }
            ENDHLSL
        }
    }
    FallBack Off
}
