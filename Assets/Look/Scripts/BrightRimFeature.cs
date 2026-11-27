using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.RenderGraphModule.Util;
using UnityEngine.Rendering.Universal;

namespace ConCat.Look
{
    /// <summary>
    /// Bright rim ('Hidden/ConCat/Bright Rim'), test only (2026-11-16): a thin near-white line on lit silhouettes, the
    /// reference look that replaces dark outlines. Lives in the test renderer (Assets/Look/Tests/RimTest_Renderer),
    /// not in PC_Renderer, until it is approved.
    /// </summary>
    public class BrightRimFeature : ScriptableRendererFeature
    {
        [System.Serializable]
        public class Settings
        {
            public Shader shader;
            public RenderPassEvent passEvent = RenderPassEvent.AfterRenderingSkybox;
            [Tooltip("Line width where the surface just turns to the light (1080p pixels).")] public float minWidth = 1.5f;
            [Tooltip("Line width where the surface faces the light (1080p pixels).")] public float maxWidth = 4f;
            [Tooltip("A neighbour this much farther (fraction of this pixel's depth) makes a silhouette.")] public float depthGap = 0.04f;
            [Tooltip("N.L where the line starts.")] [Range(-0.5f, 1)] public float litStart = 0.0f;
            [Tooltip("N.L where it reaches full width.")] [Range(-0.5f, 1)] public float litFull = 0.45f;
            [Tooltip("Remove the line in cast shadow (ray-traced sun shadow).")] public bool useShadows = true;
            [Tooltip("0 = the light's colour, 1 = white.")] [Range(0, 1)] public float whiteness = 0.6f;
            [Tooltip("Line brightness as a fraction of the main light's brightness (colour x intensity).")] public float brightness = 0.85f;
            [Tooltip("Brightest the line may get (linear), so a strong sunset light does not turn it into a glow tube.")] public float maxBrightness = 1.4f;
            [Tooltip("Line opacity.")] [Range(0, 1)] public float opacity = 1f;
            [Tooltip("Grass / reeds strength, as a fraction (0 = none).")] [Range(0, 1)] public float grassStrength = 0f;
            [Tooltip("Lamps (point / spot lights) also draw the line where their bands light a surface, in their colour. 0 = main light only.")]
            [Range(0, 2)] public float lampStrength = 1f;
            [Tooltip("Terrain (normals a = 0.15): folds of the ground against the land behind them, as a fraction (0 = none).")]
            [Range(0, 1)] public float terrainStrength = 0f;
            [Tooltip("Leaves (normals a = 1): a neighbour must be this much farther (fraction of depth) - bigger than for objects, " +
                     "so a crown gets its outline and not a line round every leaf card in front of another.")] public float foliageDepthGap = 0.25f;
            [Tooltip("Leaves: line strength, as a fraction.")] [Range(0, 1)] public float foliageStrength = 0.8f;
            [Header("Line colour from the surface")]
            [Tooltip("0 = the light's colour toward white (as before), 1 = the surface's own lit colour, lifted.")] [Range(0, 1)] public float surfaceTint = 0f;
            [Tooltip("Lift of the surface colour.")] public float surfaceLift = 1.6f;
            [Tooltip("Pull of the lifted surface colour toward the light's line colour.")] [Range(0, 1)] public float towardLight = 0.3f;
            [Tooltip("Strength where only sky is behind the edge (bright line next to bright sky reads as a halo).")] [Range(0, 1)] public float skyStrength = 1f;
            [Tooltip("Roof against roof (tile rows): the neighbour must be this much farther (fraction of depth).")] public float roofDepthGap = 0.04f;
            [Header("Night (by the main light's brightness)")]
            [Tooltip("Use different line colour / opacity at night. Night = the main light (colour x intensity, brightest channel) " +
                     "at or below nightLight.x, day at or above nightLight.y, blended between (dusk / dawn).")] public bool nightStyle = false;
            public Vector2 nightLight = new Vector2(0.4f, 0.9f);
            [Range(0, 1)] public float nightSurfaceTint = 1f;
            public float nightBrightness = 0.85f;
            [Range(0, 1)] public float nightOpacity = 0.7f;
            [Tooltip("Line fades from this distance (m)...")] public float fadeStart = 40f;
            [Tooltip("...and is gone here (m).")] public float maxDistance = 80f;
            public float grassFadeStart = 20f, grassMaxDistance = 35f;
        }

        public Settings settings = new Settings();
        Material material;
        RimPass pass;

        public override void Create() { pass = new RimPass(this); }

        public override void AddRenderPasses(ScriptableRenderer renderer, ref RenderingData renderingData)
        {
            var cam = renderingData.cameraData.camera;
            if (cam.cameraType != CameraType.Game && cam.cameraType != CameraType.SceneView) return;
            if (!settings.shader) return;
            if (!material) material = CoreUtils.CreateEngineMaterial(settings.shader);
            pass.renderPassEvent = settings.passEvent;
            pass.ConfigureInput(ScriptableRenderPassInput.Depth | ScriptableRenderPassInput.Normal);
            renderer.EnqueuePass(pass);
        }

        protected override void Dispose(bool disposing) { CoreUtils.Destroy(material); material = null; }

        class RimPass : ScriptableRenderPass
        {
            static readonly int P1 = Shader.PropertyToID("_BRParams"), P2 = Shader.PropertyToID("_BRParams2"), Fade = Shader.PropertyToID("_BRFade"),
                                Texel = Shader.PropertyToID("_BRTexel"), Sun = Shader.PropertyToID("_BRSun"), Col = Shader.PropertyToID("_BRColor"),
                                ScreenShadow = Shader.PropertyToID("_ScreenSpaceShadowmapTexture"), Tone = Shader.PropertyToID("_BRTone"),
                                Foliage = Shader.PropertyToID("_BRFoliage"), Style = Shader.PropertyToID("_BRStyle"), Roof = Shader.PropertyToID("_BRRoof"),
                                LampParams = Shader.PropertyToID("_BRLampParams"), LampPos = Shader.PropertyToID("_BRLampPos"),
                                LampCol = Shader.PropertyToID("_BRLampCol"), LampSpot = Shader.PropertyToID("_BRLampSpot");
            const int MaxLamps = 16;   // = BR_MAX_LAMPS in the shader
            readonly BrightRimFeature feature;
            readonly System.Collections.Generic.List<(float dist, int index)> lampOrder = new System.Collections.Generic.List<(float, int)>();
            public RimPass(BrightRimFeature f) { feature = f; profilingSampler = new ProfilingSampler("Bright Rim"); }

            class PassData
            {
                public TextureHandle source; public Material material; public Vector4 p1, p2, fade, texel, sun, col, tone, lampParams, foliage, style, roof;
                public Vector4[] lampPos = new Vector4[MaxLamps], lampCol = new Vector4[MaxLamps], lampSpot = new Vector4[MaxLamps];
            }

            public override void RecordRenderGraph(RenderGraph rg, ContextContainer frameData)
            {
                var res = frameData.Get<UniversalResourceData>();
                var lightData = frameData.Get<UniversalLightData>();
                var s = feature.settings;
                if (res.isActiveTargetBackBuffer || !feature.material || lightData.mainLightIndex < 0) return;
                if (!res.cameraDepthTexture.IsValid() || !res.cameraNormalsTexture.IsValid()) return;
                var vl = lightData.visibleLights[lightData.mainLightIndex];
                Vector3 L = -(Vector3)vl.localToWorldMatrix.GetColumn(2);

                // line colour: the light's hue pulled toward white, at the light's brightness (capped)
                var c = vl.finalColor;
                float lum = Mathf.Max(c.r, Mathf.Max(c.g, c.b));
                // day / night style: night when the main light is dim (moonlight), blended through dusk and dawn
                float night = s.nightStyle ? 1f - Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(s.nightLight.x, s.nightLight.y, lum)) : 0f;
                float tint = Mathf.Lerp(s.surfaceTint, s.nightSurfaceTint, night);
                float bright = Mathf.Lerp(s.brightness, s.nightBrightness, night);
                float opacity = Mathf.Lerp(s.opacity, s.nightOpacity, night);
                Vector3 hue = lum > 1e-4f ? new Vector3(c.r, c.g, c.b) / lum : Vector3.one;
                Vector3 rgb = Vector3.Lerp(hue, Vector3.one, s.whiteness) * Mathf.Min(lum * bright, s.maxBrightness);

                var desc = rg.GetTextureDesc(res.cameraColor);
                desc.name = "_BrightRimSource"; desc.clearBuffer = false;
                var copy = rg.CreateTexture(desc);
                rg.AddBlitPass(res.activeColorTexture, copy, Vector2.one, Vector2.zero, passName: "Bright Rim Copy Color");

                using (var b = rg.AddRasterRenderPass<PassData>("Bright Rim", out var d, profilingSampler))
                {
                    d.source = copy; d.material = feature.material;
                    b.UseTexture(copy);
                    // the ray-traced shadow is a graph global set earlier in the frame; without it, N.L alone decides
                    bool shadow = false;
                    if (s.useShadows)
                    {
                        try { b.UseGlobalTexture(ScreenShadow); shadow = true; }
                        catch (System.ArgumentException) { shadow = false; }
                    }
                    d.p1 = new Vector4(s.depthGap, desc.height / 1080f, s.minWidth, s.maxWidth);
                    d.p2 = new Vector4(s.litStart, s.litFull, s.grassStrength, shadow ? 1 : 0);
                    d.fade = new Vector4(s.fadeStart, s.maxDistance, s.grassFadeStart, s.grassMaxDistance);
                    d.texel = new Vector4(1f / desc.width, 1f / desc.height, desc.width, desc.height);
                    d.sun = new Vector4(L.x, L.y, L.z, 0);
                    d.col = new Vector4(rgb.x, rgb.y, rgb.z, opacity);
                    d.tone = new Vector4(s.whiteness, bright, s.maxBrightness, s.terrainStrength);
                    d.foliage = new Vector4(s.foliageDepthGap, s.foliageStrength, 0, 0);
                    d.style = new Vector4(tint, s.surfaceLift, s.towardLight, s.skyStrength);
                    d.roof = new Vector4(s.roofDepthGap, 0, 0, 0);

                    // the nearest lamps to the camera (point / spot), up to MaxLamps
                    int count = 0;
                    if (s.lampStrength > 0)
                    {
                        var camPos = frameData.Get<UniversalCameraData>().worldSpaceCameraPos;
                        lampOrder.Clear();
                        var vls = lightData.visibleLights;
                        for (int i = 0; i < vls.Length; i++)
                        {
                            if (i == lightData.mainLightIndex) continue;
                            var t = vls[i].lightType;
                            if (t != LightType.Point && t != LightType.Spot) continue;
                            lampOrder.Add(((Vector3.Distance(vls[i].localToWorldMatrix.GetColumn(3), camPos)), i));
                        }
                        lampOrder.Sort((x, y) => x.dist.CompareTo(y.dist));
                        for (int k = 0; k < lampOrder.Count && count < MaxLamps; k++)
                        {
                            var v = vls[lampOrder[k].index];
                            Vector3 pos = v.localToWorldMatrix.GetColumn(3), fwd = v.localToWorldMatrix.GetColumn(2);
                            float coneScale = 0, cosOuter = -1;
                            if (v.lightType == LightType.Spot)
                            {
                                float inner = v.light ? v.light.innerSpotAngle : v.spotAngle * 0.8f;
                                cosOuter = Mathf.Cos(Mathf.Deg2Rad * v.spotAngle * 0.5f);
                                float cosInner = Mathf.Cos(Mathf.Deg2Rad * inner * 0.5f);
                                coneScale = 1f / Mathf.Max(cosInner - cosOuter, 1e-3f);
                            }
                            var fc = v.finalColor;
                            d.lampPos[count] = new Vector4(pos.x, pos.y, pos.z, 1f / Mathf.Max(v.range, 1e-3f));
                            d.lampCol[count] = new Vector4(fc.r, fc.g, fc.b, coneScale);
                            d.lampSpot[count] = new Vector4(fwd.x, fwd.y, fwd.z, cosOuter);
                            count++;
                        }
                    }
                    d.lampParams = new Vector4(count, s.lampStrength, 0, 0);
                    b.UseTexture(res.cameraDepthTexture);
                    b.UseTexture(res.cameraNormalsTexture);
                    b.SetRenderAttachment(res.activeColorTexture, 0, AccessFlags.Write);
                    b.SetRenderFunc((PassData p, RasterGraphContext ctx) =>
                    {
                        p.material.SetVector(P1, p.p1); p.material.SetVector(P2, p.p2); p.material.SetVector(Fade, p.fade);
                        p.material.SetVector(Texel, p.texel); p.material.SetVector(Sun, p.sun); p.material.SetVector(Col, p.col);
                        p.material.SetVector(Tone, p.tone); p.material.SetVector(LampParams, p.lampParams); p.material.SetVector(Foliage, p.foliage); p.material.SetVector(Style, p.style); p.material.SetVector(Roof, p.roof);
                        p.material.SetVectorArray(LampPos, p.lampPos); p.material.SetVectorArray(LampCol, p.lampCol); p.material.SetVectorArray(LampSpot, p.lampSpot);
                        Blitter.BlitTexture(ctx.cmd, p.source, new Vector4(1, 1, 0, 0), p.material, 0);
                    });
                }
            }
        }
    }
}
