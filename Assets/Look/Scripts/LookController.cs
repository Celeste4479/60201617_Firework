using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace ConCat.Look
{
    /// <summary>
    /// Time of day for the scene: blends LookProfiles placed on a 24-hour clock and applies the result to the
    /// main light, ambient light, sky and the grass shader. One per scene.
    /// </summary>
    [ExecuteAlways]
    [DisallowMultipleComponent]
    public class LookController : MonoBehaviour
    {
        [Serializable]
        public class Key
        {
            [Range(0, 24)] public float hour;
            public LookProfile profile;
        }

        [Tooltip("Current time of day (hours).")]
        [Range(0, 24)] public float time = 18.5f;
        [Tooltip("Profiles on the clock. Between two keys the look blends; it wraps around midnight.")]
        public List<Key> keys = new List<Key>();
        [Tooltip("If set, this profile is shown as-is and the clock is ignored (for tuning one mood).")]
        public LookProfile preview;

        [Header("Clock")]
        public bool advanceInPlayMode;
        [Tooltip("Keep the Game view redrawing outside play mode so wind and clouds move smoothly (uses GPU continuously).")]
        public bool animateInEditMode = true;
        [Tooltip("Real minutes for a full 24 hours.")]
        public float dayLengthMinutes = 24;

        [Header("Targets")]
        [Tooltip("Main directional light. Uses RenderSettings.sun if empty.")]
        public Light mainLight;
        [Tooltip("Skybox material using 'ConCat/Stylized Sky'. Its colours are driven from the profiles; cloud shape stays as set on the material.")]
        public Material skyMaterial;
        [Tooltip("Global post-processing volume. Its colour grade / bloom / vignette are driven from the profiles.")]
        public Volume postVolume;
        [Tooltip("Greyscale painted-patch texture for the ground under grass (tinted by the profile's Grass Ground colour).")]
        public Texture2D groundPatches;
        [Tooltip("World size (m) of one repeat of the ground patch texture.")]
        public float groundPatchTile = 60f;

        [Header("Shadow tint (shade side = base colour x tint)")]
        [Tooltip("Day tint, as seen on screen. Same as Ramp Toon's shade colour. Other times of day shift it by how the " +
                 "profile's Grass Shadow differs from Day Shadow Reference (exactly like Ramp Toon).")]
        public Color shadowTintDay = new Color(0.42f, 0.42f, 0.50f);
        [Tooltip("Look_Day's Grass Shadow (the reference Ramp Toon shifts against).")]
        public Color dayShadowReference = new Color(0.55f, 0.6f, 0.75f);
        [Tooltip("Sky light added on top of the toon light for terrain, reeds and leaves (x SH), like Ramp Toon's Ambient.")]
        [Range(0, 1.5f)] public float toonAmbient = 0.3f;

        public static LookController Current { get; private set; }
        /// <summary>The blended look currently applied (a runtime copy; don't save it).</summary>
        public LookProfile State => state;
        /// <summary>Raised after every apply, for other look systems.</summary>
        public event Action<LookProfile> Applied;

        LookProfile state, fallback;

        static readonly int ShadowTintId = Shader.PropertyToID("_LookGrassShadow");
        static readonly int LookShadowTintId = Shader.PropertyToID("_LookShadowTint"), LookToonParamsId = Shader.PropertyToID("_LookToonParams");
        static readonly int GrassTintId = Shader.PropertyToID("_LookGrassTint");
        static readonly int SunDirId = Shader.PropertyToID("_LookSunDir");
        static readonly int WindowId = Shader.PropertyToID("_LookWindow");
        static readonly int GrassGroundId = Shader.PropertyToID("_LookGrassGround");
        static readonly int GroundPatchesId = Shader.PropertyToID("_LookGroundPatches");
        static readonly int GroundPatchTileId = Shader.PropertyToID("_LookGroundPatchTile");
        static readonly int SkyHorSunId = Shader.PropertyToID("_LookSkyHorizonSun");
        static readonly int SkyHorAwayId = Shader.PropertyToID("_LookSkyHorizonAway");
        static readonly int SkyHighSunId = Shader.PropertyToID("_LookSkyHighSun");
        static readonly int SkyHighAwayId = Shader.PropertyToID("_LookSkyHighAway");
        static readonly int SkyZenithId = Shader.PropertyToID("_LookSkyZenith");
        static readonly int WindId = Shader.PropertyToID("_LookWind");
        static readonly int Wind2Id = Shader.PropertyToID("_LookWind2");
        static readonly int FogSunId = Shader.PropertyToID("_LookFogSun");
        static readonly int FogAwayId = Shader.PropertyToID("_LookFogAway");
        static readonly int FogGlowId = Shader.PropertyToID("_LookFogGlow");
        static readonly int FogParamsId = Shader.PropertyToID("_LookFogParams");
        static readonly int FogParams2Id = Shader.PropertyToID("_LookFogParams2");

        void OnEnable()
        {
            Current = this; Apply();
#if UNITY_EDITOR
            UnityEditor.EditorApplication.update -= EditorTick; UnityEditor.EditorApplication.update += EditorTick;
#endif
        }
        void OnDisable()
        {
#if UNITY_EDITOR
            UnityEditor.EditorApplication.update -= EditorTick;
#endif
            if (Current == this) Current = null;
            Shader.SetGlobalVector(ShadowTintId, Vector4.zero);   // grass falls back to its own material values
            Shader.SetGlobalVector(LookShadowTintId, Vector4.zero); // shadow tint falls back to the day value
            Shader.SetGlobalVector(GrassTintId, Vector4.zero);
            Shader.SetGlobalVector(FogSunId, Vector4.zero);       // haze pass passes the image through
            Shader.SetGlobalVector(Wind2Id, Vector4.zero);        // grass uses its own material wind
        }
        void OnValidate() { if (isActiveAndEnabled) Apply(); }

        void Update()
        {
            if (Application.isPlaying && advanceInPlayMode && dayLengthMinutes > 0)
                time = Mathf.Repeat(time + Time.deltaTime * 24f / (dayLengthMinutes * 60f), 24f);
            Apply();
        }

#if UNITY_EDITOR
        // outside play mode Unity only redraws on changes, so wind / clouds would advance in jumps
        void EditorTick() { if (animateInEditMode && !Application.isPlaying) UnityEditor.EditorApplication.QueuePlayerLoopUpdate(); }
#endif

        public void SetTime(float hour) { time = Mathf.Repeat(hour, 24f); Apply(); }

        static LookProfile Runtime(ref LookProfile p, string name)
        {
            if (!p) { p = ScriptableObject.CreateInstance<LookProfile>(); p.name = name; p.hideFlags = HideFlags.HideAndDontSave; }
            return p;
        }

        /// <summary>Blended look at the given hour, written into the controller's runtime state.</summary>
        public LookProfile Evaluate(float hour)
        {
            var dst = Runtime(ref state, "Look (runtime)");
            if (preview) { LookProfile.Blend(preview, preview, 0, dst); return dst; }
            var valid = keys.FindAll(k => k != null && k.profile);
            if (valid.Count == 0) { var f = Runtime(ref fallback, "Look (default)"); LookProfile.Blend(f, f, 0, dst); return dst; }
            if (valid.Count == 1) { LookProfile.Blend(valid[0].profile, valid[0].profile, 0, dst); return dst; }
            valid.Sort((a, b) => a.hour.CompareTo(b.hour));

            // the last key at or before `hour` (wrapping), and the next one
            int i = valid.FindLastIndex(k => k.hour <= hour);
            if (i < 0) i = valid.Count - 1;
            var a0 = valid[i]; var b0 = valid[(i + 1) % valid.Count];
            float span = Mathf.Repeat(b0.hour - a0.hour, 24f); if (span <= 0) span = 24f;
            float t = Mathf.Repeat(hour - a0.hour, 24f) / span;
            t = t * t * (3f - 2f * t);
            LookProfile.Blend(a0.profile, b0.profile, t, dst);
            return dst;
        }

        public void Apply()
        {
            var s = Evaluate(time);

            var L = mainLight ? mainLight : RenderSettings.sun;
            Vector3 toLight = Quaternion.Euler(-s.lightElevation, s.lightAzimuth, 0f) * Vector3.forward;
            if (L)
            {
                L.transform.rotation = Quaternion.LookRotation(-toLight);   // light shines away from where it comes from
                L.color = s.lightColor;
                L.useColorTemperature = false;
                L.intensity = s.lightIntensity;
                L.shadowStrength = s.shadowStrength;
                L.enabled = s.lightElevation > -5f;
                RenderSettings.sun = L;
            }
            Shader.SetGlobalVector(SunDirId, toLight);

            RenderSettings.ambientMode = AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = s.ambientSky;
            RenderSettings.ambientEquatorColor = s.ambientEquator;
            RenderSettings.ambientGroundColor = s.ambientGround;

            var sh = s.grassShadow; Shader.SetGlobalVector(ShadowTintId, new Vector4(sh.r, sh.g, sh.b, 1));
            // shadow tint: day value shifted by grassShadow / day reference in display space, then linear (= Ramp Toon's ShiftByLook)
            var tint = new Color(shadowTintDay.r * sh.r / Mathf.Max(dayShadowReference.r, 0.01f),
                                 shadowTintDay.g * sh.g / Mathf.Max(dayShadowReference.g, 0.01f),
                                 shadowTintDay.b * sh.b / Mathf.Max(dayShadowReference.b, 0.01f)).linear;
            Shader.SetGlobalVector(LookShadowTintId, new Vector4(tint.r, tint.g, tint.b, 1));
            Shader.SetGlobalVector(LookToonParamsId, new Vector4(toonAmbient, 0, 0, 0));
            var gt = s.grassTint; Shader.SetGlobalVector(GrassTintId, new Vector4(gt.r, gt.g, gt.b, s.grassBacklight));

            if (skyMaterial)
            {
                if (RenderSettings.skybox != skyMaterial) RenderSettings.skybox = skyMaterial;
                var m = skyMaterial;
                // The sky's colour properties are [HDR]: Unity hands them to the shader as they are, without the
                // display→linear conversion other colours get. So convert here (.linear), like the haze and water
                // colours below: a profile value then means the colour as it shows on screen (2026-11-15; before this,
                // e.g. a zenith of (0.22, 0.45, 0.90) displayed as (0.51, 0.70, 0.95)). Existing profiles were
                // re-expressed (value = old.gamma) at the same time, so the sunset and night skies did not change.
                m.SetColor("_HorizonColor", s.skyHorizon.linear); m.SetColor("_LowColor", s.skyLow.linear); m.SetColor("_HighColor", s.skyHigh.linear);
                m.SetColor("_ZenithColor", s.skyZenith.linear); m.SetColor("_GroundColor", s.skyGround.linear);
                m.SetColor("_HorizonAway", s.skyHorizonAway.linear); m.SetColor("_LowAway", s.skyLowAway.linear); m.SetColor("_HighAway", s.skyHighAway.linear);
                m.SetColor("_CloudLitAway", s.cloudLitAway.linear); m.SetFloat("_SunSideSpread", s.sunSideSpread);
                m.SetFloat("_LowHeight", s.skyLowHeight); m.SetFloat("_HighHeight", s.skyHighHeight); m.SetFloat("_ZenithHeight", s.skyZenithHeight);
                m.SetColor("_GlowColor", s.sunGlow.linear); m.SetFloat("_GlowPower", s.sunGlowPower); m.SetFloat("_GlowHeight", s.sunGlowHeight);
                m.SetColor("_DiscColor", s.discColor.linear); m.SetFloat("_DiscSize", s.discSize);
                m.SetColor("_CloudLit", s.cloudLit.linear); m.SetColor("_CloudShade", s.cloudShade.linear);
                m.SetFloat("_CloudCoverage", s.cloudCoverage); m.SetFloat("_CloudOpacity", s.cloudOpacity); m.SetFloat("_CloudLitBias", s.cloudLitAmount);
                m.SetFloat("_StarIntensity", s.stars);
            }

            // haze (read by the 'ConCat/Stylized Haze' full-screen pass); Unity's own fog stays off
            RenderSettings.fog = false;
            Shader.SetGlobalVector(FogSunId, new Vector4(s.hazeSun.linear.r, s.hazeSun.linear.g, s.hazeSun.linear.b, 1));
            Shader.SetGlobalVector(FogAwayId, new Vector4(s.hazeAway.linear.r, s.hazeAway.linear.g, s.hazeAway.linear.b, s.sunSideSpread));
            Shader.SetGlobalVector(FogGlowId, new Vector4(s.hazeSunGlow.linear.r, s.hazeSunGlow.linear.g, s.hazeSunGlow.linear.b, s.hazeSunGlowPower));
            Shader.SetGlobalVector(FogParamsId, new Vector4(s.hazeDensity, s.hazeStart, s.hazeHeightDensity, s.hazeHeightFalloff));
            Shader.SetGlobalVector(FogParams2Id, new Vector4(s.hazeBaseHeight, s.hazeMaxOpacity, 0, 0));

            // wind (read by the grass shader; later by trees / smoke)
            float wa = s.windDirection * Mathf.Deg2Rad;
            Shader.SetGlobalVector(WindId, new Vector4(Mathf.Sin(wa), Mathf.Cos(wa), s.windLean, s.gustStrength));
            Shader.SetGlobalVector(Wind2Id, new Vector4(s.gustSpeed, s.gustSpacing, s.windStrength, 1));

            // sky colours for reflections (water)
            Shader.SetGlobalColor(SkyHorSunId, s.skyHorizon.linear); Shader.SetGlobalColor(SkyHorAwayId, s.skyHorizonAway.linear);
            Shader.SetGlobalColor(SkyHighSunId, s.skyHigh.linear); Shader.SetGlobalColor(SkyHighAwayId, s.skyHighAway.linear);
            Shader.SetGlobalColor(SkyZenithId, s.skyZenith.linear);

            // window glow (read by 'ConCat/Window Glow'; lamps follow via the Applied event)
            var wc = s.windowColor.linear;
            Shader.SetGlobalVector(WindowId, new Vector4(wc.r, wc.g, wc.b, s.windowGlow));

            ApplyGround(s);
            ApplyPost(s);
            Applied?.Invoke(s);
        }

        // ---- ground under grass: tint the terrain's grass layers (field_*) via TerrainLayer.diffuseRemapMax ----
        readonly Dictionary<Texture, Color> layerAverage = new Dictionary<Texture, Color>();

        static Color Average(Texture tex)
        {
            if (!tex) return Color.white;
            var rt = RenderTexture.GetTemporary(4, 4, 0, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB);
            Graphics.Blit(tex, rt);
            var prev = RenderTexture.active; RenderTexture.active = rt;
            var t = new Texture2D(4, 4, TextureFormat.RGBA32, false);
            t.ReadPixels(new Rect(0, 0, 4, 4), 0, 0); t.Apply();
            RenderTexture.active = prev; RenderTexture.ReleaseTemporary(rt);
            Color sum = Color.clear; foreach (var c in t.GetPixels()) sum += c;
            if (Application.isPlaying) Destroy(t); else DestroyImmediate(t);
            return sum / 16f;
        }

        void ApplyGround(LookProfile s)
        {
            var gg = s.grassGround.linear;
            Shader.SetGlobalVector(GrassGroundId, new Vector4(gg.r, gg.g, gg.b, s.grassGroundAmount > 0.01f ? 1 : 0));
            var terrain = Terrain.activeTerrain;
            if (!terrain || !terrain.terrainData) return;
            // reeds share the ground's big light / shade patches: publish the patch texture and its tiling
            if (groundPatches)
            {
                if (!layerAverage.TryGetValue(groundPatches, out var pAvg)) layerAverage[groundPatches] = pAvg = Average(groundPatches);
                var tp = terrain.transform.position;
                Shader.SetGlobalTexture(GroundPatchesId, groundPatches);
                Shader.SetGlobalVector(GroundPatchTileId, new Vector4(groundPatchTile, Mathf.Max(Mathf.GammaToLinearSpace(pAvg.r), 0.01f), tp.x, tp.z));
            }
            foreach (var layer in terrain.terrainData.terrainLayers)
            {
                if (!layer || !layer.name.StartsWith("field_")) continue;
                // painted look: large soft colour patches instead of a flat colour (the blades only cover the near ground)
                if (groundPatches && layer.diffuseTexture != groundPatches)
                {
                    layer.diffuseTexture = groundPatches;
                    layer.tileSize = new Vector2(groundPatchTile, groundPatchTile);
#if UNITY_EDITOR
                    UnityEditor.EditorUtility.SetDirty(layer);
#endif
                }
                var tex = layer.diffuseTexture;
                if (!tex || !layerAverage.TryGetValue(tex, out var avg)) { avg = Average(tex); if (tex) layerAverage[tex] = avg; }
                // the remap multiplies the linear albedo, so work in linear (matches the reed shader's ground colour)
                var target = s.grassGround.linear; var al = avg.linear;
                Vector4 scale = new Vector4(
                    Mathf.Lerp(1, target.r / Mathf.Max(al.r, 0.01f), s.grassGroundAmount),
                    Mathf.Lerp(1, target.g / Mathf.Max(al.g, 0.01f), s.grassGroundAmount),
                    Mathf.Lerp(1, target.b / Mathf.Max(al.b, 0.01f), s.grassGroundAmount), 1);
                if (layer.diffuseRemapMax != scale) { layer.diffuseRemapMin = Vector4.zero; layer.diffuseRemapMax = scale; }
            }
        }

        void ApplyPost(LookProfile s)
        {
            var p = postVolume ? postVolume.sharedProfile : null;
            if (!p) return;
            T Get<T>() where T : VolumeComponent { if (!p.TryGet<T>(out var c)) c = p.Add<T>(true); c.active = true; return c; }

            var tm = Get<UnityEngine.Rendering.Universal.Tonemapping>();
            tm.mode.Override(UnityEngine.Rendering.Universal.TonemappingMode.Neutral);   // keeps oranges orange (ACES pushes them yellow)

            var ca = Get<UnityEngine.Rendering.Universal.ColorAdjustments>();
            ca.postExposure.Override(s.postExposure);
            ca.contrast.Override(s.contrast);
            ca.saturation.Override(s.saturation);
            ca.colorFilter.Override(s.colorFilter);

            var st = Get<UnityEngine.Rendering.Universal.SplitToning>();
            st.shadows.Override(s.splitShadows);
            st.highlights.Override(s.splitHighlights);
            st.balance.Override(s.splitBalance);

            var bl = Get<UnityEngine.Rendering.Universal.Bloom>();
            bl.intensity.Override(s.bloomIntensity);
            bl.threshold.Override(s.bloomThreshold);
            bl.tint.Override(s.bloomTint);
            bl.scatter.Override(0.7f);

            var vg = Get<UnityEngine.Rendering.Universal.Vignette>();
            vg.intensity.Override(s.vignette);
            vg.color.Override(s.vignetteColor);
            vg.smoothness.Override(0.45f);
        }
    }
}
