Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ([System.Management.Automation.PSTypeName]'Win32_FF').Type) {
    $code = @"
using System;
using System.Runtime.InteropServices;

public class Win32_FF {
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
}
"@
    Add-Type -TypeDefinition $code
}

$script:Animating = $false
$script:TargetOpacity = 1.0
$script:TargetY = 0
$script:AnimTimer = $null

function Start-WindowFade {
    param([double]$Target, [string]$Action = "none")
    $script:TargetOpacity = $Target
    if ($script:AnimTimer) { $script:AnimTimer.Stop() }
    $script:AnimTimer = New-Object System.Windows.Forms.Timer
    $script:AnimTimer.Interval = 15
    $script:AnimTimer.Add_Tick({
        $diff = $script:TargetOpacity - $form.Opacity
        if ([Math]::Abs($diff) -lt 0.08) {
            $form.Opacity = $script:TargetOpacity
            $script:AnimTimer.Stop()
            $script:AnimTimer.Dispose()
            $script:AnimTimer = $null
            if ($script:TargetOpacity -le 0.01) {
                if ($script:CloseAction -eq "min") {
                    $form.WindowState = [System.Windows.Forms.FormWindowState]::Minimized
                } else {
                    $form.Close()
                }
            }
        } else {
            $form.Opacity += ($diff * 0.28)
        }
    })
    $script:AnimTimer.Start()
}

function Start-ButtonAnim {
    param($ctrl, [System.Drawing.Color]$TargetColor)
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 12
    $timer.Add_Tick({
        $c = $ctrl.BackColor
        $dr = [Math]::Round(($TargetColor.R - $c.R) * 0.35)
        $dg = [Math]::Round(($TargetColor.G - $c.G) * 0.35)
        $db = [Math]::Round(($TargetColor.B - $c.B) * 0.35)
        if ([Math]::Abs($TargetColor.R - $c.R) -lt 2 -and [Math]::Abs($TargetColor.G - $c.G) -lt 2 -and [Math]::Abs($TargetColor.B - $c.B) -lt 2) {
            $ctrl.BackColor = $TargetColor
            $timer.Stop()
            $timer.Dispose()
        } else {
            $ctrl.BackColor = [System.Drawing.Color]::FromArgb($c.R + $dr, $c.G + $dg, $c.B + $db)
        }
    }.GetNewClosure())
    $timer.Start()
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "MyTool"
$form.Size = New-Object System.Drawing.Size(700, 450)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$form.ForeColor = [System.Drawing.Color]::White
$form.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.Opacity = 0

$title = New-Object System.Windows.Forms.Label
$title.Text = "MyTool"
$title.Font = New-Object System.Drawing.Font("Segoe UI", 16, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = [System.Drawing.Color]::White
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(20, 15)
$title.BackColor = [System.Drawing.Color]::Transparent
$form.Controls.Add($title)

$status = New-Object System.Windows.Forms.Label
$status.Text = "Ready."
$status.ForeColor = [System.Drawing.Color]::LightGray
$status.AutoSize = $true
$status.Location = New-Object System.Drawing.Point(20, 60)
$status.BackColor = [System.Drawing.Color]::Transparent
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
$min.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
$min.FlatStyle = "Flat"
$min.FlatAppearance.BorderSize = 0
$min.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.TabStop = $false
$min.Add_MouseEnter({ Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(68, 68, 74)) })
$min.Add_MouseLeave({ Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(45, 45, 48)) })
$min.Add_MouseDown({ Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(58, 58, 63)) })
$min.Add_MouseUp({ Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(68, 68, 74)) })
$min.Add_Click({
    $script:CloseAction = "min"
    Start-WindowFade 0.0 "min"
})
$form.Controls.Add($min)
$min.BringToFront()

$close = New-Object System.Windows.Forms.Button
$close.Text = "✕"
$close.Size = New-Object System.Drawing.Size(30, 30)
$close.Location = New-Object System.Drawing.Point(660, 12)
$close.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
$close.FlatStyle = "Flat"
$close.FlatAppearance.BorderSize = 0
$close.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.TabStop = $false
$close.Add_MouseEnter({ Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(160, 45, 45)) })
$close.Add_MouseLeave({ Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(45, 45, 48)) })
$close.Add_MouseDown({ Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(130, 35, 35)) })
$close.Add_MouseUp({ Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(160, 45, 45)) })
$close.Add_Click({
    $script:CloseAction = "close"
    Start-WindowFade 0.0 "close"
})
$form.Controls.Add($close)
$close.BringToFront()

$drag = {
    param($sender, $e)
    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        [Win32_FF]::ReleaseCapture()
        [Win32_FF]::SendMessage($form.Handle, 0xA1, 0x2, 0)
    }
}

$form.Add_MouseDown($drag)
$title.Add_MouseDown($drag)
$status.Add_MouseDown($drag)

$form.Add_Shown({
    $hwnd = $form.Handle
    [Win32_FF]::SetDarkTitleBar($hwnd)
    [Win32_FF]::SetRoundedCorners($hwnd)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $radius = 20
    $rect = New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)
    $path.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $path.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $path.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $path.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $path.CloseFigure()
    $form.Region = New-Object System.Drawing.Region($path)
    Start-WindowFade 1.0
})

$form.Add_Resize({
    if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) {
        $form.Opacity = 1
    }
})

[void]$form.ShowDialog()
