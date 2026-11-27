using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace Firework.EditorTools
{
    [InitializeOnLoad]
    public static class FireworkEditorCamera
    {
        const string EnabledKey = "Firework.EditCameraControl";
        static SceneView controlledView;
        static FireworkFlyCamera target;
        static bool enabled = true;

        static FireworkEditorCamera()
        {
            enabled = SessionState.GetBool(EnabledKey, true);
            SceneView.duringSceneGui += DrawControl;
            EditorApplication.delayCall += Activate;
            EditorApplication.playModeStateChanged += state =>
            {
                if (state == PlayModeStateChange.EnteredEditMode) EditorApplication.delayCall += Activate;
            };
            EditorSceneManager.sceneOpened += (scene, mode) => EditorApplication.delayCall += Activate;
        }

        [MenuItem("Firework/Control Camera in Scene View")]
        public static void Activate()
        {
            if (EditorApplication.isPlayingOrWillChangePlaymode) return;
            target = Object.FindFirstObjectByType<FireworkFlyCamera>();
            if (!target || !enabled) return;
            controlledView = EditorWindow.GetWindow<SceneView>();
            controlledView.in2DMode = false;
            controlledView.orthographic = false;
            controlledView.sceneLighting = true;
            controlledView.cameraSettings.fieldOfView = target.GetComponent<Camera>().fieldOfView;
            controlledView.AlignViewToObject(target.transform);
            controlledView.Show();
            controlledView.Focus();
            controlledView.Repaint();
        }

        static void SyncCamera(SceneView view)
        {
            if (!enabled || EditorApplication.isPlayingOrWillChangePlaymode || !target || !controlledView) return;
            if (view != controlledView || EditorWindow.focusedWindow != controlledView) return;
            Transform viewTransform = view.camera.transform;
            Transform camera = target.transform;
            if ((viewTransform.position - camera.position).sqrMagnitude < 0.000001f && Quaternion.Angle(viewTransform.rotation, camera.rotation) < 0.005f) return;
            Undo.RecordObject(camera, "Move editing camera");
            camera.SetPositionAndRotation(viewTransform.position, viewTransform.rotation);
            EditorSceneManager.MarkSceneDirty(camera.gameObject.scene);
        }

        static void DrawControl(SceneView view)
        {
            if (EditorApplication.isPlayingOrWillChangePlaymode) return;
            if (!target) target = Object.FindFirstObjectByType<FireworkFlyCamera>();
            if (!target) return;
            // SceneView finalizes its camera during repaint; earlier update callbacks can see an old pose.
            if (Event.current.type == EventType.Repaint) SyncCamera(view);
            Handles.BeginGUI();
            bool next = GUI.Toggle(new Rect(12, 12, 270, 27), enabled, "편집 카메라 이동  |  우클릭 + WASD", "Button");
            Handles.EndGUI();
            if (next == enabled) return;
            enabled = next;
            SessionState.SetBool(EnabledKey, enabled);
            if (enabled) Activate();
        }
    }
}
