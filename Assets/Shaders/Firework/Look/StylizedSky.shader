// Painterly skybox: banded gradient (horizon → low → high → zenith) + horizon glow toward the sun, sun/moon disc,
// clustered procedural clouds with hard edges and toon-banded light from the sun side, and stars.
// Colours / band heights are driven per time of day by LookController; cloud SHAPE settings live on the material.
Shader "ConCat/Stylized Sky"
{
    Properties
    {
        [Header(Gradient bands)]
        [HDR] _HorizonColor ("Horizon", Color) = (1, 0.75, 0.4, 1)
        [HDR] _LowColor ("Low sky", Color) = (1, 0.5, 0.3, 1)
        [HDR] _HighColor ("High sky", Color) = (0.6, 0.35, 0.6, 1)
        [HDR] _ZenithColor ("Zenith", Color) = (0.2, 0.22, 0.55, 1)
        [HDR] _GroundColor ("Below horizon", Color) = (0.3, 0.25, 0.35, 1)
        _LowHeight ("Low band height (deg)", Range(0, 30)) = 4
        _HighHeight ("High band height (deg)", Range(0, 60)) = 14
        _ZenithHeight ("Zenith height (deg)", Range(0, 90)) = 40
        _BandSharpness ("Band sharpness (0 = smooth, 1 = crisp)", Range(0, 1)) = 0.5

        [Header(Away from the sun)]
        [HDR] _HorizonAway ("Horizon (away)", Color) = (0.55, 0.4, 0.6, 1)
        [HDR] _LowAway ("Low sky (away)", Color) = (0.45, 0.3, 0.55, 1)
        [HDR] _HighAway ("High sky (away)", Color) = (0.25, 0.22, 0.5, 1)
        [HDR] _CloudLitAway ("Cloud lit side (away)", Color) = (0.7, 0.4, 0.6, 1)
        _SunSideSpread ("Sun side width (low = wide)", Range(0.3, 4)) = 1.2

        [Header(Sun glow and disc)]
        [HDR] _GlowColor ("Glow toward sun", Color) = (1, 0.55, 0.25, 1)
        _GlowPower ("Glow spread (low = wide)", Range(0.5, 32)) = 4
        _GlowHeight ("Glow hugs horizon", Range(0, 20)) = 4
        [HDR] _DiscColor ("Disc", Color) = (4, 2.5, 1.4, 1)
        _DiscSize ("Disc size (deg)", Range(0.2, 10)) = 2.2
        _DiscHalo ("Disc halo", Range(0, 2)) = 0.6

        [Header(Clouds colour)]
        [HDR] _CloudLit ("Cloud lit side", Color) = (1.2, 0.6, 0.45, 1)
        [HDR] _CloudShade ("Cloud shade side", Color) = (0.35, 0.28, 0.5, 1)
        _CloudCoverage ("Coverage", Range(0, 1)) = 0.5
        _CloudOpacity ("Opacity", Range(0, 1)) = 1
        _CloudLitBias ("Extra lit amount", Range(-0.5, 1)) = 0
        _CloudSkyMix ("Cloud colours follow the sky behind (0 = fixed colours)", Range(0, 1)) = 0.65
        _CloudShadeTint ("Shade = sky behind x this", Color) = (0.62, 0.5, 0.85, 1)
        _CloudLitBoost ("Lit = sky behind x this", Range(0.5, 2)) = 1.15

        [Header(Clouds style)]
        [Enum(Streaks (painted bands), 0, Cumulus (puffy heaps), 1)] _CloudStyle ("Cloud style", Float) = 1

        [Header(Cumulus)]
        _CuSpacing ("Big heaps: spacing along the horizon (deg)", Range(8, 90)) = 24
        _CuSize ("Heap size", Range(0.3, 2.5)) = 1
        _CuLowBase ("Lowest heap base (deg above horizon)", Range(0, 20)) = 4
        _CuMaxElev ("Highest puffs (deg)", Range(25, 80)) = 55
        _CuHighShare ("Small high puffs (share)", Range(0, 1.5)) = 0.7
        _CuLobes ("Lobes per big heap", Range(3, 14)) = 10
        _CuFlat ("Heap height (1 = tall towers, lower = wide flat heaps)", Range(0.4, 1)) = 1
        _CuPuff ("Small puffs along the rim (cauliflower)", Range(0, 0.2)) = 0
        _CuPuffCount ("Small puffs per lobe", Range(3, 16)) = 7
        _CuPuffShade ("Shade in the notches between puffs", Range(0, 1)) = 0
        _CuSoft ("Edge softness", Range(0, 1)) = 0.08
        _CuBaseShade ("Shaded base", Range(0, 1)) = 0.55
        _CuSunSide ("Lit from the sun side (0 = from above)", Range(0, 1)) = 0.45
        _CuBands ("Light steps (0 = smooth)", Range(0, 4)) = 0
        _CuSkyMix ("Colours follow the sky behind", Range(0, 1)) = 0.2

        [Header(Streak clouds shape)]
        _CloudScale ("Scale", Float) = 0.8
        _CloudStretch ("Horizontal stretch", Range(1, 6)) = 2.2
        _CloudAngle ("Stretch direction (deg)", Range(0, 180)) = 20
        _CloudBillow ("Billow (puffy warping)", Range(0, 2)) = 0.9
        _CloudClustering ("Clustering into groups", Range(0, 1)) = 0.5
        _CloudSoftness ("Edge softness", Range(0.005, 0.3)) = 0.025
        _CloudBands ("Light bands (toon steps)", Range(2, 6)) = 3
        _CloudContrast ("Lit / shade contrast", Range(1, 20)) = 9
        _CloudRim ("Lit edge highlight", Range(0, 2)) = 0.6
        _CloudSpeed ("Drift speed", Float) = 0.003
        _CloudHorizonFade ("Fade near horizon", Range(0.01, 0.5)) = 0.12

        [Header(Night)]
        _StarIntensity ("Stars", Range(0, 3)) = 0
        _StarDensity ("Star density", Range(50, 600)) = 260
    }
    SubShader
    {
        Tags { "Queue" = "Background" "RenderType" = "Background" "PreviewType" = "Skybox" }
        Cull Off ZWrite Off

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

            float4 _HorizonColor, _LowColor, _HighColor, _ZenithColor, _GroundColor;
            float _LowHeight, _HighHeight, _ZenithHeight, _BandSharpness;
            float4 _HorizonAway, _LowAway, _HighAway, _CloudLitAway; float _SunSideSpread;
            float4 _GlowColor; float _GlowPower, _GlowHeight;
            float4 _DiscColor; float _DiscSize, _DiscHalo;
            float4 _CloudLit, _CloudShade; float _CloudCoverage, _CloudOpacity, _CloudLitBias, _CloudSkyMix, _CloudLitBoost; float4 _CloudShadeTint;
            float _CloudScale, _CloudStretch, _CloudAngle, _CloudBillow, _CloudClustering, _CloudSoftness, _CloudBands, _CloudContrast, _CloudRim;
            float _CloudSpeed, _CloudHorizonFade;
            float _CloudStyle, _CuSpacing, _CuSize, _CuLowBase, _CuMaxElev, _CuHighShare, _CuLobes, _CuSoft, _CuBaseShade, _CuSunSide, _CuBands, _CuSkyMix;
            float _CuFlat, _CuPuff, _CuPuffCount, _CuPuffShade;
            float _StarIntensity, _StarDensity;
            float4 _LookSunDir;   // global: direction TOWARD the main light (sun or moon)

            struct appdata { float4 vertex : POSITION; UNITY_VERTEX_INPUT_INSTANCE_ID };
            struct v2f { float4 pos : SV_POSITION; float3 dir : TEXCOORD0; UNITY_VERTEX_OUTPUT_STEREO };

            v2f vert(appdata v)
            {
                v2f o; UNITY_SETUP_INSTANCE_ID(v); UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);
                o.pos = UnityObjectToClipPos(v.vertex);
                o.dir = v.vertex.xyz;
                return o;
            }

            float hash2(float2 p) { p = frac(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return frac(p.x * p.y); }
            float hash3(float3 p) { p = frac(p * 0.3183099 + 0.1); p *= 17.0; return frac(p.x * p.y * p.z * (p.x + p.y + p.z)); }
            float noise(float2 p)
            {
                float2 i = floor(p), f = frac(p); f = f * f * (3 - 2 * f);
                return lerp(lerp(hash2(i), hash2(i + float2(1, 0)), f.x), lerp(hash2(i + float2(0, 1)), hash2(i + 1), f.x), f.y);
            }
            float fbm(float2 p, int oct)
            {
                float v = 0, a = 0.5, n = 0;
                for (int k = 0; k < oct; k++) { v += a * noise(p); n += a; p = p * 2.07 + float2(17.1, 9.3); a *= 0.5; }
                return v / n;
            }

            // blend between two stops; sharpness narrows the transition toward a crisp painted edge
            float Band(float e, float a, float b)
            {
                float t = saturate((e - a) / max(b - a, 1e-3));
                float w = lerp(1.0, 0.12, _BandSharpness);
                return smoothstep(0.5 - w * 0.5, 0.5 + w * 0.5, t);
            }

            float CloudDensity(float2 p)
            {
                float2 warp = float2(fbm(p * 0.5 + 3.1, 3), fbm(p * 0.5 + 7.7, 3)) - 0.5;
                return fbm(p + warp * _CloudBillow, 5);
            }

            float h1(float n) { return frac(sin(n * 12.9898) * 43758.5453); }

            // One cumulus heap, composited front-over-back into acc (premultiplied colour, alpha).
            // q = this pixel relative to the heap's base centre, in degrees (x across, y up). Lobes go from the top /
            // back to the base / front, so each front lobe's rounded edge reads against the lobes behind it.
            void CuHeap(float2 q, float seed, float W, float H, int lobes, float2 sun2, float front,
                        float3 litC, float3 shadeC, float edgeN, float px, inout float4 acc)
            {
                if (abs(q.x) > W * 1.7 || q.y < -px * 3 || q.y > H * 1.6) return;
                // k = -1: the heap's body, a wide flat-based mass behind the lobes, so the heap reads as one cloud
                for (int k = -1; k < 14; k++)
                {
                    if (k >= lobes) break;
                    float f = (float)max(k, 0) / max(lobes - 1, 1);                 // 0 = top / back, 1 = base / front
                    float rx = h1(seed + k * 7.31), rr = h1(seed + k * 3.17), ry = h1(seed + k * 5.53);
                    float x = (rx * 2 - 1) * W * lerp(0.2, 0.75, f);
                    float r = H * lerp(0.42, 0.28, f) * (0.7 + 0.6 * rr);            // uneven lobe sizes
                    float y = lerp(H * 0.66, r * 0.6, f) * (0.85 + 0.3 * ry) * (1 - 0.35 * (x / W) * (x / W));
                    float2 dq = q - float2(x, y);
                    float2 sc = float2(1, 1);
                    if (k < 0) { dq = q - float2(0, H * 0.22); r = H * 0.36; sc = float2(r / (W * 0.68), 1); dq *= sc; }   // body: wide ellipse
                    // cauliflower rim: irregular bumps along the upper side of each lobe, plus a slow painterly wobble
                    float ang = atan2(dq.y, dq.x);
                    float bump = noise(float2(ang * (2.0 + rr * 1.5) + k * 3.7, seed * 0.37 + k)) ;
                    float upper = saturate(dq.y / r + 0.3);
                    float scal = bump * upper;
                    // small round puffs on the rim: |sin| gives round tops with sharp notches between them
                    float pk = floor(_CuPuffCount + rr * 4);
                    float puff = abs(sin(ang * pk * 0.5 + seed * 3.1 + k * 1.7));
                    float puffW = saturate(dq.y / r + 0.75);                      // the flat base stays smooth
                    float rEdge = r * (1 + edgeN * 0.06 + scal * 0.12 + (puff - 0.6) * _CuPuff * puffW);
                    float dist = length(dq) - rEdge;
                    float soft = max(px * 1.2, r * _CuSoft * 0.25);
                    float a = (1 - smoothstep(-soft, soft, dist)) * smoothstep(-soft, soft, q.y);   // flat base
                    if (a <= 0.001) continue;
                    float2 n = dq / r;
                    // a defined (soft) light / shade split per lobe rather than ball shading: tops and the sun side lit
                    float l = lerp(n.y, dot(n, sun2), _CuSunSide) + front;
                    // each rim puff reads on its own: shade creeps into the notches near the edge
                    float rim = smoothstep(0.72, 0.97, length(dq) / max(rEdge, 1e-4));
                    l -= (1 - puff) * rim * puffW * _CuPuffShade;
                    float lit = smoothstep(-0.3, 0.25, l);
                    lit *= lerp(1 - _CuBaseShade, 1, smoothstep(0, H * 0.45, q.y)); // the base sits in shade
                    lit = saturate(lit);
                    if (_CuBands > 0.5) { float qq = lit * _CuBands; lit = (floor(qq) + smoothstep(0.35, 0.65, frac(qq))) / _CuBands; }
                    float3 c = lerp(shadeC, litC, lit);
                    acc.rgb = c * a + acc.rgb * (1 - a);
                    acc.a = a + acc.a * (1 - a);
                }
            }

            // Cumulus sky: the dome is unrolled into azimuth x elevation (so "up" is up and bases can be flat).
            // Three layers, far to near: big heaps low on the horizon, mid clusters, small high puffs; zenith stays clear.
            float4 Cumulus(float3 d, float3 sun, float e, float3 litC, float3 shadeC)
            {
                float px = max(fwidth(e), 1e-4);
                float azi = degrees(atan2(d.x, d.z));
                float sunAzi = degrees(atan2(sun.x, sun.z));
                float sunUp = max(sun.y, 0.15);
                float cosE = cos(radians(e));
                float edgeN = fbm(float2(azi * 0.12, e * 0.25), 3) * 2 - 1;
                float drift = _Time.y * _CloudSpeed * 40;
                float4 acc = 0;
                for (int L = 0; L < 3; L++)
                {
                    float n = max(round(360 / (_CuSpacing * (L == 0 ? 1.0 : (L == 1 ? 0.6 : 0.33)))), 1);
                    float spacing = 360 / n;                                          // whole cells around the horizon: no seam
                    float a0 = azi + drift * (1 + L * 0.5);
                    float cell = floor(a0 / spacing);
                    float present = _CloudCoverage * (L == 0 ? 1.3 : (L == 1 ? 1.0 : _CuHighShare));
                    for (int j = -1; j <= 1; j++)
                    {
                        float c = cell + j;
                        float s = fmod(fmod(c, n) + n, n) * 17.13 + L * 101.7 + 3.1;  // wrapped id for the random values
                        if (h1(s) > present) continue;
                        float uc = (c + 0.5 + (h1(s + 1.1) - 0.5) * 0.6) * spacing;
                        float baseE = L == 0 ? _CuLowBase + h1(s + 2.2) * 5
                                    : (L == 1 ? _CuLowBase + 9 + h1(s + 2.2) * 10
                                              : _CuLowBase + 22 + h1(s + 2.2) * max(_CuMaxElev - _CuLowBase - 22, 1));
                        float sz = _CuSize * (0.75 + 0.5 * h1(s + 3.3));
                        float W = sz * (L == 0 ? 14 : (L == 1 ? 8.5 : 3.6));
                        float H = sz * (L == 0 ? 12 : (L == 1 ? 7 : 2.8)) * _CuFlat;
                        int lobes = L == 2 ? 3 + (int)(h1(s + 4.4) * 3) : (L == 1 ? max((int)_CuLobes - 2, 3) : (int)_CuLobes);
                        float2 q = float2((a0 - uc) * cosE, e - baseE);
                        float dA = radians(sunAzi - (uc - drift * (1 + L * 0.5)));    // sun azimuth seen from this heap
                        float2 sun2 = normalize(float2(sin(dA), sunUp));
                        float front = -cos(dA) * 0.2;                                  // sun behind the viewer: heaps lit face-on
                        CuHeap(q, s, W, H, lobes, sun2, front, litC, shadeC, edgeN, px, acc);
                    }
                }
                return acc;
            }

            float4 frag(v2f i) : SV_Target
            {
                float3 d = normalize(i.dir);
                float3 sun = normalize(_LookSunDir.xyz + float3(0, 1e-4, 0));
                float h = d.y;
                float e = degrees(asin(saturate(h)));   // elevation above the horizon

                // ---- which side of the sky: 1 = toward the sun (compass direction), 0 = opposite ----
                float2 dh = normalize(d.xz + 1e-5), sh = normalize(sun.xz + 1e-5);
                float side = pow(saturate(dot(dh, sh) * 0.5 + 0.5), _SunSideSpread);
                side = smoothstep(0, 1, side);

                // ---- banded gradient (sun-side colours blended with away-side colours) ----
                float3 hor = lerp(_HorizonAway.rgb, _HorizonColor.rgb, side);
                float3 low = lerp(_LowAway.rgb, _LowColor.rgb, side);
                float3 high = lerp(_HighAway.rgb, _HighColor.rgb, side);
                float3 col = hor;
                col = lerp(col, low, Band(e, 0, _LowHeight));
                col = lerp(col, high, Band(e, _LowHeight, _HighHeight));
                col = lerp(col, _ZenithColor.rgb, Band(e, _HighHeight, _ZenithHeight));
                col = lerp(col, _GroundColor.rgb, saturate(-h * 6));

                // ---- glow toward the sun, hugging the horizon ----
                float toward = saturate(dot(d, sun) * 0.5 + 0.5);
                float glow = pow(toward, _GlowPower) * exp(-max(h, 0) * _GlowHeight);
                col += _GlowColor.rgb * glow;
                float3 skyBehind = col;   // clouds take their colours from the gradient behind them

                // ---- stars (behind clouds) ----
                if (_StarIntensity > 0)
                {
                    float3 cell = floor(d * _StarDensity);
                    float r = hash3(cell);
                    float3 c = (cell + 0.5) / _StarDensity;
                    float star = step(0.992, r) * smoothstep(0.6 / _StarDensity, 0.0, distance(d, normalize(c)));
                    star *= 0.6 + 0.4 * sin(_Time.y * (1.5 + r * 3) + r * 40);
                    col += star * _StarIntensity * saturate(h * 4);
                }

                // ---- disc ----
                float cd = dot(d, sun);
                float rad = radians(_DiscSize);
                float disc = smoothstep(cos(rad), cos(rad * 0.85), cd);
                col += _DiscColor.rgb * (disc + _DiscHalo * pow(saturate(cd), 600) * 0.5);

                // ---- clouds: cumulus heaps ----
                if (_CloudStyle > 0.5 && h > 0 && _CloudOpacity > 0)
                {
                    float3 litC = lerp(_CloudLitAway.rgb, _CloudLit.rgb, side);
                    float3 shadeC = lerp(_CloudShade.rgb, skyBehind * _CloudShadeTint.rgb, _CuSkyMix);
                    litC = lerp(litC, skyBehind * _CloudLitBoost + litC * 0.35, _CuSkyMix);
                    float4 acc = Cumulus(d, sun, e, litC, shadeC);
                    acc.rgb += _GlowColor.rgb * glow * 0.2 * acc.a;
                    float fade = smoothstep(0, _CloudHorizonFade, h) * _CloudOpacity;
                    col = col * (1 - acc.a * fade) + acc.rgb * fade;
                }
                // ---- clouds: painted streaks (the original style) ----
                else if (h > 0 && _CloudOpacity > 0)
                {
                    float2 p = d.xz / (h + 0.18);
                    float a = radians(_CloudAngle);
                    float2x2 rot = float2x2(cos(a), -sin(a), sin(a), cos(a));
                    p = mul(rot, p);
                    p.x /= _CloudStretch;
                    p = p * _CloudScale + float2(_Time.y * _CloudSpeed * 10, 0);

                    // big slow mask gathers clouds into groups with clear sky between
                    float cluster = noise(p * 0.22 + 11.3);
                    float edge = 1 - saturate(_CloudCoverage + (cluster - 0.5) * _CloudClustering);

                    float n = CloudDensity(p);
                    float mask = smoothstep(edge, edge + _CloudSoftness, n);

                    // light: thinner toward the sun = lit side
                    float2 s2 = mul(rot, sun.xz); s2.x /= _CloudStretch;
                    float2 sdir = normalize(s2 + 1e-5);
                    float n2 = CloudDensity(p + sdir * 0.1);
                    float lit = (n - n2) * _CloudContrast + 0.5;
                    lit += _CloudLitBias + glow * 0.5;
                    lit -= saturate((n - edge) * 3) * 0.35;           // thick cores fall into shade
                    lit = saturate(lit);
                    // toon steps with a thin soft edge between them
                    float steps = _CloudBands - 1;
                    float q = lit * steps;
                    lit = (floor(q) + smoothstep(0.45, 0.55, frac(q))) / steps;

                    float3 litCol = lerp(_CloudLitAway.rgb, _CloudLit.rgb, side);
                    // colours relative to the sky behind: near the horizon clouds glow orange/coral,
                    // high up they turn dark violet with warm lit edges
                    float3 shadeC = lerp(_CloudShade.rgb, skyBehind * _CloudShadeTint.rgb, _CloudSkyMix);
                    litCol = lerp(litCol, skyBehind * _CloudLitBoost + litCol * 0.35, _CloudSkyMix);
                    float3 cc = lerp(shadeC, litCol, lit);
                    cc += _GlowColor.rgb * glow * 0.2 * lit;
                    // bright painted edge on the lit side
                    float rim = mask * (1 - smoothstep(edge + _CloudSoftness, edge + _CloudSoftness + 0.05, n));
                    cc = lerp(cc, litCol * 1.25, rim * lit * _CloudRim);

                    float fade = smoothstep(0, _CloudHorizonFade, h);
                    col = lerp(col, cc, mask * fade * _CloudOpacity);
                }
                return float4(col, 1);
            }
            ENDCG
        }
    }
    Fallback Off
}
