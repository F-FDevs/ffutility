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
        int attr = 20;
        int val = 1;
        DwmSetWindowAttribute(hwnd, attr, ref val, sizeof(int));
    }

    public static void SetLightTitleBar(IntPtr hwnd) {
        int attr = 20;
        int val = 0;
        DwmSetWindowAttribute(hwnd, attr, ref val, sizeof(int));
    }

    public static void SetRoundedCorners(IntPtr hwnd) {
        int attr = 33;
        int val = 2;
        DwmSetWindowAttribute(hwnd, attr, ref val, sizeof(int));
    }
}
"@
    Add-Type -TypeDefinition $code
}

function New-MonochromeIcon {
    param([string]$Type, [int]$Size = 48)
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $fg = [System.Drawing.Color]::FromArgb(220, 220, 225)
    if ($Type -eq "Sun") {
        $fg = [System.Drawing.Color]::FromArgb(80, 80, 90)
    }

    if ($Type -eq "Moon") {
        $brush = New-Object System.Drawing.SolidBrush($fg)
        $g.FillEllipse($brush, 12, 10, 24, 24)
        $cut = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(45, 45, 48))
        $g.FillEllipse($cut, 18, 8, 20, 20)
    } else {
        $brush = New-Object System.Drawing.SolidBrush($fg)
        $g.FillEllipse($brush, 16, 16, 16, 16)
        $pen = New-Object System.Drawing.Pen($fg, 2)
        for ($i = 0; $i -lt 8; $i++) {
            $ang = $i * [Math]::PI / 4
            $x1 = 24 + [Math]::Cos($ang) * 12
            $y1 = 24 + [Math]::Sin($ang) * 12
            $x2 = 24 + [Math]::Cos($ang) * 16
            $y2 = 24 + [Math]::Sin($ang) * 16
            $g.DrawLine($pen, [float]$x1, [float]$y1, [float]$x2, [float]$y2)
        }
    }

    $g.Dispose()
    $hIcon = $bmp.GetHicon()
    $icon = [System.Drawing.Icon]::FromHandle($hIcon)
    return $icon
}

function New-AppIcon {
    param([string]$Type, [int]$Size = 48)
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(60, 60, 68))
    $g.FillEllipse($bg, 4, 4, 40, 40)

    $fg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, 230, 235))
    $font = New-Object System.Drawing.Font("Segoe UI", 20, [System.Drawing.FontStyle]::Bold)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString("F", $font, $fg, [System.Drawing.RectangleF]::new(0, 0, 48, 48), $sf)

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

$iconDark = New-MonochromeIcon -Type "Moon" -Size 48
$iconLight = New-MonochromeIcon -Type "Sun" -Size 48
$appIcon = New-AppIcon -Type "Dark" -Size 48

$form = New-Object System.Windows.Forms.Form
$form.Text = "MyTool"
$form.Size = New-Object System.Drawing.Size(560, 360)
$form.StartPosition = "CenterScreen"
$form.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$form.ForeColor = [System.Drawing.Color]::White
$form.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.Icon = $appIcon
$form.ShowInTaskbar = $true
$form.Opacity = 0

$title = New-Object System.Windows.Forms.Label
$title.Text = "MyTool"
$title.Font = New-Object System.Drawing.Font("Segoe UI", 15, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = [System.Drawing.Color]::White
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(18, 14)
$title.BackColor = [System.Drawing.Color]::Transparent
$form.Controls.Add($title)

$status = New-Object System.Windows.Forms.Label
$status.Text = "Ready."
$status.ForeColor = [System.Drawing.Color]::FromArgb(150, 150, 155)
$status.AutoSize = $true
$status.Location = New-Object System.Drawing.Point(18, 52)
$status.BackColor = [System.Drawing.Color]::Transparent
$form.Controls.Add($status)

$btn = New-Object System.Windows.Forms.Button
$btn.Text = "Run Something"
$btn.Size = New-Object System.Drawing.Size(150, 34)
$btn.Location = New-Object System.Drawing.Point(18, 88)
$btn.BackColor = [System.Drawing.Color]::FromArgb(58, 58, 64)
$btn.ForeColor = [System.Drawing.Color]::FromArgb(230, 230, 235)
$btn.FlatStyle = "Flat"
$btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(80, 80, 88)
$btn.FlatAppearance.BorderSize = 1
$btn.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(58, 58, 64)
$btn.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(58, 58, 64)
$btn.TabStop = $false
$btn.Add_MouseEnter({ if ($script:IsDark) { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(68, 68, 75)) } else { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(232, 232, 238)) } })
$btn.Add_MouseLeave({ if ($script:IsDark) { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(58, 58, 64)) } else { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(220, 220, 228)) } })
$btn.Add_MouseDown({ if ($script:IsDark) { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(52, 52, 58)) } else { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(210, 210, 218)) } })
$btn.Add_MouseUp({ if ($script:IsDark) { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(68, 68, 75)) } else { Start-ButtonAnim $btn ([System.Drawing.Color]::FromArgb(232, 232, 238)) } })
$btn.Add_Click({
    $status.Text = "Running..."
    $form.Refresh()
    Start-Sleep -Seconds 1
    $status.Text = "Done at $(Get-Date -Format 'HH:mm:ss')"
})
$form.Controls.Add($btn)

$theme = New-Object System.Windows.Forms.Button
$theme.Size = New-Object System.Drawing.Size(30, 30)
$theme.Location = New-Object System.Drawing.Point(462, 10)
$theme.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$theme.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
$theme.FlatStyle = "Flat"
$theme.FlatAppearance.BorderSize = 0
$theme.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$theme.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$theme.TabStop = $false
$theme.Image = $iconDark.ToBitmap()
$theme.ImageAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$theme.Add_MouseEnter({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(58, 58, 64)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$theme.Add_MouseLeave({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(45, 45, 48)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(240, 240, 245)) } })
$theme.Add_MouseDown({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(52, 52, 58)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(215, 215, 225)) } })
$theme.Add_MouseUp({ if ($script:IsDark) { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(58, 58, 64)) } else { Start-ButtonAnim $theme ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$theme.Add_Click({
    $script:IsDark = -not $script:IsDark
    if ($script:IsDark) {
        $theme.Image = $iconDark.ToBitmap()
        [Win32_FF]::SetDarkTitleBar($form.Handle)
    } else {
        $theme.Image = $iconLight.ToBitmap()
        [Win32_FF]::SetLightTitleBar($form.Handle)
    }
    Set-Theme
})
$form.Controls.Add($theme)
$theme.BringToFront()

$min = New-Object System.Windows.Forms.Button
$min.Text = "—"
$min.Size = New-Object System.Drawing.Size(30, 30)
$min.Location = New-Object System.Drawing.Point(494, 10)
$min.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
$min.FlatStyle = "Flat"
$min.FlatAppearance.BorderSize = 0
$min.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.TabStop = $false
$min.Add_MouseEnter({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(58, 58, 64)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$min.Add_MouseLeave({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(45, 45, 48)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(240, 240, 245)) } })
$min.Add_MouseDown({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(52, 52, 58)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(215, 215, 225)) } })
$min.Add_MouseUp({ if ($script:IsDark) { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(58, 58, 64)) } else { Start-ButtonAnim $min ([System.Drawing.Color]::FromArgb(225, 225, 233)) } })
$min.Add_Click({
    $script:CloseAction = "min"
    Start-WindowFade 0.0
})
$form.Controls.Add($min)
$min.BringToFront()

$close = New-Object System.Windows.Forms.Button
$close.Text = "✕"
$close.Size = New-Object System.Drawing.Size(30, 30)
$close.Location = New-Object System.Drawing.Point(526, 10)
$close.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
$close.FlatStyle = "Flat"
$close.FlatAppearance.BorderSize = 0
$close.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.TabStop = $false
$close.Add_MouseEnter({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(96, 46, 46)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(235, 190, 190)) } })
$close.Add_MouseLeave({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(45, 45, 48)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(240, 240, 245)) } })
$close.Add_MouseDown({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(80, 38, 38)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(220, 170, 170)) } })
$close.Add_MouseUp({ if ($script:IsDark) { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(96, 46, 46)) } else { Start-ButtonAnim $close ([System.Drawing.Color]::FromArgb(235, 190, 190)) } })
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
        $status.ForeColor = [System.Drawing.Color]::FromArgb(150, 150, 155)
        $btn.BackColor = [System.Drawing.Color]::FromArgb(58, 58, 64)
        $btn.ForeColor = [System.Drawing.Color]::FromArgb(230, 230, 235)
        $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(80, 80, 88)
        $min.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
        $min.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
        $close.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
        $close.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
        $theme.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
        $theme.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
        [Win32_FF]::SetDarkTitleBar($hwnd)
    } else {
        $form.BackColor = [System.Drawing.Color]::FromArgb(240, 240, 245)
        $form.ForeColor = [System.Drawing.Color]::FromArgb(30, 30, 35)
        $title.ForeColor = [System.Drawing.Color]::FromArgb(30, 30, 35)
        $status.ForeColor = [System.Drawing.Color]::FromArgb(90, 90, 95)
        $btn.BackColor = [System.Drawing.Color]::FromArgb(220, 220, 228)
        $btn.ForeColor = [System.Drawing.Color]::FromArgb(30, 30, 35)
        $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(190, 190, 200)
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
    $radius = 16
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
