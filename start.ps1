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

    public static void SetLightTitleBar(IntPtr hwnd) {
        int DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
        int useDark = 0;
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

function New-RoundIcon {
    param([string]$Type, [int]$Size = 64)
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $pad = 2
    $w = $Size - 4
    $h = $Size - 4
    $rect = [System.Drawing.Rectangle]::new($pad, $pad, $w, $h)

    if ($Type -eq "Dark") {
        $c1 = [System.Drawing.Color]::FromArgb(30, 30, 38)
        $c2 = [System.Drawing.Color]::FromArgb(55, 55, 70)
    } else {
        $c1 = [System.Drawing.Color]::FromArgb(250, 200, 60)
        $c2 = [System.Drawing.Color]::FromArgb(255, 140, 40)
    }
    $bgBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rect, $c1, $c2, [System.Drawing.Drawing2D.LinearGradientMode]::ForwardDiagonal)
    $g.FillEllipse($bgBrush, $rect.X, $rect.Y, $rect.Width, $rect.Height)

    if ($Type -eq "Dark") {
        $moonBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(235, 235, 255))
        $g.FillEllipse($moonBrush, 16, 14, 34, 34)
        $cutBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(35, 35, 48))
        $g.FillEllipse($cutBrush, 24, 10, 30, 30)
    } else {
        $sunBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 250, 220))
        $g.FillEllipse($sunBrush, 20, 20, 24, 24)
        $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 250, 220), 3)
        for ($i = 0; $i -lt 8; $i++) {
            $ang = $i * [Math]::PI / 4
            $x1 = 32 + [Math]::Cos($ang) * 16
            $y1 = 32 + [Math]::Sin($ang) * 16
            $x2 = 32 + [Math]::Cos($ang) * 22
            $y2 = 32 + [Math]::Sin($ang) * 22
            $g.DrawLine($pen, [float]$x1, [float]$y1, [float]$x2, [float]$y2)
        }
    }

    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

$script:IsDark = $true
$script:AnimTimer = $null
$script:TargetOpacity = 1.0
$script:CloseAction = "close"

function Start-WindowFade {
    param([double]$Target)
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

$iconDark = New-RoundIcon -Type "Dark" -Size 64
$iconLight = New-RoundIcon -Type "Light" -Size 64

$form = New-Object System.Windows.Forms.Form
$form.Text = "MyTool"
$form.Size = New-Object System.Drawing.Size(700, 450)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$form.ForeColor = [System.Drawing.Color]::White
$form.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.Icon = $iconDark
$form.ShowInTaskbar = $true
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

$theme = New-Object System.Windows.Forms.Button
$theme.Size = New-Object System.Drawing.Size(34, 34)
$theme.Location = New-Object System.Drawing.Point(580, 10)
$theme.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$theme.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
$theme.FlatStyle = "Flat"
$theme.FlatAppearance.BorderSize = 0
$theme.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$theme.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$theme.TabStop = $false
$theme.Image = $iconDark.ToBitmap()
$theme.ImageAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$theme.Add_MouseEnter({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(68, 68, 74)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$theme.Add_MouseLeave({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(45, 45, 48)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(240, 240, 245)) } })
$theme.Add_MouseDown({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(58, 58, 63)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(215, 215, 225)) } })
$theme.Add_MouseUp({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(68, 68, 74)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$theme.Add_Click({
    $script:IsDark = -not $script:IsDark
    if ($script:IsDark) {
        $form.Icon = $iconDark
        $theme.Image = $iconDark.ToBitmap()
        [Win32_FF]::SetDarkTitleBar($form.Handle)
    } else {
        $form.Icon = $iconLight
        $theme.Image = $iconLight.ToBitmap()
        [Win32_FF]::SetLightTitleBar($form.Handle)
    }
    Set-Theme
})
$form.Controls.Add($theme)
$theme.BringToFront()

$min = New-Object System.Windows.Forms.Button
$min.Text = "—"
$min.Size = New-Object System.Drawing.Size(34, 34)
$min.Location = New-Object System.Drawing.Point(618, 10)
$min.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
$min.FlatStyle = "Flat"
$min.FlatAppearance.BorderSize = 0
$min.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.TabStop = $false
$min.Add_MouseEnter({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(68, 68, 74)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$min.Add_MouseLeave({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(45, 45, 48)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(240, 240, 245)) } })
$min.Add_MouseDown({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(58, 58, 63)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(215, 215, 225)) } })
$min.Add_MouseUp({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(68, 68, 74)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$min.Add_Click({
    $script:CloseAction = "min"
    Start-WindowFade 0.0
})
$form.Controls.Add($min)
$min.BringToFront()

$close = New-Object System.Windows.Forms.Button
$close.Text = "✕"
$close.Size = New-Object System.Drawing.Size(34, 34)
$close.Location = New-Object System.Drawing.Point(656, 10)
$close.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
$close.FlatStyle = "Flat"
$close.FlatAppearance.BorderSize = 0
$close.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.TabStop = $false
$close.Add_MouseEnter({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(160, 45, 45)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(220, 60, 60)) } })
$close.Add_MouseLeave({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(45, 45, 48)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(240, 240, 245)) } })
$close.Add_MouseDown({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(130, 35, 35)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(180, 45, 45)) } })
$close.Add_MouseUp({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(160, 45, 45)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(220, 60, 60)) } })
$close.Add_Click({
    $script:CloseAction = "close"
    Start-WindowFade 0.0
})
$form.Controls.Add($close)
$close.BringToFront()

function Set-Theme {
    $hwnd = $form.Handle
    if ($script:IsDark) {
        $form.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
        $form.ForeColor = [System.Drawing.Color]::White
        $title.ForeColor = [System.Drawing.Color]::White
        $status.ForeColor = [System.Drawing.Color]::LightGray
        $btn.BackColor = [System.Drawing.Color]::FromArgb(60, 60, 65)
        $btn.ForeColor = [System.Drawing.Color]::White
        $min.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
        $min.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
        $close.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
        $close.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
        $theme.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
        $theme.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 175)
        [Win32_FF]::SetDarkTitleBar($hwnd)
    } else {
        $form.BackColor = [System.Drawing.Color]::FromArgb(240, 240, 245)
        $form.ForeColor = [System.Drawing.Color]::FromArgb(30, 30, 35)
        $title.ForeColor = [System.Drawing.Color]::FromArgb(30, 30, 35)
        $status.ForeColor = [System.Drawing.Color]::FromArgb(90, 90, 95)
        $btn.BackColor = [System.Drawing.Color]::FromArgb(220, 220, 228)
        $btn.ForeColor = [System.Drawing.Color]::FromArgb(30, 30, 35)
        $min.BackColor = [System.Drawing.Color]::FromArgb(240, 240, 245)
        $min.ForeColor = [System.Drawing.Color]::FromArgb(80, 80, 85)
        $close.BackColor = [System.Drawing.Color]::FromArgb(240, 240, 245)
        $close.ForeColor = [System.Drawing.Color]::FromArgb(80, 80, 85)
        $theme.BackColor = [System.Drawing.Color]::FromArgb(240, 240, 245)
        $theme.ForeColor = [System.Drawing.Color]::FromArgb(80, 80, 85)
        [Win32_FF]::SetLightTitleBar($hwnd)
    }
    $min.FlatAppearance.MouseOverBackColor = $min.BackColor
    $min.FlatAppearance.MouseDownBackColor = $min.BackColor
    $close.FlatAppearance.MouseOverBackColor = $close.BackColor
    $close.FlatAppearance.MouseDownBackColor = $close.BackColor
    $theme.FlatAppearance.MouseOverBackColor = $theme.BackColor
    $theme.FlatAppearance.MouseDownBackColor = $theme.BackColor
}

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
    [Win32_FF]::SetDarkTitleBar($form.Handle)
    [Win32_FF]::SetRoundedCorners($form.Handle)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $radius = 20
    $rw = $form.Width - 1
    $rh = $form.Height - 1
    $rect = [System.Drawing.Rectangle]::new(0, 0, $rw, $rh)
    $path.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $path.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $path.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $path.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $path.CloseFigure()
    $form.Region = New-Object System.Drawing.Region($path)
    Set-Theme
    Start-WindowFade 1.0
})

$form.Add_Resize({
    if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) {
        $form.Opacity = 1
    }
})

[void]$form.ShowDialog()
