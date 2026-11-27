using UnityEditor;
using UnityEngine;

namespace Firework.EditorTools
{
    [CustomEditor(typeof(FireworkShow))]
    public class FireworkShowEditor : Editor
    {
        static FireworkShow preview;
        static double previousTime;
        public override void OnInspectorGUI()
        {
            DrawDefaultInspector();
            EditorGUILayout.HelpBox("얼음 → 금빛 별 → 분홍 꽃잎 → 보라 고리 순서로 반복합니다. 개별 불꽃에서 폭발 높이와 상승 시간을 조절할 수 있습니다.", MessageType.Info);
            using (new EditorGUILayout.HorizontalScope())
            {
                if (GUILayout.Button("순차 불꽃놀이 미리보기")) StartPreview((FireworkShow)target);
                if (GUILayout.Button("정지 / 초기화")) { StopPreview(); ((FireworkShow)target).StopShow(); }
            }
        }
        [MenuItem("Firework/Preview Sequential Show")]
        public static void PreviewInScene()
        {
            var show = Object.FindFirstObjectByType<FireworkShow>();
            if (show) { Selection.activeGameObject = show.gameObject; StartPreview(show); }
        }
        public static void StartPreview(FireworkShow show)
        {
            IceFireworkEditor.StopPreview(); StopPreview();
            if (EditorUtility.IsPersistent(show)) return;
            show.StartShow();
            if (Application.isPlaying) return;
            preview = show; previousTime = EditorApplication.timeSinceStartup;
            EditorApplication.update += Tick;
            AssemblyReloadEvents.beforeAssemblyReload += StopPreview;
            EditorApplication.playModeStateChanged += OnPlayModeChange;
            UnityEditor.SceneManagement.EditorSceneManager.sceneSaving += OnSceneSaving;
        }
        static void OnSceneSaving(UnityEngine.SceneManagement.Scene scene, string path) { StopPreview(); }
        static void OnPlayModeChange(PlayModeStateChange state) { StopPreview(); }
        static void Tick()
        {
            if (!preview || Application.isPlaying) { StopPreview(); return; }
            double now = EditorApplication.timeSinceStartup;
            preview.Advance(Mathf.Min((float)(now - previousTime), .1f), true);
            previousTime = now;
            SceneView.RepaintAll(); UnityEditorInternal.InternalEditorUtility.RepaintAllViews();
        }
        public static void StopPreview()
        {
            EditorApplication.update -= Tick;
            AssemblyReloadEvents.beforeAssemblyReload -= StopPreview;
            EditorApplication.playModeStateChanged -= OnPlayModeChange;
            UnityEditor.SceneManagement.EditorSceneManager.sceneSaving -= OnSceneSaving;
            if (preview) preview.StopShow(); preview = null;
        }
    }
}
