using UnityEngine;
#if ENABLE_INPUT_SYSTEM
using UnityEngine.InputSystem;
#endif

namespace Firework
{
    [DisallowMultipleComponent]
    public sealed class IceFirework : MonoBehaviour
    {
        [Header("Launch")]
        [Min(1f)] public float burstHeight = 14f;
        [Min(0.2f)] public float flightDuration = 1.65f;
        [Min(0f)] public float firstLaunchDelay = 0.7f;
        [Min(0.1f)] public float repeatInterval = 7f;
        public bool playOnStart = true;
        public bool repeat = true;
        public bool spaceToLaunch = true;
        [HideInInspector] public bool sequenceControlled;
        [Header("Particle groups")]
        public Transform flightHead;
        public Transform burstCenter;
        public ParticleSystem[] launchParticles;
        public ParticleSystem[] flightParticles;
        public ParticleSystem[] burstParticles;
        public Light iceLight;
        public const float FadeDuration = 4.5f;
        public bool IsRunning { get; private set; }
        public bool HasBurst { get; private set; }
        public float SequenceTime { get; private set; }
        float waitTime;

        void Start() { waitTime = playOnStart ? firstLaunchDelay : float.PositiveInfinity; }
        void Update()
        {
            if (sequenceControlled) return;
            bool launch = false;
#if ENABLE_INPUT_SYSTEM
            launch = spaceToLaunch && Keyboard.current != null && Keyboard.current.spaceKey.wasPressedThisFrame;
#elif ENABLE_LEGACY_INPUT_MANAGER
            launch = spaceToLaunch && Input.GetKeyDown(KeyCode.Space);
#endif
            if (launch) PlayFirework();
            if (IsRunning) Advance(Time.deltaTime, false);
            else if ((waitTime -= Time.deltaTime) <= 0f) PlayFirework();
        }

        [ContextMenu("Launch Ice Firework")]
        public void PlayFirework()
        {
            StopFirework();
            if (!flightHead || !burstCenter) return;
            burstCenter.localPosition = Vector3.up * burstHeight;
            flightHead.localPosition = Vector3.zero;
            IsRunning = true;
            Play(launchParticles);
            Play(flightParticles);
            if (iceLight) { iceLight.enabled = true; iceLight.intensity = 2f; }
        }

        // The editor preview advances these same particle groups without entering Play mode.
        public void Advance(float deltaTime, bool simulateParticles)
        {
            if (!IsRunning || deltaTime <= 0f) return;
            float remaining = deltaTime;
            while (remaining > 0.00001f && IsRunning)
            {
                float step = Mathf.Min(remaining, 1f / 60f);
                if (!HasBurst) step = Mathf.Min(step, Mathf.Max(0.00001f, flightDuration - SequenceTime));
                SequenceTime += step;
                remaining -= step;
                if (!HasBurst)
                {
                    float t = Mathf.Clamp01(SequenceTime / flightDuration);
                    flightHead.localPosition = Vector3.up * burstHeight * (1f - Mathf.Pow(1f - t, 1.35f));
                }
                if (simulateParticles)
                {
                    Simulate(launchParticles, step);
                    Simulate(flightParticles, step);
                    if (HasBurst) Simulate(burstParticles, step);
                }
                if (!HasBurst && SequenceTime >= flightDuration - 0.00001f)
                {
                    HasBurst = true;
                    flightHead.localPosition = Vector3.up * burstHeight;
                    StopEmission(flightParticles);
                    Play(burstParticles);
                }
                if (iceLight)
                {
                    iceLight.transform.position = flightHead.position;
                    iceLight.intensity = HasBurst ? 8f * Mathf.Exp(-7f * (SequenceTime - flightDuration)) : 2f;
                    iceLight.enabled = iceLight.intensity > 0.02f;
                }
                if (SequenceTime >= flightDuration + FadeDuration)
                {
                    IsRunning = false;
                    if (iceLight) iceLight.enabled = false;
                    waitTime = repeat ? Mathf.Max(0.1f, repeatInterval - SequenceTime) : float.PositiveInfinity;
                }
            }
        }

        [ContextMenu("Stop Ice Firework")]
        public void StopFirework()
        {
            Clear(launchParticles); Clear(flightParticles); Clear(burstParticles);
            IsRunning = false; HasBurst = false; SequenceTime = 0f;
            waitTime = float.PositiveInfinity;
            if (flightHead) flightHead.localPosition = Vector3.zero;
            if (iceLight) iceLight.enabled = false;
        }
        void OnDisable() { StopFirework(); }
        static void Play(ParticleSystem[] group) { if (group != null) foreach (var ps in group) if (ps) ps.Play(false); }
        static void Clear(ParticleSystem[] group) { if (group != null) foreach (var ps in group) if (ps) ps.Stop(false, ParticleSystemStopBehavior.StopEmittingAndClear); }
        static void StopEmission(ParticleSystem[] group) { if (group != null) foreach (var ps in group) if (ps) ps.Stop(false, ParticleSystemStopBehavior.StopEmitting); }
        static void Simulate(ParticleSystem[] group, float dt) { if (group != null) foreach (var ps in group) if (ps) ps.Simulate(dt, false, false, false); }
        void OnDrawGizmosSelected()
        {
            Gizmos.color = new Color(0.2f, 0.8f, 1f, 0.7f);
            var apex = transform.TransformPoint(Vector3.up * burstHeight);
            Gizmos.DrawLine(transform.position, apex);
            Gizmos.DrawWireSphere(apex, 4f);
        }
    }
}
