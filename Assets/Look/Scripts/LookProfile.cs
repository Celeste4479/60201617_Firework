using System;
using System.Linq;
using System.Reflection;
using UnityEngine;

namespace ConCat.Look
{
    /// <summary>Marks a float field as an angle in degrees, so blends take the short way round.</summary>
    [AttributeUsage(AttributeTargets.Field)]
    public class AngleAttribute : Attribute { }

    /// <summary>
    /// One mood of the scene (day, sunset, night, …). A LookController blends these by time of day.
    /// Every public float / Color field is blended automatically, so later stages (haze, post-processing,
    /// wind, water) only add fields here.
    /// </summary>
    [CreateAssetMenu(menuName = "ConCat/Look Profile", fileName = "Look_New")]
    public class LookProfile : ScriptableObject
    {
        [Header("Main light (sun, or moon at night)")]
        [Tooltip("Height of the light above the horizon in degrees. Low = long shadows, warm light.")]
        [Range(-10, 90)] public float lightElevation = 45;
        [Tooltip("Compass direction the light comes FROM, in degrees (0 = north / +Z, 90 = east / +X).")]
        [Range(0, 360), Angle] public float lightAzimuth = 150;
        public Color lightColor = new Color(1f, 0.96f, 0.9f);
        [Range(0, 5)] public float lightIntensity = 1.4f;
        [Range(0, 1)] public float shadowStrength = 0.8f;

        [Header("Ambient (colour of everything the light doesn't reach)")]
        [ColorUsage(false, true)] public Color ambientSky = new Color(0.55f, 0.65f, 0.8f);
        [ColorUsage(false, true)] public Color ambientEquator = new Color(0.6f, 0.62f, 0.6f);
        [ColorUsage(false, true)] public Color ambientGround = new Color(0.35f, 0.32f, 0.25f);

        [Header("Grass")]
        [Tooltip("Colour of grass in shadow (replaces the sun colour there). Cool violet keeps sunsets painterly.")]
        public Color grassShadow = new Color(0.55f, 0.6f, 0.75f);
        [Tooltip("Multiplies all blade colours.")]
        public Color grassTint = Color.white;
        [Tooltip("How strongly blade tips glow when the light is behind them.")]
        [Range(0, 6)] public float grassBacklight = 1f;
        [Tooltip("Ground colour under grass (the shaded mass between blades). Painted look: a shade tone of the grass.")]
        public Color grassGround = new Color(0.35f, 0.3f, 0.2f);
        [Tooltip("0 = keep the imported ground colours, 1 = ground under grass fully takes Grass Ground.")]
        [Range(0, 1)] public float grassGroundAmount = 0f;

        [Header("Sky gradient (bands from the horizon up)")]
        [ColorUsage(false, true)] public Color skyHorizon = new Color(0.7f, 0.82f, 0.92f);
        [ColorUsage(false, true)] public Color skyLow = new Color(0.55f, 0.72f, 0.92f);
        [ColorUsage(false, true)] public Color skyHigh = new Color(0.35f, 0.58f, 0.92f);
        [ColorUsage(false, true)] public Color skyZenith = new Color(0.25f, 0.45f, 0.85f);
        [ColorUsage(false, true)] public Color skyGround = new Color(0.45f, 0.48f, 0.5f);
        [Tooltip("Elevation (deg) where the low band is fully reached.")]
        [Range(0, 30)] public float skyLowHeight = 5;
        [Tooltip("Elevation (deg) where the high band is fully reached.")]
        [Range(0, 60)] public float skyHighHeight = 16;
        [Tooltip("Elevation (deg) where the zenith colour is fully reached.")]
        [Range(0, 90)] public float skyZenithHeight = 45;

        [Header("Sky away from the sun (the side that turns to night first)")]
        [ColorUsage(false, true)] public Color skyHorizonAway = new Color(0.7f, 0.82f, 0.92f);
        [ColorUsage(false, true)] public Color skyLowAway = new Color(0.55f, 0.72f, 0.92f);
        [ColorUsage(false, true)] public Color skyHighAway = new Color(0.35f, 0.58f, 0.92f);
        [ColorUsage(false, true)] public Color cloudLitAway = new Color(1.1f, 1.1f, 1.1f);
        [Tooltip("How far around the sky the sun-side colours reach. Low = wide.")]
        [Range(0.3f, 4)] public float sunSideSpread = 1.2f;

        [Header("Sky: sun glow and disc")]
        [ColorUsage(false, true)] public Color sunGlow = new Color(0.4f, 0.4f, 0.3f);
        [Tooltip("Low = glow spreads wide across the sky.")]
        [Range(0.5f, 32)] public float sunGlowPower = 6;
        [Tooltip("High = glow stays close to the horizon.")]
        [Range(0, 20)] public float sunGlowHeight = 2;
        [Tooltip("Sun disc by day, moon disc at night (it follows the main light).")]
        [ColorUsage(false, true)] public Color discColor = new Color(3f, 2.9f, 2.6f);
        [Range(0.2f, 10)] public float discSize = 1.6f;

        [Header("Sky: clouds and stars")]
        [ColorUsage(false, true)] public Color cloudLit = new Color(1.1f, 1.1f, 1.1f);
        [ColorUsage(false, true)] public Color cloudShade = new Color(0.62f, 0.68f, 0.8f);
        [Range(0, 1)] public float cloudCoverage = 0.4f;
        [Range(0, 1)] public float cloudOpacity = 1f;
        [Tooltip("Pushes clouds toward their lit colour (low sun lighting cloud undersides).")]
        [Range(-0.5f, 1)] public float cloudLitAmount = 0f;
        [Range(0, 3)] public float stars = 0f;

        [Header("Haze (aerial perspective)")]
        [Tooltip("Haze colour looking toward the sun.")]
        [ColorUsage(false, true)] public Color hazeSun = new Color(0.72f, 0.8f, 0.9f);
        [Tooltip("Haze colour looking away from the sun.")]
        [ColorUsage(false, true)] public Color hazeAway = new Color(0.68f, 0.78f, 0.92f);
        [Tooltip("Extra glow in the haze right around the sun.")]
        [ColorUsage(false, true)] public Color hazeSunGlow = new Color(0.2f, 0.18f, 0.12f);
        [Range(1, 64)] public float hazeSunGlowPower = 8;
        [Tooltip("Distance haze thickness. 0.004 ≈ half hidden at 200 m.")]
        [Range(0, 0.03f)] public float hazeDensity = 0.0015f;
        [Tooltip("No distance haze closer than this (m).")]
        [Range(0, 200)] public float hazeStart = 20;
        [Tooltip("Low-lying haze thickness at its base height.")]
        [Range(0, 0.1f)] public float hazeHeightDensity = 0.004f;
        [Tooltip("How fast the low haze thins with height (1/m). 0.05 ≈ thins out over ~20 m.")]
        [Range(0.005f, 0.5f)] public float hazeHeightFalloff = 0.05f;
        [Tooltip("Height (m) where the low haze is thickest.")]
        [Range(-20, 100)] public float hazeBaseHeight = 0;
        [Tooltip("Haze never covers more than this.")]
        [Range(0, 1)] public float hazeMaxOpacity = 0.9f;

        [Header("Wind (shared by grass and, later, trees / smoke)")]
        [Tooltip("Compass direction the wind blows TOWARD (0 = north / +Z, 90 = east / +X).")]
        [Range(0, 360), Angle] public float windDirection = 60;
        [Tooltip("Overall wind multiplier (lean, gusts and idle sway). 0 = still.")]
        [Range(0, 3)] public float windStrength = 1f;
        [Tooltip("How far the grass leans downwind all the time.")]
        [Range(0, 1.2f)] public float windLean = 0.2f;
        [Tooltip("Extra bend when a gust passes.")]
        [Range(0, 1)] public float gustStrength = 0.3f;
        [Tooltip("How fast gust waves travel.")]
        [Range(0, 3)] public float gustSpeed = 0.9f;
        [Tooltip("Distance between gust waves (m).")]
        [Range(2, 60)] public float gustSpacing = 14;

        [Header("Window lights and lamps")]
        [Tooltip("0 = windows dark (day), 1 = fully lit (night).")]
        [Range(0, 1)] public float windowGlow = 0;
        [Tooltip("Colour of lit windows (HDR: above 1 glows with bloom).")]
        [ColorUsage(false, true)] public Color windowColor = new Color(2.6f, 1.5f, 0.6f);
        [Tooltip("Brightness of the warm lamps outside buildings at full glow.")]
        [Range(0, 8)] public float lampIntensity = 2.5f;

        [Header("Post-processing (colour grade)")]
        [Range(-3, 3)] public float postExposure = 0;
        [Range(-50, 50)] public float contrast = 5;
        [Range(-50, 60)] public float saturation = 10;
        [Tooltip("Tints the whole image (white = none).")]
        public Color colorFilter = Color.white;
        [Tooltip("Tint of the dark parts of the image (grey = none). Violet makes sunsets painterly.")]
        public Color splitShadows = new Color(0.5f, 0.5f, 0.5f);
        [Tooltip("Tint of the bright parts (grey = none).")]
        public Color splitHighlights = new Color(0.5f, 0.5f, 0.5f);
        [Tooltip("-100 = more of the image counts as shadow, +100 = more counts as highlight.")]
        [Range(-100, 100)] public float splitBalance = 0;
        [Tooltip("Glow around bright things (sun, sky near the sun).")]
        [Range(0, 3)] public float bloomIntensity = 0.4f;
        [Range(0.5f, 2)] public float bloomThreshold = 1f;
        public Color bloomTint = Color.white;
        [Range(0, 0.6f)] public float vignette = 0.15f;
        public Color vignetteColor = Color.black;

        // ---- blending ----
        static FieldInfo[] floats, colors;
        static void Cache()
        {
            if (floats != null) return;
            var all = typeof(LookProfile).GetFields(BindingFlags.Public | BindingFlags.Instance);
            floats = all.Where(f => f.FieldType == typeof(float)).ToArray();
            colors = all.Where(f => f.FieldType == typeof(Color)).ToArray();
        }

        /// <summary>Writes the blend of a and b (t = 0..1) into dst.</summary>
        public static void Blend(LookProfile a, LookProfile b, float t, LookProfile dst)
        {
            Cache();
            foreach (var f in floats)
            {
                float x = (float)f.GetValue(a), y = (float)f.GetValue(b);
                bool angle = f.IsDefined(typeof(AngleAttribute), false);
                f.SetValue(dst, angle ? Mathf.Repeat(Mathf.LerpAngle(x, y, t), 360f) : Mathf.Lerp(x, y, t));
            }
            foreach (var f in colors) f.SetValue(dst, Color.Lerp((Color)f.GetValue(a), (Color)f.GetValue(b), t));
        }
    }
}
