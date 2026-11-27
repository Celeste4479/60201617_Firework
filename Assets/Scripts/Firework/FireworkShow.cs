using UnityEngine;
#if ENABLE_INPUT_SYSTEM
using UnityEngine.InputSystem;
#endif

namespace Firework
{
    [DefaultExecutionOrder(-100)]
    public sealed class FireworkShow : MonoBehaviour
    {
        [Tooltip("Launches in this order, then repeats from the first entry.")]
        public IceFirework[] sequence;
        [Min(0f)] public float startDelay = .75f;
        [Min(.3f)] public float launchInterval = 2.7f;
        public bool playOnStart = true;
        public bool spaceForNext = true;
        public bool IsRunning { get; private set; }
        public int LaunchCount { get; private set; }
        public int LastLaunchedIndex { get; private set; } = -1;
        public float ShowTime { get; private set; }
        float nextLaunchAt;
        int nextIndex;

        void Awake() { ClaimSequence(); }
        void Start() { if (playOnStart) StartShow(); }
        void Update()
        {
            bool next = false;
#if ENABLE_INPUT_SYSTEM
            next = spaceForNext && Keyboard.current != null && Keyboard.current.spaceKey.wasPressedThisFrame;
#elif ENABLE_LEGACY_INPUT_MANAGER
            next = spaceForNext && Input.GetKeyDown(KeyCode.Space);
#endif
            if (next) RequestNextLaunch();
            Advance(Mathf.Min(Time.deltaTime, .1f), false);
        }
        void ClaimSequence()
        {
            if (sequence == null) return;
            foreach (var firework in sequence) if (firework)
            {
                firework.sequenceControlled = true;
                firework.playOnStart = false;
                firework.repeat = false;
                firework.spaceToLaunch = false;
            }
        }
        public void StartShow()
        {
            StopShow();
            ClaimSequence();
            nextIndex = 0; LaunchCount = 0; LastLaunchedIndex = -1; ShowTime = 0;
            nextLaunchAt = startDelay;
            IsRunning = sequence != null && sequence.Length > 0;
        }
        public void StopShow()
        {
            IsRunning = false;
            if (sequence != null) foreach (var firework in sequence) if (firework) firework.StopFirework();
        }
        public void RequestNextLaunch()
        {
            if (!IsRunning) StartShow();
            nextLaunchAt = ShowTime;
        }
        public void Advance(float deltaTime, bool simulateParticles)
        {
            if (!IsRunning || deltaTime <= 0f) return;
            float remaining = deltaTime;
            while (remaining > .00001f)
            {
                float step = Mathf.Min(remaining, 1f / 60f);
                remaining -= step;
                ShowTime += step;
                foreach (var firework in sequence) if (firework) firework.Advance(step, simulateParticles);
                if (ShowTime >= nextLaunchAt) TryLaunchNext();
            }
        }
        void TryLaunchNext()
        {
            // Do not launch a second rocket while another is still ascending.
            foreach (var firework in sequence) if (firework && firework.IsRunning && !firework.HasBurst) return;
            for (int attempt = 0; attempt < sequence.Length; attempt++)
            {
                var firework = sequence[nextIndex];
                if (!firework || !firework.isActiveAndEnabled) { nextIndex = (nextIndex + 1) % sequence.Length; continue; }
                if (firework.IsRunning) return;
                firework.PlayFirework();
                LastLaunchedIndex = nextIndex;
                LaunchCount++;
                nextIndex = (nextIndex + 1) % sequence.Length;
                nextLaunchAt = ShowTime + Mathf.Max(launchInterval, firework.flightDuration + .3f);
                return;
            }
            nextLaunchAt = ShowTime + launchInterval;
        }
        void OnDisable() { StopShow(); }
    }
}
