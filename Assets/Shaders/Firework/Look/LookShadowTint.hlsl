// Shadow tint (post step 2, 2026-11-15): the shade side of a surface = its base colour x a tint colour, the same rule
// Ramp Toon uses (_ShadeColor). Shade = facing away from the sun OR in the (ray-traced) shadow.
// The look system sends the tint for the current time of day: day = (0.42, 0.42, 0.50) as seen on screen, sunset /
// night shifted by how the profile's shadow colour differs from day (exactly Ramp Toon's ShiftByLook).
#ifndef LOOK_SHADOW_TINT_INCLUDED
#define LOOK_SHADOW_TINT_INCLUDED

float4 _LookShadowTint;    // rgb linear tint, a = 1 while the look system drives it
float4 _LookToonParams;    // x = sky light added on top (x SH), like Ramp Toon's _Ambient

// (0.42, 0.42, 0.50) in display space = the day tint when the look system is off
float3 LookShadowTint() { return _LookShadowTint.a > 0.5 ? _LookShadowTint.rgb : float3(0.1470, 0.1470, 0.2140); }
float LookToonAmbient() { return _LookShadowTint.a > 0.5 ? _LookToonParams.x : 0.3; }

// light on a surface: shade side = tint, lit side = sunlight, plus a little sky light
//   lit = how lit it is, 0..1 (N.L or a ramp, already x shadow)
float3 LookToonLight(float3 sunColour, float lit, float3 sh)
{
    return lerp(LookShadowTint(), sunColour, saturate(lit)) + sh * LookToonAmbient();
}

#endif
