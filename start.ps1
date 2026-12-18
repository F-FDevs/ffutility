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

    public static void SetRoundedCorners(IntPtr hwnd) {
        int attr = 33;
        int val = 2;
        DwmSetWindowAttribute(hwnd, attr, ref val, sizeof(int));
    }
}
"@
    Add-Type -TypeDefinition $code
}

function New-AppIcon {
    param([int]$Size = 48)
    $bmp = [System.Drawing.Bitmap]::new($Size, $Size)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    $bg = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(60, 60, 68))
    $g.FillEllipse($bg, 4, 4, 40, 40)

    $fg = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(230, 230, 235))
    $font = [System.Drawing.Font]::new("Segoe UI", 20, [System.Drawing.FontStyle]::Bold)
    $sf = [System.Drawing.StringFormat]::new()
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString("F", $font, $fg, [System.Drawing.RectangleF]::new(0, 0, 48, 48), $sf)

    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

function Get-SysInfo {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $os = Get-CimInstance Win32_OperatingSystem -Property Caption, Version, BuildNumber, LastBootUpTime
    $cs = Get-CimInstance Win32_ComputerSystem -Property Name, UserName
    $cpu = Get-CimInstance Win32_Processor -Property Name, NumberOfCores, NumberOfLogicalProcessors | Select-Object -First 1
    $gpu = Get-CimInstance Win32_VideoController -Property Name | Select-Object -First 1
    $bb = Get-CimInstance Win32_BaseBoard -Property Manufacturer, Product | Select-Object -First 1

    $up = (Get-Date) - $os.LastBootUpTime
    $uptime = "{0}d {1}h {2}m" -f $up.Days, $up.Hours, $up.Minutes
    $ver = "{0}, build {1}" -f $os.Version, $os.BuildNumber
    $cpuName = ($cpu.Name -replace '\s+', ' ').Trim()
    $cpuText = "{0} ({1}C/{2}T)" -f $cpuName, $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors
    $boardText = "{0} {1}" -f $bb.Manufacturer, $bb.Product

    $tpm = Get-CimInstance -Namespace "root\cimv2\security\microsofttpm" -ClassName Win32_Tpm -ErrorAction SilentlyContinue
    $tpmText = if ($tpm) { "TPM " + $tpm.SpecVersion } else { "No TPM" }
    $secText = "Legacy BIOS, $tpmText"

    try {
        $lic = Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'" -ErrorAction Stop | Select-Object -First 1
        $act = if ($lic -and $lic.LicenseStatus -eq 1) { "Activated" } else { "Not Activated" }
    } catch {
        $act = "Unknown"
    }

    $sw.Stop()

    [PSCustomObject]@{
        OS         = $os.Caption
        Version    = $ver
        CPU        = $cpuText
        GPU        = $gpu.Name
        Board      = $boardText
        Computer   = "$($cs.Name)\$($cs.UserName.Split('\')[-1])"
        Uptime     = $uptime
        Security   = $secText
        Activation = $act
        Elapsed    = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
    }
}

function New-RoundedPath {
    param([System.Drawing.Rectangle]$Rect, [int]$Radius)
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $d = $Radius * 2
    $path.AddArc($Rect.X, $Rect.Y, $d, $d, 180, 90)
    $path.AddArc($Rect.Right - $d, $Rect.Y, $d, $d, 270, 90)
    $path.AddArc($Rect.Right - $d, $Rect.Bottom - $d, $d, $d, 0, 90)
    $path.AddArc($Rect.X, $Rect.Bottom - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

$script:AnimTimer = $null
$script:TargetOpacity = 1.0
$script:CloseAction = "close"
$script:SettleTimer = $null

function Start-WindowFade {
    param([double]$Target)
    $script:TargetOpacity = $Target
    if ($script:AnimTimer) {
        $script:AnimTimer.Stop()
        $script:AnimTimer.Dispose()
        $script:AnimTimer = $null
    }
    $script:AnimTimer = [System.Windows.Forms.Timer]::new()
    $script:AnimTimer.Interval = 15
    $script:AnimTimer.Add_Tick({
        if (-not $script:AnimTimer) { return }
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

function Set-RoundedRegion {
    $radius = 16
    $rw = $form.Width - 1
    $rh = $form.Height - 1
    $rect = [System.Drawing.Rectangle]::new(0, 0, $rw, $rh)
    $form.Region = [System.Drawing.Region]::new((New-RoundedPath -Rect $rect -Radius $radius))
}

$appIcon = New-AppIcon -Size 48

$form = [System.Windows.Forms.Form]::new()
$form.Text = "MyTool"
$form.Size = [System.Drawing.Size]::new(920, 620)
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$form.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$form.ForeColor = [System.Drawing.Color]::White
$form.Font = [System.Drawing.Font]::new("Segoe UI", 10)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.Icon = $appIcon
$form.ShowInTaskbar = $true
$form.Opacity = 0

$title = [System.Windows.Forms.Label]::new()
$title.Text = "MyTool"
$title.Font = [System.Drawing.Font]::new("Segoe UI", 15, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = [System.Drawing.Color]::White
$title.AutoSize = $true
$title.Location = [System.Drawing.Point]::new(18, 14)
$title.BackColor = [System.Drawing.Color]::Transparent
$form.Controls.Add($title)

$status = [System.Windows.Forms.Label]::new()
$status.Text = "Ready."
$status.ForeColor = [System.Drawing.Color]::FromArgb(150, 150, 155)
$status.AutoSize = $true
$status.Location = [System.Drawing.Point]::new(18, 52)
$status.BackColor = [System.Drawing.Color]::Transparent
$form.Controls.Add($status)

$btn = [System.Windows.Forms.Button]::new()
$btn.Text = "Run Something"
$btn.Size = [System.Drawing.Size]::new(150, 34)
$btn.Location = [System.Drawing.Point]::new(18, 88)
$btn.BackColor = [System.Drawing.Color]::FromArgb(58, 58, 64)
$btn.ForeColor = [System.Drawing.Color]::FromArgb(230, 230, 235)
$btn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(80, 80, 88)
$btn.FlatAppearance.BorderSize = 1
$btn.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(58, 58, 64)
$btn.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(58, 58, 64)
$btn.TabStop = $false
$btn.Add_Click({
    $status.Text = "Running..."
    $form.Refresh()
    Start-Sleep -Seconds 1
    $status.Text = "Done at $(Get-Date -Format 'HH:mm:ss')"
})
$form.Controls.Add($btn)

$min = [System.Windows.Forms.Button]::new()
$min.Text = "—"
$min.Size = [System.Drawing.Size]::new(30, 30)
$min.Location = [System.Drawing.Point]::new(854, 10)
$min.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
$min.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$min.FlatAppearance.BorderSize = 0
$min.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$min.TabStop = $false
$min.Add_Click({
    $script:CloseAction = "min"
    Start-WindowFade 0.0
})
$form.Controls.Add($min)
$min.BringToFront()

$close = [System.Windows.Forms.Button]::new()
$close.Text = "✕"
$close.Size = [System.Drawing.Size]::new(30, 30)
$close.Location = [System.Drawing.Point]::new(886, 10)
$close.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.ForeColor = [System.Drawing.Color]::FromArgb(160, 160, 165)
$close.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$close.FlatAppearance.BorderSize = 0
$close.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(45, 45, 48)
$close.TabStop = $false
$close.Add_Click({
    $script:CloseAction = "close"
    Start-WindowFade 0.0
})
$form.Controls.Add($close)
$close.BringToFront()

$info = Get-SysInfo

$card = [System.Windows.Forms.Panel]::new()
$card.Location = [System.Drawing.Point]::new(18, 142)
$card.Size = [System.Drawing.Size]::new(880, 182)
$card.BackColor = [System.Drawing.Color]::FromArgb(38, 38, 43)
$form.Controls.Add($card)

$card.Add_Paint({
    param($s, $e)
    $g = $e.Graphics
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $rect = [System.Drawing.Rectangle]::new(1, 1, $s.Width - 3, $s.Height - 3)
    $path = New-RoundedPath -Rect $rect -Radius 12
    $borderPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(68, 68, 76), 1)
    $g.DrawPath($borderPen, $path)

    $divX = [int]($s.Width / 2)
    $divPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(56, 56, 62), 1)
    $g.DrawLine($divPen, $divX, 46, $divX, $s.Height - 16)

    $dotBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(96, 190, 140))
    $g.FillEllipse($dotBrush, 18, 19, 8, 8)

    $pillRect = [System.Drawing.Rectangle]::new($s.Width - 142, 13, 124, 22)
    $pillPath = New-RoundedPath -Rect $pillRect -Radius 11
    $pillFill = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(52, 52, 58))
    $g.FillPath($pillFill, $pillPath)

    $headerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(58, 58, 64), 1)
    $g.DrawLine($headerPen, 14, 42, $s.Width - 14, 42)

    $divPen.Dispose()
    $borderPen.Dispose()
    $dotBrush.Dispose()
    $pillFill.Dispose()
    $headerPen.Dispose()
    $path.Dispose()
    $pillPath.Dispose()
})

$cardTitle = [System.Windows.Forms.Label]::new()
$cardTitle.Text = "System"
$cardTitle.Font = [System.Drawing.Font]::new("Segoe UI", 10.5, [System.Drawing.FontStyle]::Bold)
$cardTitle.ForeColor = [System.Drawing.Color]::FromArgb(235, 235, 240)
$cardTitle.AutoSize = $true
$cardTitle.Location = [System.Drawing.Point]::new(32, 12)
$cardTitle.BackColor = [System.Drawing.Color]::FromArgb(38, 38, 43)
$card.Controls.Add($cardTitle)

$pillLbl = [System.Windows.Forms.Label]::new()
$pillLbl.Text = "Fetched in $($info.Elapsed) s"
$pillLbl.Font = [System.Drawing.Font]::new("Segoe UI", 8, [System.Drawing.FontStyle]::Regular)
$pillLbl.ForeColor = [System.Drawing.Color]::FromArgb(165, 165, 175)
$pillLbl.AutoSize = $false
$pillLbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$pillLbl.Size = [System.Drawing.Size]::new(124, 22)
$pillLbl.Location = [System.Drawing.Point]::new(742, 13)
$pillLbl.BackColor = [System.Drawing.Color]::FromArgb(52, 52, 58)
$card.Controls.Add($pillLbl)

$leftGrid = [System.Windows.Forms.TableLayoutPanel]::new()
$leftGrid.ColumnCount = 2
$leftGrid.RowCount = 5
$leftGrid.Location = [System.Drawing.Point]::new(18, 54)
$leftGrid.Size = [System.Drawing.Size]::new(418, 116)
$leftGrid.BackColor = [System.Drawing.Color]::FromArgb(38, 38, 43)
[void]$leftGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 74))
[void]$leftGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
for ($r = 0; $r -lt 5; $r++) {
    [void]$leftGrid.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 23))
}
$card.Controls.Add($leftGrid)

$rightGrid = [System.Windows.Forms.TableLayoutPanel]::new()
$rightGrid.ColumnCount = 2
$rightGrid.RowCount = 5
$rightGrid.Location = [System.Drawing.Point]::new(462, 54)
$rightGrid.Size = [System.Drawing.Size]::new(400, 116)
$rightGrid.BackColor = [System.Drawing.Color]::FromArgb(38, 38, 43)
[void]$rightGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 82))
[void]$rightGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 100))
for ($r = 0; $r -lt 5; $r++) {
    [void]$rightGrid.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 23))
}
$card.Controls.Add($rightGrid)

function Add-Row {
    param($grid, [int]$row, [string]$key, [string]$val, [System.Drawing.Color]$valColor = [System.Drawing.Color]::FromArgb(220, 220, 225), [bool]$bold = $false)
    $k = [System.Windows.Forms.Label]::new()
    $k.Text = $key
    $k.Font = [System.Drawing.Font]::new("Segoe UI", 8.5, [System.Drawing.FontStyle]::Regular)
    $k.ForeColor = [System.Drawing.Color]::FromArgb(135, 135, 145)
    $k.Dock = [System.Windows.Forms.DockStyle]::Fill
    $k.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $k.BackColor = [System.Drawing.Color]::Transparent

    $v = [System.Windows.Forms.Label]::new()
    $v.Text = $val
    if ($bold) {
        $v.Font = [System.Drawing.Font]::new("Segoe UI", 8.5, [System.Drawing.FontStyle]::Bold)
    } else {
        $v.Font = [System.Drawing.Font]::new("Segoe UI", 8.5, [System.Drawing.FontStyle]::Regular)
    }
    $v.ForeColor = $valColor
    $v.Dock = [System.Windows.Forms.DockStyle]::Fill
    $v.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $v.AutoEllipsis = $true
    $v.BackColor = [System.Drawing.Color]::Transparent

    $grid.Controls.Add($k, 0, $row)
    $grid.Controls.Add($v, 1, $row)
}

$actColor = [System.Drawing.Color]::FromArgb(120, 215, 140)
if ($info.Activation -ne "Activated") {
    $actColor = [System.Drawing.Color]::FromArgb(230, 120, 120)
}
$secColor = [System.Drawing.Color]::FromArgb(220, 185, 110)
if ($info.Security -notlike "*Legacy*") {
    $secColor = [System.Drawing.Color]::FromArgb(195, 195, 205)
}

Add-Row $leftGrid 0 "OS" $info.OS
Add-Row $leftGrid 1 "Version" $info.Version
Add-Row $leftGrid 2 "CPU" $info.CPU
Add-Row $leftGrid 3 "GPU" $info.GPU
Add-Row $leftGrid 4 "Board" $info.Board

Add-Row $rightGrid 0 "Computer" $info.Computer
Add-Row $rightGrid 1 "Uptime" $info.Uptime ([System.Drawing.Color]::FromArgb(120, 215, 140))
Add-Row $rightGrid 2 "Security" $info.Security $secColor
Add-Row $rightGrid 3 "Activation" $info.Activation $actColor $true
Add-Row $rightGrid 4 "Type" "Desktop System" ([System.Drawing.Color]::FromArgb(160, 160, 170))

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
    Set-RoundedRegion
    $script:SettleTimer = [System.Windows.Forms.Timer]::new()
    $script:SettleTimer.Interval = 50
    $script:SettleTimer.Add_Tick({
        if ($script:SettleTimer) {
            Set-RoundedRegion
            $script:SettleTimer.Stop()
            $script:SettleTimer.Dispose()
            $script:SettleTimer = $null
        }
    })
    $script:SettleTimer.Start()
    Start-WindowFade 1.0
})

$form.Add_Resize({
    if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) {
        Set-RoundedRegion
        $form.Opacity = 1
    }
})

[void]$form.ShowDialog()
