Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$code = @"
using System;
using System.Runtime.InteropServices;

public class Win32 {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);

    [DllImport("user32.dll")]
    public static extern bool ReleaseCapture();

    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);

    public static void SetDarkTitleBar(IntPtr hwnd) {
        int DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
        int useDark = 1;
        DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, ref useDark, sizeof(int));
    }

    public static void SetRoundedCorners(IntPtr hwnd) {
        int DWMWA_WINDOW_CORNER_PREFERENCE = 33;
        int DWMWCP_ROUND = 2;
        DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, ref DWMWCP_ROUND, sizeof(int));
    }

    public static void DragWindow(IntPtr hwnd) {
        ReleaseCapture();
        SendMessage(hwnd, 0xA1, 0x2, 0);
    }
}
"@
Add-Type -TypeDefinition $code

$form = New-Object System.Windows.Forms.Form
$form.Text = "MyTool"
$form.Size = New-Object System.Drawing.Size(700, 450)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$form.ForeColor = [System.Drawing.Color]::White
$form.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None

$title = New-Object System.Windows.Forms.Label
$title.Text = "MyTool"
$title.Font = New-Object System.Drawing.Font("Segoe UI", 16, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = [System.Drawing.Color]::White
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(20, 15)
$form.Controls.Add($title)

$status = New-Object System.Windows.Forms.Label
$status.Text = "Ready."
$status.ForeColor = [System.Drawing.Color]::LightGray
$status.AutoSize = $true
$status.Location = New-Object System.Drawing.Point(20, 60)
$form.Controls.Add($status)

$btn = New-Object System.Windows.Forms.Button
$btn.Text = "Run Something"
$btn.Size = New-Object System.Drawing.Size(160, 35)
$btn.Location = New-Object System.Drawing.Point(20, 100)
$btn.BackColor = [System.Drawing.Color]::FromArgb(60, 60, 65)
$btn.ForeColor = [System.Drawing.Color]::White
$btn.FlatStyle = "Flat"
$btn.Add_Click({
    $status.Text = "Running..."
    $form.Refresh()
    Start-Sleep -Seconds 1
    $status.Text = "Done at $(Get-Date -Format 'HH:mm:ss')"
})
$form.Controls.Add($btn)

$min = New-Object System.Windows.Forms.Button
$min.Text = "—"
$min.Size = New-Object System.Drawing.Size(30, 30)
$min.Location = New-Object System.Drawing.Point(625, 12)
$min.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.ForeColor = [System.Drawing.Color]::LightGray
$min.FlatStyle = "Flat"
$min.FlatAppearance.BorderSize = 0
$min.Add_Click({ $form.WindowState = [System.Windows.Forms.FormWindowState]::Minimized })
$form.Controls.Add($min)
$min.BringToFront()

$close = New-Object System.Windows.Forms.Button
$close.Text = "✕"
$close.Size = New-Object System.Drawing.Size(30, 30)
$close.Location = New-Object System.Drawing.Point(660, 12)
$close.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.ForeColor = [System.Drawing.Color]::LightGray
$close.FlatStyle = "Flat"
$close.FlatAppearance.BorderSize = 0
$close.Add_Click({ $form.Close() })
$form.Controls.Add($close)
$close.BringToFront()

$drag = {
    param($sender, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        [Win32]::ReleaseCapture()
        [Win32]::SendMessage($form.Handle, 0xA1, 0x2, 0)
    }
}

$form.Add_MouseDown($drag)
$title.Add_MouseDown($drag)
$status.Add_MouseDown($drag)

$form.Add_Shown({
    $hwnd = $form.Handle
    [Win32]::SetDarkTitleBar($hwnd)
    [Win32]::SetRoundedCorners($hwnd)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $radius = 20
    $rect = New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)
    $path.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $path.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $path.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $path.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $path.CloseFigure()
    $form.Region = New-Object System.Drawing.Region($path)
})

[void]$form.ShowDialog()
