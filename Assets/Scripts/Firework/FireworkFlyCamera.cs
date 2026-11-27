using UnityEngine;
#if ENABLE_INPUT_SYSTEM
using UnityEngine.InputSystem;
#endif

namespace Firework
{
    [DisallowMultipleComponent, RequireComponent(typeof(Camera))]
    public sealed class FireworkFlyCamera : MonoBehaviour
    {
        [Header("Navigation")]
        [Min(0.1f)] public float moveSpeed = 6f;
        [Min(1f)] public float fastMultiplier = 3f;
        [Range(0.02f, 0.5f)] public float lookSensitivity = 0.1f;
        public Camera overviewCamera;
        public bool showHelp = true;

        [Header("Scene starting view")]
        public bool useStartingView;
        public Vector3 startingPosition;
        public Vector3 startingEulerAngles;
        [Range(20f, 90f)] public float startingFieldOfView = 55f;

        Camera flyCamera;
        Vector3 homePosition;
        Quaternion homeRotation;
        float yaw, pitch;
        bool overview, ownsCursor, waitForRelease;
        GUIStyle helpStyle;

        public bool IsOverview => overview;

        void OnEnable()
        {
            flyCamera = GetComponent<Camera>();
            if (Application.isPlaying && useStartingView)
            {
                ApplyStartingView();
                return;
            }
            homePosition = transform.position;
            homeRotation = transform.rotation;
            SyncAngles();
        }

        public void ApplyStartingView()
        {
            if (!flyCamera) flyCamera = GetComponent<Camera>();
            transform.SetPositionAndRotation(startingPosition, Quaternion.Euler(startingEulerAngles));
            flyCamera.fieldOfView = startingFieldOfView;
            homePosition = transform.position;
            homeRotation = transform.rotation;
            SyncAngles();
        }

        void SyncAngles()
        {
            Vector3 e = transform.eulerAngles;
            yaw = e.y;
            pitch = e.x > 180f ? e.x - 360f : e.x;
        }

        void ReleaseCursor()
        {
            if (!ownsCursor) return;
            Cursor.lockState = CursorLockMode.None;
            Cursor.visible = true;
            ownsCursor = false;
        }

        void OnDisable() { ReleaseCursor(); }
        void OnApplicationFocus(bool focused) { if (!focused) ReleaseCursor(); }
        void OnApplicationPause(bool paused) { if (paused) ReleaseCursor(); }

        public void ResetView()
        {
            if (overview) ToggleOverview();
            transform.SetPositionAndRotation(homePosition, homeRotation);
            SyncAngles();
            ReleaseCursor();
            waitForRelease = true;
        }

        public void ToggleOverview()
        {
            if (!overviewCamera) return;
            overview = !overview;
            flyCamera.enabled = !overview;
            overviewCamera.enabled = overview;
            flyCamera.tag = overview ? "Untagged" : "MainCamera";
            overviewCamera.tag = overview ? "MainCamera" : "Untagged";
            AudioListener a = GetComponent<AudioListener>();
            AudioListener b = overviewCamera.GetComponent<AudioListener>();
            if (a) a.enabled = !overview || !b;
            if (b) b.enabled = overview;
            ReleaseCursor();
        }

        void Update()
        {
            bool right, fast, reset, toggle, hide, escape;
            Vector2 mouseDelta;
            Vector3 movement;
            float wheel;
#if ENABLE_INPUT_SYSTEM
            var keyboard = Keyboard.current;
            var mouse = Mouse.current;
            if (keyboard == null || mouse == null) return;
            right = mouse.rightButton.isPressed;
            fast = keyboard.leftShiftKey.isPressed || keyboard.rightShiftKey.isPressed;
            reset = keyboard.fKey.wasPressedThisFrame;
            toggle = keyboard.f2Key.wasPressedThisFrame;
            hide = keyboard.hKey.wasPressedThisFrame;
            escape = keyboard.escapeKey.wasPressedThisFrame;
            mouseDelta = mouse.delta.ReadValue();
            wheel = mouse.scroll.ReadValue().y / 120f;
            movement = new Vector3(
                (keyboard.dKey.isPressed ? 1f : 0f) - (keyboard.aKey.isPressed ? 1f : 0f),
                (keyboard.eKey.isPressed ? 1f : 0f) - (keyboard.qKey.isPressed ? 1f : 0f),
                (keyboard.wKey.isPressed ? 1f : 0f) - (keyboard.sKey.isPressed ? 1f : 0f));
#else
            right = Input.GetMouseButton(1);
            fast = Input.GetKey(KeyCode.LeftShift) || Input.GetKey(KeyCode.RightShift);
            reset = Input.GetKeyDown(KeyCode.F);
            toggle = Input.GetKeyDown(KeyCode.F2);
            hide = Input.GetKeyDown(KeyCode.H);
            escape = Input.GetKeyDown(KeyCode.Escape);
            mouseDelta = new Vector2(Input.GetAxisRaw("Mouse X"), Input.GetAxisRaw("Mouse Y")) * 12f;
            wheel = Input.mouseScrollDelta.y;
            movement = new Vector3(Input.GetAxisRaw("Horizontal"),
                (Input.GetKey(KeyCode.E) ? 1f : 0f) - (Input.GetKey(KeyCode.Q) ? 1f : 0f),
                Input.GetAxisRaw("Vertical"));
#endif
            if (hide) showHelp = !showHelp;
            if (toggle) ToggleOverview();
            if (reset) { ResetView(); return; }
            if (escape) { ReleaseCursor(); waitForRelease = true; }
            if (!right) { waitForRelease = false; ReleaseCursor(); }
            if (overview || waitForRelease) return;

            if (right)
            {
                if (!ownsCursor)
                {
                    Cursor.lockState = CursorLockMode.Locked;
                    Cursor.visible = false;
                    ownsCursor = true;
                    mouseDelta = Vector2.zero;
                }
                yaw += mouseDelta.x * lookSensitivity;
                pitch = Mathf.Clamp(pitch - mouseDelta.y * lookSensitivity, -85f, 85f);
                transform.rotation = Quaternion.Euler(pitch, yaw, 0f);
                if (Mathf.Abs(wheel) > 0.01f) moveSpeed = Mathf.Clamp(moveSpeed * Mathf.Pow(1.2f, wheel), 0.5f, 40f);
                Vector3 delta = transform.right * movement.x + transform.forward * movement.z + Vector3.up * movement.y;
                transform.position += Vector3.ClampMagnitude(delta, 1f) * moveSpeed * (fast ? fastMultiplier : 1f) * Time.unscaledDeltaTime;
            }
            else if (Mathf.Abs(wheel) > 0.01f)
            {
                transform.position += transform.forward * wheel * 1.5f;
            }
        }

        void OnGUI()
        {
            if (!showHelp) return;
            if (helpStyle == null) helpStyle = new GUIStyle(GUI.skin.label) { fontSize = 14, wordWrap = true };
            helpStyle.normal.textColor = new Color(0.93f, 0.96f, 1f);
            var panel = new Rect(12, Screen.height - 72, Mathf.Min(760, Screen.width - 24), 60);
            Color previous = GUI.color;
            GUI.color = new Color(0.015f, 0.025f, 0.05f, 0.84f);
            GUI.DrawTexture(panel, Texture2D.whiteTexture);
            GUI.color = previous;
            string text = overview
                ? "OVERVIEW  |  F2: return to free camera  |  F: reset view  |  H: hide help"
                : "RMB + WASD: fly   |   Q / E: down / up   |   Shift: fast\nWheel: zoom (RMB + wheel: speed)   |   F: reset   |   F2: overview   |   H: hide";
            GUI.Label(new Rect(panel.x + 12, panel.y + 8, panel.width - 24, panel.height - 12), text, helpStyle);
        }
    }
}
