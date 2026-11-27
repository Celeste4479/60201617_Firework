using System.IO;
using UnityEditor;
using UnityEngine;

[InitializeOnLoad]
public static class FireworkConnectionBootstrap
{
    static FireworkConnectionBootstrap() { EditorApplication.delayCall += Connect; }

    private static void Connect()
    {
        const string request = "Library/FireworkConnection.request";
        if (!File.Exists(request)) return;
        if (EditorApplication.isCompiling || EditorApplication.isUpdating)
        {
            EditorApplication.delayCall += Connect;
            return;
        }
        try
        {
            if (!MCPForUnity.Editor.Services.Transport.Transports.StdioBridgeHost.IsRunning)
                MCPForUnity.Editor.Services.Transport.Transports.StdioBridgeHost.StartAutoConnect();
            int port = MCPForUnity.Editor.Services.Transport.Transports.StdioBridgeHost.GetCurrentPort();
            File.WriteAllText("Library/FireworkConnection.ready", Application.dataPath + "\n" + port);
            // Keep connection request until setup is complete.
            Debug.Log("Firework scene setup connection ready.");
        }
        catch (System.Exception e) { Debug.LogException(e); }
    }
}
