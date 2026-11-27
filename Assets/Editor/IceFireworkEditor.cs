using UnityEditor;
using UnityEngine;

namespace Firework.EditorTools
{
    [CustomEditor(typeof(IceFirework))]
    public class IceFireworkEditor : Editor
    {
        static IceFirework preview;
        static double previousTime;
        public override void OnInspectorGUI()
        {
            DrawDefaultInspector();
            EditorGUILayout.Space();
            EditorGUILayout.HelpBox("편집 모드에서도 미리보기 가능. 실행 중에는 Space로 발사합니다.", MessageType.Info);
            using (new EditorGUILayout.HorizontalScope())
            {
                if (GUILayout.Button("얼음 불꽃놀이 미리보기")) StartPreview((IceFirework)target);
                if (GUILayout.Button("정지 / 초기화")) { StopPreview(); ((IceFirework)target).StopFirework(); }
            }
        }
        [MenuItem("Firework/Preview Ice Firework")]
        public static void PreviewInScene()
        {
            var firework = Object.FindFirstObjectByType<IceFirework>();
            if (firework) { Selection.activeGameObject = firework.gameObject; StartPreview(firework); }
        }
        public static void StartPreview(IceFirework firework)
        {
            FireworkShowEditor.StopPreview();
            StopPreview();
            if (EditorUtility.IsPersistent(firework)) return;
            firework.PlayFirework();
            if (Application.isPlaying) return;
            preview = firework;
            previousTime = EditorApplication.timeSinceStartup;
            EditorApplication.update += Tick;
            AssemblyReloadEvents.beforeAssemblyReload += StopPreview;
            EditorApplication.playModeStateChanged += OnPlayModeChange;
        }
        static void OnPlayModeChange(PlayModeStateChange state) { StopPreview(); }
        static void Tick()
        {
            if (!preview || Application.isPlaying) { StopPreview(); return; }
            double now = EditorApplication.timeSinceStartup;
            preview.Advance(Mathf.Min((float)(now - previousTime), 0.1f), true);
            previousTime = now;
            SceneView.RepaintAll();
            UnityEditorInternal.InternalEditorUtility.RepaintAllViews();
            if (!preview.IsRunning) StopPreview();
        }
        public static void StopPreview()
        {
            EditorApplication.update -= Tick;
            AssemblyReloadEvents.beforeAssemblyReload -= StopPreview;
            EditorApplication.playModeStateChanged -= OnPlayModeChange;
            if (preview) preview.StopFirework();
            preview = null;
        }
    }
}
