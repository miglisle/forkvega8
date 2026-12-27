using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

[assembly: System.Reflection.AssemblyTitle("Fork Vega 8 Memory Preview")]
[assembly: System.Reflection.AssemblyProduct("Fork Vega 8")]
[assembly: System.Reflection.AssemblyVersion("2.2.2.0")]

static class Launcher
{
    [STAThread]
    static int Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "app", "ForkVega8.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show("Missing ForkVega8.ps1. Extract the entire ZIP, then launch again.",
                "Fork Vega 8", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        var psi = new ProcessStartInfo
        {
            FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
            Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + script + "\"",
            WorkingDirectory = Path.GetDirectoryName(script),
            UseShellExecute = false,
            CreateNoWindow = true
        };
        try { Process.Start(psi); }
        catch (Exception e)
        {
            MessageBox.Show("Failed to start PowerShell: " + e.Message, "Fork Vega 8", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        return 0;
    }
}