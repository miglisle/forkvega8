// ForkVega8.exe: abre o ForkVega8.ps1 que fica na mesma pasta, sem janela de console.
// Compilar: launcher\build.ps1 (usa o csc.exe que ja vem no Windows).
using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

[assembly: System.Reflection.AssemblyTitle("Fork Vega 8")]
[assembly: System.Reflection.AssemblyProduct("Fork Vega 8")]
[assembly: System.Reflection.AssemblyVersion("1.0.0.0")]

static class Launcher
{
    [STAThread]
    static int Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "ForkVega8.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show("Nao achei o ForkVega8.ps1 ao lado do ForkVega8.exe.\nExtraia o zip inteiro numa pasta e abra de la.",
                "Fork Vega 8", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        var psi = new ProcessStartInfo
        {
            FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
            Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + script + "\"",
            WorkingDirectory = dir,
            UseShellExecute = false,
            CreateNoWindow = true
        };
        try { Process.Start(psi); }
        catch (Exception e)
        {
            MessageBox.Show("Nao consegui abrir o PowerShell: " + e.Message, "Fork Vega 8", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        return 0;
    }
}
