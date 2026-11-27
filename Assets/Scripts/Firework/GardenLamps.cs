using System.Collections.Generic;
using ConCat.Look;
using UnityEngine;

namespace GardenTools
{
    /// <summary>
    /// The garden's lamp posts for the look system: one point light per post, lit by the look profile
    /// (brightness = the profile's Window Glow x Lamp Intensity, so they are off by day), shining in the pack's
    /// two hard-edged bands. This is the lamp half of the pack's LookWindows, which itself needs the map importer
    /// and so is not in this project; the default values below are that script's.
    /// </summary>
    [ExecuteAlways]
    public class GardenLamps : MonoBehaviour
    {
        public Color lampColor = new Color(1f, 0.62f, 0.3f);
        public float lampRange = 9f;
        [Tooltip("Brightness as a multiple of the look profile's lamp intensity.")]
        public float intensityScale = 1f;

        [Header("Light bands (all lamps)")]
        [Tooltip("Lamps light in two hard-edged bands by distance instead of a smooth falloff.")]
        public bool lightBands = true;
        [Tooltip("Inner (bright) band ends at this fraction of the light range.")]
        [Range(0.05f, 1)] public float bandInner = 0.35f;
        [Tooltip("Outer (dim) band ends at this fraction of the light range; nothing beyond.")]
        [Range(0.05f, 1)] public float bandOuter = 1f;
        public float levelInner = 1.2f;
        public float levelOuter = 0.45f;
        [Tooltip("Colour of the outer band relative to the light (deeper orange).")]
        public Color outerTint = new Color(1f, 0.8f, 0.65f);
        [Tooltip("Band edges loosen with distance from the light. 0 = every edge as hard as one pixel.")]
        [Range(0, 0.5f)] public float bandSoftness = 0.15f;
        // plaza addition (2026-11-20; 33d2's copy has none of this): each band dims gradually toward the rim of the pool
        [Tooltip("How much each band fades with distance from the lamp (0 = flat bands, as the pack has them).")]
        [Range(0, 1)] public float bandFade = 0f;
        [Tooltip("Shape of that fade: level x (1 - distance / outer band edge) ^ this. Higher = dims sooner.")]
        [Range(0.3f, 4)] public float bandFadePower = 1f;
        // plaza addition (2026-11-21, user: "가로등이 조금 더 산란되게, 최대 밝기범위는 유지"): the light spreads further and softer
        // round its pool while the bright inner band stays as it is
        [Tooltip("The outer band's edge loosens this many times more than the inner one (0 = the same).")]
        [Range(0, 4)] public float outerSoftness = 0f;
        [Tooltip("Level of a smooth glow under the bands, out to the light's range (0 = none). The brighter of band and glow shows.")]
        [Range(0, 1)] public float scatter = 0f;
        [Tooltip("Falloff of that glow: level x (1 - distance / range) ^ this.")]
        [Range(0.5f, 4)] public float scatterPower = 1.5f;

        [Tooltip("The lamp posts' lights (filled in by Garden > 4 Apply Night Look).")]
        public List<Light> lights = new List<Light>();

        static readonly int LampBandsId = Shader.PropertyToID("_LookLampBands"), LampTintId = Shader.PropertyToID("_LookLampOuterTint"), LampSoftId = Shader.PropertyToID("_LookLampSoft");
        static readonly int LampFadeId = Shader.PropertyToID("_LookLampFade"), LampScatterId = Shader.PropertyToID("_LookLampScatter");
        // the lamps for the plaza's atmosphere pass (glow in the air round each lantern): positions, w = intensity; colour (linear)
        const int MaxPublished = 64;
        static readonly int LampPosId = Shader.PropertyToID("_PlazaLampPos"), LampCountId = Shader.PropertyToID("_PlazaLampCount"), LampColId = Shader.PropertyToID("_PlazaLampColor");
        readonly Vector4[] published = new Vector4[MaxPublished];
        LookController hooked;

        void OnEnable() { Hook(); }
        void OnDisable()
        {
            if (hooked) hooked.Applied -= OnLook;
            hooked = null;
            Shader.SetGlobalVector(LampBandsId, Vector4.zero);   // lamps fall back to the smooth falloff
            Shader.SetGlobalVector(LampFadeId, Vector4.zero);
            Shader.SetGlobalVector(LampScatterId, Vector4.zero);
            Shader.SetGlobalFloat(LampCountId, 0);
        }
        void OnValidate() { if (isActiveAndEnabled) Refresh(); }
        void Update() { if (hooked != LookController.Current || !hooked) Hook(); }   // the controller may come up after this component

        void Hook()
        {
            if (hooked) hooked.Applied -= OnLook;
            hooked = LookController.Current ? LookController.Current : FindAnyObjectByType<LookController>();
            if (hooked) hooked.Applied += OnLook;
            Refresh();
        }

        /// <summary>Apply the current look to the lamps now.</summary>
        public void Refresh()
        {
            if (hooked && hooked.State) OnLook(hooked.State);
            else { SetBandGlobals(); foreach (var l in lights) if (l) l.enabled = false; Publish(); }   // no look system: lamps off
        }

        void Publish()
        {
            int n = 0;
            foreach (var l in lights)
            {
                if (!l || !l.enabled || l.intensity <= 0f || n >= MaxPublished) continue;
                var p = l.transform.position; published[n++] = new Vector4(p.x, p.y, p.z, l.intensity);
            }
            for (int i = n; i < MaxPublished; i++) published[i] = Vector4.zero;
            Shader.SetGlobalVectorArray(LampPosId, published);
            Shader.SetGlobalFloat(LampCountId, n);
            var c = lampColor.linear; Shader.SetGlobalVector(LampColId, new Vector4(c.r, c.g, c.b, lampRange));
        }

        void SetBandGlobals()
        {
            Shader.SetGlobalVector(LampBandsId, lightBands ? new Vector4(bandInner, Mathf.Max(bandOuter, bandInner + 0.01f), levelInner, levelOuter) : Vector4.zero);
            var t = outerTint.linear; Shader.SetGlobalVector(LampTintId, new Vector4(t.r, t.g, t.b, 1));
            Shader.SetGlobalVector(LampSoftId, new Vector4(bandSoftness, outerSoftness, 0, 0));
            Shader.SetGlobalVector(LampFadeId, new Vector4(bandFade, bandFadePower, 0, 0));
            Shader.SetGlobalVector(LampScatterId, new Vector4(scatter, scatterPower, 0, 0));
        }

        void OnLook(LookProfile s)
        {
            float glow = s.windowGlow;
            foreach (var l in lights)
            {
                if (!l) continue;
                l.color = lampColor; l.range = lampRange;
                l.intensity = glow * s.lampIntensity * intensityScale;
                l.enabled = glow > 0.02f;
            }
            SetBandGlobals();
            Publish();
        }
    }
}
