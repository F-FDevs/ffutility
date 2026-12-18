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
    $os = Get-CimInstance Win32_OperatingSystem -Property Caption, Version, BuildNumber, LastBootUpTime
    $cs = Get-CimInstance Win32_ComputerSystem -Property Name, UserName
    $cpu = Get-CimInstance Win32_Processor -Property Name, NumberOfCores, NumberOfLogicalProcessors | Select-Object -First 1
    $gpu = Get-CimInstance Win32_VideoController -Property Name | Select-Object -First 1
    $bb = Get-CimInstance Win32_BaseBoard -Property Manufacturer, Product | Select-Object -First 1
    $bios = Get-CimInstance Win32_BIOS -Property SMBIOSBIOSVersion | Select-Object -First 1

    $up = (Get-Date) - $os.LastBootUpTime
    $uptime = "{0}d {1}h {2}m" -f $up.Days, $up.Hours, $up.Minutes
    $ver = "{0}, build {1}" -f $os.Version, $os.BuildNumber
    $cpuText = "{0} ({1}C/{2}T)" -f $cpu.Name.Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors
    $boardText = "{0} {1}" -f $bb.Manufacturer, $bb.Product

    $tpm = Get-CimInstance -Namespace "root\cimv2\security\microsofttpm" -ClassName Win32_Tpm -ErrorAction SilentlyContinue
    $tpmText = if ($tpm) { "TPM " + $tpm.SpecVersion } else { "No TPM" }

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $secText = "Legacy BIOS, $tpmText"

    try {
        $lic = Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'" -ErrorAction Stop | Select-Object -First 1
        $act = if ($lic -and $lic.LicenseStatus -eq 1) { "Activated" } else { "Not Activated" }
    } catch {
        $act = "Unknown"
    }

    [PSCustomObject]@{
        OS       = $os.Caption
        Version  = $ver
        CPU      = $cpuText
        GPU      = $gpu.Name
        Board    = $boardText
        Computer = "$($cs.Name)\$($cs.UserName.Split('\')[-1])"
        Uptime   = $uptime
        Security = $secText
        Activation = $act
    }
}

$script:AnimTimer = $null
$script:TargetOpacity = 1.0
$script:CloseAction = "close"

function Start-WindowFade {
    param([double]$Target)
    $script:TargetOpacity = $Target
    if ($script:AnimTimer) { $script:AnimTimer.Stop() }
    $script:AnimTimer = [System.Windows.Forms.Timer]::new()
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

function Set-RoundedRegion {
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $radius = 16
    $rw = $form.Width - 1
    $rh = $form.Height - 1
    $rect = [System.Drawing.Rectangle]::new(0, 0, $rw, $rh)
    $path.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $path.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $path.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $path.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $path.CloseFigure()
    $form.Region = [System.Drawing.Region]::new($path)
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

$sysBox = [System.Windows.Forms.GroupBox]::new()
$sysBox.Text = "System"
$sysBox.Font = [System.Drawing.Font]::new("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
$sysBox.ForeColor = [System.Drawing.Color]::FromArgb(190, 190, 200)
$sysBox.BackColor = [System.Drawing.Color]::FromArgb(38, 38, 42)
$sysBox.Location = [System.Drawing.Point]::new(18, 140)
$sysBox.Size = [System.Drawing.Size]::new(880, 170)
$sysBox.TabStop = $false
$form.Controls.Add($sysBox)

$sysGrid = [System.Windows.Forms.TableLayoutPanel]::new()
$sysGrid.ColumnCount = 4
$sysGrid.RowCount = 5
$sysGrid.Dock = [System.Windows.Forms.DockStyle]::Fill
$sysGrid.Padding = [System.Windows.Forms.Padding]::new(14, 10, 14, 10)
$sysGrid.BackColor = [System.Drawing.Color]::FromArgb(38, 38, 42)
$sysGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 82))
$sysGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
$sysGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Absolute, 82))
$sysGrid.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new([System.Windows.Forms.SizeType]::Percent, 50))
for ($r = 0; $r -lt 5; $r++) {
    $sysGrid.RowStyles.Add([System.Windows.Forms.RowStyle]::new([System.Windows.Forms.SizeType]::Absolute, 26))
}
$sysBox.Controls.Add($sysGrid)

$info = Get-SysInfo

function Add-Cell {
    param($text, [int]$col, [int]$row, [System.Drawing.Color]$color = [System.Drawing.Color]::FromArgb(225, 225, 230), [bool]$bold = $false)
    $lbl = [System.Windows.Forms.Label]::new()
    $lbl.Text = $text
    $lbl.AutoSize = $true
    $lbl.Dock = [System.Windows.Forms.DockStyle]::Fill
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $lbl.ForeColor = $color
    if ($bold) {
        $lbl.Font = [System.Drawing.Font]::new("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    } else {
        $lbl.Font = [System.Drawing.Font]::new("Segoe UI", 9, [System.Drawing.FontStyle]::Regular)
    }
    $sysGrid.Controls.Add($lbl, $col, $row)
}

$actColor = [System.Drawing.Color]::FromArgb(120, 215, 140)
if ($info.Activation -ne "Activated") {
    $actColor = [System.Drawing.Color]::FromArgb(220, 110, 110)
}

Add-Cell "OS" 0 0
Add-Cell $info.OS 1 0
Add-Cell "Computer" 2 0
Add-Cell $info.Computer 3 0

Add-Cell "Version" 0 1
Add-Cell $info.Version 1 1
Add-Cell "Uptime" 2 1
Add-Cell $info.Uptime 3 1

Add-Cell "CPU" 0 2
Add-Cell $info.CPU 1 2
Add-Cell "Security" 2 2
Add-Cell $info.Security 3 2

Add-Cell "GPU" 0 3
Add-Cell $info.GPU 1 3
Add-Cell "Activation" 2 3
Add-Cell $info.Activation 3 3 $actColor $true

Add-Cell "Board" 0 4
Add-Cell $info.Board 1 4
Add-Cell "Fetched" 2 4
Add-Cell ("in " + [Math]::Round(((Get-Date) - $info.LastBootUpTime).TotalSeconds, 1) + " s") 3 4 ([System.Drawing.Color]::FromArgb(140, 140, 150))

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
    $settle = [System.Windows.Forms.Timer]::new()
    $settle.Interval = 50
    $settle.Add_Tick({
        Set-RoundedRegion
        $settle.Stop()
        $settle.Dispose()
    })
    $settle.Start()
    Start-WindowFade 1.0
})

$form.Add_Resize({
    if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) {
        Set-RoundedRegion
        $form.Opacity = 1
    }
})

[void]$form.ShowDialog()
