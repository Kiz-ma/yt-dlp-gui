#Requires -Version 5.1
<#
.SYNOPSIS
    Windows XP Luna-themed GUI for yt-dlp.
.DESCRIPTION
    A zero-dependency PowerShell Windows Forms application styled after Windows XP (Luna Blue)
    that provides a friendly interface for yt-dlp with URL input, resolution, filetype, audio
    toggle, bitrate, time segment selection, download location, live command preview, and
    real-time download progress.
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[System.Windows.Forms.Application]::EnableVisualStyles()

# --- Color Palette (Windows XP Luna Blue) ---
$XP_BG = [System.Drawing.Color]::FromArgb(236, 233, 216) # #ECE9D8
$XP_PANEL_ALT = [System.Drawing.Color]::FromArgb(245, 244, 234)
$XP_GROUP_TITLE = [System.Drawing.Color]::FromArgb(0, 51, 153)    # #003399
$XP_BORDER_BLUE = [System.Drawing.Color]::FromArgb(0, 84, 227)    # #0054E3
$XP_TITLE_TOP = [System.Drawing.Color]::FromArgb(58, 147, 255)  # #3A93FF
$XP_TITLE_MID = [System.Drawing.Color]::FromArgb(0, 88, 238)    # #0058EE
$XP_TITLE_BOT = [System.Drawing.Color]::FromArgb(0, 61, 180)    # #003DB4
$XP_CLOSE_RED = [System.Drawing.Color]::FromArgb(215, 71, 47)
$XP_CLOSE_DARK = [System.Drawing.Color]::FromArgb(165, 38, 20)
$XP_GREEN_BTN = [System.Drawing.Color]::FromArgb(60, 157, 47)
$XP_GREEN_LIGHT = [System.Drawing.Color]::FromArgb(95, 196, 77)
$XP_GREEN_BORDER = [System.Drawing.Color]::FromArgb(37, 107, 28)
$XP_STATUS_BG = [System.Drawing.Color]::FromArgb(236, 233, 216)

$FontUI = New-Object System.Drawing.Font("Tahoma", 8.25, [System.Drawing.FontStyle]::Regular)
$FontBold = New-Object System.Drawing.Font("Tahoma", 8.25, [System.Drawing.FontStyle]::Bold)
$FontTitle = New-Object System.Drawing.Font("Trebuchet MS", 9.75, [System.Drawing.FontStyle]::Bold)
$FontMono = New-Object System.Drawing.Font("Consolas", 8.25, [System.Drawing.FontStyle]::Regular)

# --- Modular Tool Path Config & Auto-Discovery ---
$script:ConfigPath = Join-Path $PSScriptRoot "config.json"

function Load-AppConfig {
    if (Test-Path $script:ConfigPath) {
        try {
            return Get-Content -Path $script:ConfigPath -Raw | ConvertFrom-Json
        } catch {}
    }
    return $null
}

function Save-AppConfig {
    param([string]$YtDlp, [string]$Ffmpeg)
    try {
        [PSCustomObject]@{
            ytDlpPath  = $YtDlp
            ffmpegPath = $Ffmpeg
        } | ConvertTo-Json -Depth 2 | Set-Content -Path $script:ConfigPath -Encoding UTF8
    } catch {}
}

function Resolve-ToolPath {
    param([string]$ToolName, [string]$ConfiguredPath)
    if ($ConfiguredPath -and (Test-Path $ConfiguredPath)) {
        return (Resolve-Path $ConfiguredPath).Path
    }
    $candidates = @(
        (Join-Path $PSScriptRoot "$ToolName.exe"),
        (Join-Path $PSScriptRoot "bin\$ToolName.exe"),
        (Join-Path $PSScriptRoot "tools\$ToolName.exe")
    )
    foreach ($cand in $candidates) {
        if (Test-Path $cand) {
            return (Resolve-Path $cand).Path
        }
    }
    $cmd = Get-Command $ToolName -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return ""
}

$script:appConfig = Load-AppConfig
$YtDlpPath = Resolve-ToolPath -ToolName "yt-dlp" -ConfiguredPath $(if ($script:appConfig) { $script:appConfig.ytDlpPath } else { "" })
$FfmpegPath = Resolve-ToolPath -ToolName "ffmpeg" -ConfiguredPath $(if ($script:appConfig) { $script:appConfig.ffmpegPath } else { "" })
$FfmpegFound = [bool]($FfmpegPath -and (Test-Path $FfmpegPath))

# --- Main Form ---
$form = New-Object System.Windows.Forms.Form
$form.Text = "yt-dlp Downloader - Windows XP Edition"
$form.Size = New-Object System.Drawing.Size(680, 714)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.BackColor = $XP_BG
$form.Font = $FontUI

# Draw XP Blue outer window border
$form.Add_Paint({
        param($sender, $e)
        $rect = New-Object System.Drawing.Rectangle(0, 0, ($sender.Width - 1), ($sender.Height - 1))
        $penOuter = New-Object System.Drawing.Pen($XP_BORDER_BLUE, 3)
        $e.Graphics.DrawRectangle($penOuter, $rect)
        $penOuter.Dispose()
    })

# --- Custom XP Luna Title Bar ---
$titleBar = New-Object System.Windows.Forms.Panel
$titleBar.Location = New-Object System.Drawing.Point(0, 0)
$titleBar.Size = New-Object System.Drawing.Size($form.Width, 30)
$titleBar.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right

$titleBar.Add_Paint({
        param($sender, $e)
        $rect = New-Object System.Drawing.Rectangle(0, 0, $sender.Width, $sender.Height)
        $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
            $rect, $XP_TITLE_TOP, $XP_TITLE_BOT, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical
        )
        $cb = New-Object System.Drawing.Drawing2D.ColorBlend
        $cb.Colors = @($XP_TITLE_TOP, $XP_TITLE_MID, $XP_TITLE_BOT)
        $cb.Positions = @(0.0, 0.35, 1.0)
        $brush.InterpolationColors = $cb
        $e.Graphics.FillRectangle($brush, $rect)
        $brush.Dispose()
    })

# Draggable title bar
$script:isDragging = $false
$script:dragCursorPoint = [System.Drawing.Point]::Empty
$script:dragFormPoint = [System.Drawing.Point]::Empty

$titleBar.Add_MouseDown({
        param($s, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
            $script:isDragging = $true
            $script:dragCursorPoint = [System.Windows.Forms.Cursor]::Position
            $script:dragFormPoint = $form.Location
        }
    })
$titleBar.Add_MouseMove({
        param($s, $e)
        if ($script:isDragging) {
            $dif = [System.Drawing.Point]::Subtract([System.Windows.Forms.Cursor]::Position, [System.Drawing.Size]$script:dragCursorPoint)
            $form.Location = [System.Drawing.Point]::Add($script:dragFormPoint, [System.Drawing.Size]$dif)
        }
    })
$titleBar.Add_MouseUp({ $script:isDragging = $false })

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "yt-dlp GUI WinXP"
$lblTitle.Font = $FontTitle
$lblTitle.ForeColor = [System.Drawing.Color]::White
$lblTitle.BackColor = [System.Drawing.Color]::Transparent
$lblTitle.AutoSize = $true
$lblTitle.Location = New-Object System.Drawing.Point(10, 6)
$lblTitle.Add_MouseDown({
        param($s, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
            $script:isDragging = $true
            $script:dragCursorPoint = [System.Windows.Forms.Cursor]::Position
            $script:dragFormPoint = $form.Location
        }
    })
$lblTitle.Add_MouseMove({
        param($s, $e)
        if ($script:isDragging) {
            $dif = [System.Drawing.Point]::Subtract([System.Windows.Forms.Cursor]::Position, [System.Drawing.Size]$script:dragCursorPoint)
            $form.Location = [System.Drawing.Point]::Add($script:dragFormPoint, [System.Drawing.Size]$dif)
        }
    })
$lblTitle.Add_MouseUp({ $script:isDragging = $false })

# Minimize button
$btnMin = New-Object System.Windows.Forms.Button
$btnMin.Text = "_"
$btnMin.Font = New-Object System.Drawing.Font("Tahoma", 8.25, [System.Drawing.FontStyle]::Bold)
$btnMin.ForeColor = [System.Drawing.Color]::White
$btnMin.BackColor = $XP_TITLE_MID
$btnMin.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnMin.FlatAppearance.BorderColor = [System.Drawing.Color]::White
$btnMin.FlatAppearance.BorderSize = 1
$btnMin.Size = New-Object System.Drawing.Size(22, 21)
$btnMin.Location = New-Object System.Drawing.Point(($form.Width - 52), 4)
$btnMin.Add_Click({ $form.WindowState = [System.Windows.Forms.FormWindowState]::Minimized })

# Close button (XP red)
$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = "X"
$btnClose.Font = New-Object System.Drawing.Font("Tahoma", 8.25, [System.Drawing.FontStyle]::Bold)
$btnClose.ForeColor = [System.Drawing.Color]::White
$btnClose.BackColor = $XP_CLOSE_RED
$btnClose.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnClose.FlatAppearance.BorderColor = [System.Drawing.Color]::White
$btnClose.FlatAppearance.BorderSize = 1
$btnClose.FlatAppearance.MouseOverBackColor = $XP_CLOSE_DARK
$btnClose.Size = New-Object System.Drawing.Size(22, 21)
$btnClose.Location = New-Object System.Drawing.Point(($form.Width - 28), 4)
$btnClose.Add_Click({ $form.Close() })

$titleBar.Controls.AddRange(@($lblTitle, $btnMin, $btnClose))
$form.Controls.Add($titleBar)

# Helper to create XP-style GroupBox
function New-XPGroupBox {
    param([string]$Text, [int]$X, [int]$Y, [int]$W, [int]$H)
    $gb = New-Object System.Windows.Forms.GroupBox
    $gb.Text = $Text
    $gb.Font = $FontBold
    $gb.ForeColor = $XP_GROUP_TITLE
    $gb.BackColor = $XP_BG
    $gb.Location = New-Object System.Drawing.Point($X, $Y)
    $gb.Size = New-Object System.Drawing.Size($W, $H)
    return $gb
}

# --- 1. URL Group ---
$gbUrl = New-XPGroupBox -Text "Media URL" -X 14 -Y 40 -W 652 -H 62
$txtUrl = New-Object System.Windows.Forms.TextBox
$txtUrl.Location = New-Object System.Drawing.Point(12, 24)
$txtUrl.Size = New-Object System.Drawing.Size(490, 22)
$txtUrl.Font = $FontUI

$btnPaste = New-Object System.Windows.Forms.Button
$btnPaste.Text = "Paste"
$btnPaste.Font = $FontUI
$btnPaste.Location = New-Object System.Drawing.Point(510, 22)
$btnPaste.Size = New-Object System.Drawing.Size(62, 24)
$btnPaste.UseVisualStyleBackColor = $true
$btnPaste.Add_Click({
        if ([System.Windows.Forms.Clipboard]::ContainsText()) {
            $txtUrl.Text = [System.Windows.Forms.Clipboard]::GetText().Trim()
        }
    })

$btnClearUrl = New-Object System.Windows.Forms.Button
$btnClearUrl.Text = "Clear"
$btnClearUrl.Font = $FontUI
$btnClearUrl.Location = New-Object System.Drawing.Point(578, 22)
$btnClearUrl.Size = New-Object System.Drawing.Size(62, 24)
$btnClearUrl.UseVisualStyleBackColor = $true
$btnClearUrl.Add_Click({ $txtUrl.Clear() })

$gbUrl.Controls.AddRange(@($txtUrl, $btnPaste, $btnClearUrl))
$form.Controls.Add($gbUrl)

# --- 2. Format & Quality Group ---
$gbFmt = New-XPGroupBox -Text "Format & Quality Options" -X 14 -Y 110 -W 652 -H 122

$lblRes = New-Object System.Windows.Forms.Label
$lblRes.Text = "Resolution:"
$lblRes.Font = $FontUI
$lblRes.ForeColor = [System.Drawing.Color]::Black
$lblRes.AutoSize = $true
$lblRes.Location = New-Object System.Drawing.Point(12, 26)

$cmbRes = New-Object System.Windows.Forms.ComboBox
$cmbRes.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$cmbRes.Font = $FontUI
$cmbRes.Location = New-Object System.Drawing.Point(80, 22)
$cmbRes.Size = New-Object System.Drawing.Size(130, 22)
[void]$cmbRes.Items.AddRange(@(
        "Best Available",
        "2160p (4K)",
        "1440p (2K)",
        "1080p (Full HD)",
        "720p (HD)",
        "480p",
        "360p",
        "240p",
        "144p",
        "Audio Only"
    ))
$cmbRes.SelectedIndex = 0

$lblType = New-Object System.Windows.Forms.Label
$lblType.Text = "Filetype:"
$lblType.Font = $FontUI
$lblType.ForeColor = [System.Drawing.Color]::Black
$lblType.AutoSize = $true
$lblType.Location = New-Object System.Drawing.Point(228, 26)

$cmbType = New-Object System.Windows.Forms.ComboBox
$cmbType.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$cmbType.Font = $FontUI
$cmbType.Location = New-Object System.Drawing.Point(285, 22)
$cmbType.Size = New-Object System.Drawing.Size(95, 22)
[void]$cmbType.Items.AddRange(@("mp4", "mkv", "webm", "avi", "mov", "mp3", "m4a", "opus", "flac", "wav"))
$cmbType.SelectedIndex = 0

$lblBitrate = New-Object System.Windows.Forms.Label
$lblBitrate.Text = "Audio Bitrate:"
$lblBitrate.Font = $FontUI
$lblBitrate.ForeColor = [System.Drawing.Color]::Black
$lblBitrate.AutoSize = $true
$lblBitrate.Location = New-Object System.Drawing.Point(400, 26)

$cmbBitrate = New-Object System.Windows.Forms.ComboBox
$cmbBitrate.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$cmbBitrate.Font = $FontUI
$cmbBitrate.Location = New-Object System.Drawing.Point(482, 22)
$cmbBitrate.Size = New-Object System.Drawing.Size(95, 22)
[void]$cmbBitrate.Items.AddRange(@("Best", "320k", "256k", "192k", "128k", "96k", "64k"))
$cmbBitrate.SelectedIndex = 0

# Toggles Row 1
$chkAudio = New-Object System.Windows.Forms.CheckBox
$chkAudio.Text = "Contains Audio"
$chkAudio.Font = $FontUI
$chkAudio.ForeColor = [System.Drawing.Color]::Black
$chkAudio.Checked = $true
$chkAudio.AutoSize = $true
$chkAudio.Location = New-Object System.Drawing.Point(14, 58)

$chkAudioOnly = New-Object System.Windows.Forms.CheckBox
$chkAudioOnly.Text = "Audio Only (Extract)"
$chkAudioOnly.Font = $FontUI
$chkAudioOnly.ForeColor = [System.Drawing.Color]::Black
$chkAudioOnly.Checked = $false
$chkAudioOnly.AutoSize = $true
$chkAudioOnly.Location = New-Object System.Drawing.Point(140, 58)

$chkSubs = New-Object System.Windows.Forms.CheckBox
$chkSubs.Text = "Embed Subtitles"
$chkSubs.Font = $FontUI
$chkSubs.ForeColor = [System.Drawing.Color]::Black
$chkSubs.AutoSize = $true
$chkSubs.Location = New-Object System.Drawing.Point(285, 58)

$chkThumb = New-Object System.Windows.Forms.CheckBox
$chkThumb.Text = "Embed Thumbnail"
$chkThumb.Font = $FontUI
$chkThumb.ForeColor = [System.Drawing.Color]::Black
$chkThumb.AutoSize = $true
$chkThumb.Location = New-Object System.Drawing.Point(415, 58)

# Toggles Row 2
$chkPlaylist = New-Object System.Windows.Forms.CheckBox
$chkPlaylist.Text = "Download Playlist"
$chkPlaylist.Font = $FontUI
$chkPlaylist.ForeColor = [System.Drawing.Color]::Black
$chkPlaylist.AutoSize = $true
$chkPlaylist.Location = New-Object System.Drawing.Point(14, 86)

$chkRestrict = New-Object System.Windows.Forms.CheckBox
$chkRestrict.Text = "Restrict Filenames (ASCII)"
$chkRestrict.Font = $FontUI
$chkRestrict.ForeColor = [System.Drawing.Color]::Black
$chkRestrict.AutoSize = $true
$chkRestrict.Location = New-Object System.Drawing.Point(140, 86)

$chkMetadata = New-Object System.Windows.Forms.CheckBox
$chkMetadata.Text = "Embed Metadata"
$chkMetadata.Font = $FontUI
$chkMetadata.ForeColor = [System.Drawing.Color]::Black
$chkMetadata.AutoSize = $true
$chkMetadata.Location = New-Object System.Drawing.Point(320, 86)

$gbFmt.Controls.AddRange(@(
        $lblRes, $cmbRes, $lblType, $cmbType, $lblBitrate, $cmbBitrate,
        $chkAudio, $chkAudioOnly, $chkSubs, $chkThumb,
        $chkPlaylist, $chkRestrict, $chkMetadata
    ))
$form.Controls.Add($gbFmt)

# --- 3. Time Segment Selection ---
$gbTime = New-XPGroupBox -Text "Time Segment Selection" -X 14 -Y 240 -W 652 -H 60

$chkSegment = New-Object System.Windows.Forms.CheckBox
$chkSegment.Text = "Download specific segment"
$chkSegment.Font = $FontUI
$chkSegment.ForeColor = [System.Drawing.Color]::Black
$chkSegment.AutoSize = $true
$chkSegment.Location = New-Object System.Drawing.Point(14, 24)

$lblStart = New-Object System.Windows.Forms.Label
$lblStart.Text = "Start (HH:MM:SS):"
$lblStart.Font = $FontUI
$lblStart.ForeColor = [System.Drawing.Color]::Black
$lblStart.AutoSize = $true
$lblStart.Location = New-Object System.Drawing.Point(200, 26)

$txtStart = New-Object System.Windows.Forms.TextBox
$txtStart.Text = "00:00:00"
$txtStart.Font = $FontMono
$txtStart.Location = New-Object System.Drawing.Point(300, 22)
$txtStart.Size = New-Object System.Drawing.Size(78, 22)
$txtStart.Enabled = $false

$lblEnd = New-Object System.Windows.Forms.Label
$lblEnd.Text = "End (HH:MM:SS):"
$lblEnd.Font = $FontUI
$lblEnd.ForeColor = [System.Drawing.Color]::Black
$lblEnd.AutoSize = $true
$lblEnd.Location = New-Object System.Drawing.Point(395, 26)

$txtEnd = New-Object System.Windows.Forms.TextBox
$txtEnd.Text = "00:01:00"
$txtEnd.Font = $FontMono
$txtEnd.Location = New-Object System.Drawing.Point(490, 22)
$txtEnd.Size = New-Object System.Drawing.Size(78, 22)
$txtEnd.Enabled = $false

$chkSegment.Add_CheckedChanged({
        $txtStart.Enabled = $chkSegment.Checked
        $txtEnd.Enabled = $chkSegment.Checked
        Update-CommandPreview
    })

$gbTime.Controls.AddRange(@($chkSegment, $lblStart, $txtStart, $lblEnd, $txtEnd))
$form.Controls.Add($gbTime)

# --- 4. Download Location ---
$gbLoc = New-XPGroupBox -Text "Download Location" -X 14 -Y 308 -W 652 -H 60

$txtPath = New-Object System.Windows.Forms.TextBox
$txtPath.Text = Join-Path $env:USERPROFILE "Downloads"
$txtPath.Font = $FontUI
$txtPath.Location = New-Object System.Drawing.Point(12, 23)
$txtPath.Size = New-Object System.Drawing.Size(465, 22)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = "Browse..."
$btnBrowse.Font = $FontUI
$btnBrowse.Location = New-Object System.Drawing.Point(485, 21)
$btnBrowse.Size = New-Object System.Drawing.Size(75, 24)
$btnBrowse.UseVisualStyleBackColor = $true
$btnBrowse.Add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.SelectedPath = $txtPath.Text
        $dlg.Description = "Select Download Folder"
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $txtPath.Text = $dlg.SelectedPath
            Update-CommandPreview
        }
    })

$btnOpenFolder = New-Object System.Windows.Forms.Button
$btnOpenFolder.Text = "Open"
$btnOpenFolder.Font = $FontUI
$btnOpenFolder.Location = New-Object System.Drawing.Point(566, 21)
$btnOpenFolder.Size = New-Object System.Drawing.Size(74, 24)
$btnOpenFolder.UseVisualStyleBackColor = $true
$btnOpenFolder.Add_Click({
        if (Test-Path $txtPath.Text) {
            Start-Process explorer.exe $txtPath.Text
        }
        else {
            [System.Windows.Forms.MessageBox]::Show("Folder does not exist yet.", "Open Folder", "OK", "Information") | Out-Null
        }
    })

$gbLoc.Controls.AddRange(@($txtPath, $btnBrowse, $btnOpenFolder))
$form.Controls.Add($gbLoc)

# --- 5. Tool Paths (yt-dlp & ffmpeg) ---
$gbTools = New-XPGroupBox -Text "Tool Paths (saved to config.json)" -X 14 -Y 376 -W 652 -H 68

$lblYtDlp = New-Object System.Windows.Forms.Label
$lblYtDlp.Text = "yt-dlp:"
$lblYtDlp.Font = $FontUI
$lblYtDlp.ForeColor = [System.Drawing.Color]::Black
$lblYtDlp.AutoSize = $true
$lblYtDlp.Location = New-Object System.Drawing.Point(12, 22)

$txtYtDlp = New-Object System.Windows.Forms.TextBox
$txtYtDlp.Text = $YtDlpPath
$txtYtDlp.Font = $FontUI
$txtYtDlp.Location = New-Object System.Drawing.Point(62, 19)
$txtYtDlp.Size = New-Object System.Drawing.Size(218, 22)

$btnBrowseYtDlp = New-Object System.Windows.Forms.Button
$btnBrowseYtDlp.Text = "..."
$btnBrowseYtDlp.Font = $FontUI
$btnBrowseYtDlp.Location = New-Object System.Drawing.Point(284, 18)
$btnBrowseYtDlp.Size = New-Object System.Drawing.Size(34, 24)
$btnBrowseYtDlp.UseVisualStyleBackColor = $true
$btnBrowseYtDlp.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = "yt-dlp executable (yt-dlp.exe)|yt-dlp.exe|Executables (*.exe)|*.exe|All files (*.*)|*.*"
    $dlg.Title = "Locate yt-dlp.exe"
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $txtYtDlp.Text = $dlg.FileName
        Save-AppConfig -YtDlp $txtYtDlp.Text.Trim() -Ffmpeg $txtFfmpeg.Text.Trim()
        Update-ToolStatus
    }
})

$lblFfmpeg = New-Object System.Windows.Forms.Label
$lblFfmpeg.Text = "ffmpeg:"
$lblFfmpeg.Font = $FontUI
$lblFfmpeg.ForeColor = [System.Drawing.Color]::Black
$lblFfmpeg.AutoSize = $true
$lblFfmpeg.Location = New-Object System.Drawing.Point(332, 22)

$txtFfmpeg = New-Object System.Windows.Forms.TextBox
$txtFfmpeg.Text = $FfmpegPath
$txtFfmpeg.Font = $FontUI
$txtFfmpeg.Location = New-Object System.Drawing.Point(382, 19)
$txtFfmpeg.Size = New-Object System.Drawing.Size(222, 22)

$btnBrowseFfmpeg = New-Object System.Windows.Forms.Button
$btnBrowseFfmpeg.Text = "..."
$btnBrowseFfmpeg.Font = $FontUI
$btnBrowseFfmpeg.Location = New-Object System.Drawing.Point(608, 18)
$btnBrowseFfmpeg.Size = New-Object System.Drawing.Size(34, 24)
$btnBrowseFfmpeg.UseVisualStyleBackColor = $true
$btnBrowseFfmpeg.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = "ffmpeg executable (ffmpeg.exe)|ffmpeg.exe|Executables (*.exe)|*.exe|All files (*.*)|*.*"
    $dlg.Title = "Locate ffmpeg.exe"
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $txtFfmpeg.Text = $dlg.FileName
        Save-AppConfig -YtDlp $txtYtDlp.Text.Trim() -Ffmpeg $txtFfmpeg.Text.Trim()
        Update-ToolStatus
        Update-CommandPreview
    }
})

$lblToolsHint = New-Object System.Windows.Forms.Label
$lblToolsHint.Text = "Auto-checks config.json, app folder, bin\, tools\, and PATH. Leave ffmpeg blank to use PATH."
$lblToolsHint.Font = New-Object System.Drawing.Font("Tahoma", 7.25, [System.Drawing.FontStyle]::Regular)
$lblToolsHint.ForeColor = [System.Drawing.Color]::FromArgb(90, 90, 90)
$lblToolsHint.AutoSize = $true
$lblToolsHint.Location = New-Object System.Drawing.Point(12, 46)

$gbTools.Controls.AddRange(@($lblYtDlp, $txtYtDlp, $btnBrowseYtDlp, $lblFfmpeg, $txtFfmpeg, $btnBrowseFfmpeg, $lblToolsHint))
$form.Controls.Add($gbTools)

# --- 6. Command Preview ---
$gbCmd = New-XPGroupBox -Text "Command Preview" -X 14 -Y 450 -W 652 -H 54
$txtCmd = New-Object System.Windows.Forms.TextBox
$txtCmd.ReadOnly = $true
$txtCmd.Font = $FontMono
$txtCmd.BackColor = [System.Drawing.Color]::FromArgb(255, 255, 248)
$txtCmd.Location = New-Object System.Drawing.Point(12, 20)
$txtCmd.Size = New-Object System.Drawing.Size(628, 22)
$gbCmd.Controls.Add($txtCmd)
$form.Controls.Add($gbCmd)

# --- 7. Progress Bar & Action Buttons ---
$progressBar = New-Object System.Windows.Forms.ProgressBar
$progressBar.Location = New-Object System.Drawing.Point(14, 514)
$progressBar.Size = New-Object System.Drawing.Size(435, 24)
$progressBar.Minimum = 0
$progressBar.Maximum = 100
$progressBar.Value = 0
$form.Controls.Add($progressBar)

$btnDownload = New-Object System.Windows.Forms.Button
$btnDownload.Text = "Download"
$btnDownload.Font = New-Object System.Drawing.Font("Tahoma", 9, [System.Drawing.FontStyle]::Bold)
$btnDownload.ForeColor = [System.Drawing.Color]::White
$btnDownload.BackColor = $XP_GREEN_BTN
$btnDownload.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnDownload.FlatAppearance.BorderColor = $XP_GREEN_BORDER
$btnDownload.FlatAppearance.BorderSize = 1
$btnDownload.FlatAppearance.MouseOverBackColor = $XP_GREEN_LIGHT
$btnDownload.Location = New-Object System.Drawing.Point(460, 511)
$btnDownload.Size = New-Object System.Drawing.Size(118, 30)
$form.Controls.Add($btnDownload)

$btnCancel = New-Object System.Windows.Forms.Button
$btnCancel.Text = "Cancel"
$btnCancel.Font = $FontUI
$btnCancel.Enabled = $false
$btnCancel.Location = New-Object System.Drawing.Point(586, 511)
$btnCancel.Size = New-Object System.Drawing.Size(80, 30)
$btnCancel.UseVisualStyleBackColor = $true
$form.Controls.Add($btnCancel)

# --- 8. Output Log ---
$gbLog = New-XPGroupBox -Text "Download Log" -X 14 -Y 548 -W 652 -H 128
$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
$txtLog.Font = $FontMono
$txtLog.BackColor = [System.Drawing.Color]::White
$txtLog.Location = New-Object System.Drawing.Point(10, 18)
$txtLog.Size = New-Object System.Drawing.Size(632, 100)
$gbLog.Controls.Add($txtLog)
$form.Controls.Add($gbLog)

# --- 8. Status Bar ---
$statusBar = New-Object System.Windows.Forms.StatusStrip
$statusBar.BackColor = $XP_STATUS_BG
$statusBar.SizingGrip = $false
$statusLabel = New-Object System.Windows.Forms.ToolStripStatusLabel
$statusLabel.Text = "Ready"
$statusLabel.Spring = $true
$statusLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft

$ffmpegText = if ($FfmpegFound) { "ffmpeg: OK" } else { "ffmpeg: Not Found (some merges/cuts may fail)" }
$toolsLabel = New-Object System.Windows.Forms.ToolStripStatusLabel
$toolsLabel.Text = "yt-dlp: Ready  |  $ffmpegText"

[void]$statusBar.Items.Add($statusLabel)
[void]$statusBar.Items.Add($toolsLabel)
$form.Controls.Add($statusBar)

# --- Build yt-dlp Arguments ---
function Build-YtDlpArgs {
    $argsList = New-Object System.Collections.Generic.List[string]
    $audioExts = @("mp3", "m4a", "opus", "flac", "wav")
    $ext = $cmbType.SelectedItem.ToString()
    $res = $cmbRes.SelectedItem.ToString()
    $bitrate = $cmbBitrate.SelectedItem.ToString()
    $isAudioOnly = $chkAudioOnly.Checked -or ($res -eq "Audio Only") -or ($audioExts -contains $ext)

    if ($isAudioOnly) {
        $argsList.Add("-x")
        $targetAudioExt = if ($audioExts -contains $ext) { $ext } else { "mp3" }
        $argsList.Add("--audio-format")
        $argsList.Add($targetAudioExt)
        if ($bitrate -ne "Best") {
            $argsList.Add("--audio-quality")
            $argsList.Add($bitrate)
        }
    }
    else {
        $heightFilter = switch ($res) {
            "2160p (4K)" { "[height<=2160]" }
            "1440p (2K)" { "[height<=1440]" }
            "1080p (Full HD)" { "[height<=1080]" }
            "720p (HD)" { "[height<=720]" }
            "480p" { "[height<=480]" }
            "360p" { "[height<=360]" }
            "240p" { "[height<=240]" }
            "144p" { "[height<=144]" }
            default { "" }
        }

        if ($chkAudio.Checked) {
            $argsList.Add("-f")
            $argsList.Add("bv*$heightFilter+ba/b$heightFilter/best")
            $argsList.Add("--merge-output-format")
            $argsList.Add($ext)
        }
        else {
            $argsList.Add("-f")
            $argsList.Add("bv*$heightFilter/bestvideo$heightFilter")
            $argsList.Add("--remux-video")
            $argsList.Add($ext)
        }
    }

    if ($chkSubs.Checked) {
        $argsList.Add("--write-auto-subs")
        $argsList.Add("--embed-subs")
    }
    if ($chkThumb.Checked) {
        $argsList.Add("--embed-thumbnail")
    }
    if ($chkMetadata.Checked) {
        $argsList.Add("--embed-metadata")
    }
    if ($chkRestrict.Checked) {
        $argsList.Add("--restrict-filenames")
    }
    if (-not $chkPlaylist.Checked) {
        $argsList.Add("--no-playlist")
    }

    if ($chkSegment.Checked) {
        $start = $txtStart.Text.Trim()
        $end = $txtEnd.Text.Trim()
        if ($start -and $end) {
            $argsList.Add("--download-sections")
            $argsList.Add("*$start-$end")
        }
    }

    $ffmpegExec = $txtFfmpeg.Text.Trim()
    if ($ffmpegExec -and (Test-Path $ffmpegExec)) {
        $argsList.Add("--ffmpeg-location")
        $argsList.Add($ffmpegExec)
    }

    $outDir = $txtPath.Text.Trim()
    if ($outDir) {
        $argsList.Add("-P")
        $argsList.Add($outDir)
    }

    $argsList.Add("--newline")
    $argsList.Add("--no-colors")

    $url = $txtUrl.Text.Trim()
    if ($url) {
        $argsList.Add($url)
    }

    return , $argsList
}

function Format-ArgString {
    param($argList)
    return ($argList | ForEach-Object {
            if ($_ -match '\s|"') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
        }) -join ' '
}

function Update-CommandPreview {
    $a = Build-YtDlpArgs
    $txtCmd.Text = "yt-dlp " + (Format-ArgString $a)
}

# Sync video-related controls with Audio Only / audio filetype selection
$AudioExts = @("mp3", "m4a", "opus", "flac", "wav")
function Sync-AudioVideoControls {
    $isAudioFiletype = $AudioExts -contains $cmbType.SelectedItem.ToString()
    $isAudioMode = $chkAudioOnly.Checked -or $isAudioFiletype -or ($cmbRes.SelectedItem.ToString() -eq "Audio Only")

    $lblRes.Enabled = -not $isAudioMode
    $cmbRes.Enabled = -not $isAudioMode
    $chkAudio.Enabled = -not $isAudioMode
    $chkSubs.Enabled = -not $isAudioMode
}

$chkAudioOnly.Add_CheckedChanged({
        Sync-AudioVideoControls
        Update-CommandPreview
    })

# Wire up preview updates
$txtUrl.Add_TextChanged({ Update-CommandPreview })
$cmbRes.Add_SelectedIndexChanged({
        Sync-AudioVideoControls
        Update-CommandPreview
    })
$cmbType.Add_SelectedIndexChanged({
        Sync-AudioVideoControls
        Update-CommandPreview
    })
$cmbBitrate.Add_SelectedIndexChanged({ Update-CommandPreview })
$chkAudio.Add_CheckedChanged({ Update-CommandPreview })
$chkSubs.Add_CheckedChanged({ Update-CommandPreview })
$chkThumb.Add_CheckedChanged({ Update-CommandPreview })
$chkPlaylist.Add_CheckedChanged({ Update-CommandPreview })
$chkRestrict.Add_CheckedChanged({ Update-CommandPreview })
$chkMetadata.Add_CheckedChanged({ Update-CommandPreview })
$txtStart.Add_TextChanged({ Update-CommandPreview })
$txtEnd.Add_TextChanged({ Update-CommandPreview })
$txtPath.Add_TextChanged({ Update-CommandPreview })

# --- Thread-safe native C# process runner (avoids PS5.1 Runspace crash on background threads) ---
if (-not ([System.Management.Automation.PSTypeName]'YtDlpProcessRunner').Type) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Concurrent;
using System.Diagnostics;

public class YtDlpProcessRunner : IDisposable {
    public Process Proc { get; private set; }
    public ConcurrentQueue<string> Lines { get; private set; }

    public YtDlpProcessRunner(string fileName, string arguments) {
        Lines = new ConcurrentQueue<string>();
        var psi = new ProcessStartInfo {
            FileName = fileName,
            Arguments = arguments,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true
        };
        Proc = new Process { StartInfo = psi, EnableRaisingEvents = true };
        Proc.OutputDataReceived += (s, e) => { if (e.Data != null) Lines.Enqueue(e.Data); };
        Proc.ErrorDataReceived  += (s, e) => { if (e.Data != null) Lines.Enqueue(e.Data); };
        Proc.Start();
        Proc.BeginOutputReadLine();
        Proc.BeginErrorReadLine();
    }

    public void Kill() {
        try { if (Proc != null && !Proc.HasExited) Proc.Kill(); } catch { }
    }

    public void Dispose() {
        try { if (Proc != null) Proc.Dispose(); } catch { }
        Proc = null;
    }
}
"@
}

# --- Async Process Execution via Timer + Native Queue ---
$script:runner = $null

$pollTimer = New-Object System.Windows.Forms.Timer
$pollTimer.Interval = 120
$pollTimer.Add_Tick({
        if ($null -eq $script:runner) { return }

        $line = $null
        while ($script:runner.Lines.TryDequeue([ref]$line)) {
            if ($null -ne $line) {
                $txtLog.AppendText($line + [Environment]::NewLine)
                if ($line -match '\[download\]\s+(\d+(?:\.\d+)?)%') {
                    $pct = [int][math]::Floor([double]$matches[1])
                    if ($pct -ge 0 -and $pct -le 100) {
                        $progressBar.Value = $pct
                        $statusLabel.Text = "Downloading... $pct%"
                    }
                }
            }
        }

        if ($null -ne $script:runner.Proc -and $script:runner.Proc.HasExited) {
            $pollTimer.Stop()
            $exitCode = $script:runner.Proc.ExitCode
            # Flush any remaining buffered lines after exit
            $rem = $null
            while ($script:runner.Lines.TryDequeue([ref]$rem)) {
                if ($null -ne $rem) { $txtLog.AppendText($rem + [Environment]::NewLine) }
            }
            $script:runner.Dispose()
            $script:runner = $null

            $btnDownload.Enabled = $true
            $btnCancel.Enabled = $false

            if ($exitCode -eq 0) {
                $progressBar.Value = 100
                $statusLabel.Text = "Download completed successfully!"
                $txtLog.AppendText("[DONE] Process exited with code 0." + [Environment]::NewLine)
            }
            else {
                $statusLabel.Text = "Finished with errors (exit code $exitCode)"
                $txtLog.AppendText("[ERROR] Process exited with code $exitCode." + [Environment]::NewLine)
            }
        }
    })

$btnDownload.Add_Click({
        $url = $txtUrl.Text.Trim()
        if (-not $url) {
            [System.Windows.Forms.MessageBox]::Show("Please enter a URL to download.", "yt-dlp Downloader", "OK", "Warning") | Out-Null
            $txtUrl.Focus()
            return
        }

        $txtLog.Clear()
        $progressBar.Value = 0
        $statusLabel.Text = "Starting yt-dlp..."
        $btnDownload.Enabled = $false
        $btnCancel.Enabled = $true

        $ytExec = $txtYtDlp.Text.Trim()
        if (-not $ytExec) { $ytExec = "yt-dlp" }
        Save-AppConfig -YtDlp $txtYtDlp.Text.Trim() -Ffmpeg $txtFfmpeg.Text.Trim()

        $argsList = Build-YtDlpArgs
        $argStr = Format-ArgString $argsList

        try {
            $script:runner = [YtDlpProcessRunner]::new($ytExec, $argStr)
            $pollTimer.Start()
        }
        catch {
            $btnDownload.Enabled = $true
            $btnCancel.Enabled = $false
            $statusLabel.Text = "Failed to start yt-dlp"
            $txtLog.AppendText("[ERROR] " + $_.Exception.Message + [Environment]::NewLine)
        }
    })

$btnCancel.Add_Click({
        if ($null -ne $script:runner) {
            $script:runner.Kill()
            $txtLog.AppendText("[CANCELLED] Download terminated by user." + [Environment]::NewLine)
            $statusLabel.Text = "Cancelled"
        }
    })

$form.Add_FormClosing({
        if ($null -ne $script:runner) {
            $script:runner.Kill()
        }
    })

function Update-ToolStatus {
    $ytOk = if ($txtYtDlp.Text.Trim() -and (Test-Path $txtYtDlp.Text.Trim())) { "OK" } else { "Not Found" }
    $ffOk = if ($txtFfmpeg.Text.Trim() -and (Test-Path $txtFfmpeg.Text.Trim())) { "OK" } else { "Not Found" }
    $toolsLabel.Text = "yt-dlp: $ytOk  |  ffmpeg: $ffOk"
}

$txtYtDlp.Add_TextChanged({
    Update-ToolStatus
})
$txtFfmpeg.Add_TextChanged({
    Update-ToolStatus
    Update-CommandPreview
})

# Initialize command preview and tool status
Update-ToolStatus
Update-CommandPreview

# Show form
[void]$form.ShowDialog()
