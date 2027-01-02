<#
Downloads the official WSABuilds KernelSU build, verifies it, patches it and installs it.
  Install-WSA.cmd                      install to C:\WSA
  Install-WSA.cmd -Folder D:\WSA       install to another NTFS folder
  Install-WSA.cmd -NoInstall           download and patch only
  Install-WSA.cmd -Archive file.7z     use an archive you already downloaded
  Install-WSA.cmd -FixAdbPort          only fix "connection refused" from adb; WSA can already be installed
#>
param([string]$Folder = 'C:\WSA', [string]$Archive, [switch]$NoInstall, [switch]$FixAdbPort)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Url = 'https://github.com/MustardChef/WSABuilds/releases/download/Windows_11_2407.40000.4.0_LTS_7_HOTFIX_1/WSA_2407.40000.4.0_x64_Release-Nightly-with-KernelSU-v2.1.2-MindTheGapps-13.0-RemovedAmazon.7z'
$ArchiveHash = 'c723c4ccdd03ec7afd7f38eab6c75dfbaff432272912ea9dad2f24d3c0fc1bae'
# Offsets are fixed because every file is checked by SHA-256 before and after patching.
$Files = @(
    @{ Path = 'WsaClient\WsaClient.exe'; Before = 'b6ba78401e16ece011d78e433c0532b97f00fec66e58b4f97b61f4cabadc1054'; After = '7837864b98f33601c606a004452bc00fee4f2347175ff119e80d8c6648818e6f'
       Edits = @(@(0xC943, 0xEB), @(0x81EE7, 0x90, 0x90)) },
    @{ Path = 'vendor.vhdx'; Before = '18546564333e66931751976bc9865f22ec8948925b73932c242366673153bc7a'; After = '743a8cad7bd69238f620bcd1e555da855c869f762a7d934685d67d81d202db8e'
       Edits = @(@(0x100E6085, 0x90, 0x90, 0x90, 0x90, 0x90, 0x90), @(0x688A29A, 0x90, 0x90, 0x90, 0x90, 0x90, 0x90)) }
)
function Step($t) { Write-Host "`n== $t" -ForegroundColor Cyan }
function Hash($p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLower() }


# Hyper-V, WSL and Docker make Windows reserve random port blocks. If one covers WSA's adb port,
# adb gets "connection refused". A permanent reservation keeps the port free for WSA.
function Get-PortBlock([int]$Port) {
    foreach ($line in (netsh.exe int ipv4 show excludedportrange protocol=tcp)) {
        if ($line -match '^\s*(\d+)\s+(\d+)\s*(\*?)' -and [int]$Matches[1] -le $Port -and [int]$Matches[2] -ge $Port) {
            if ($Matches[3]) { return 'ours' } else { return 'windows' }
        }
    }
    'free'
}
function Add-PortReservation([int]$Port) {
    netsh.exe int ipv4 add excludedportrange protocol=tcp startport=$Port numberofports=1 store=persistent | Out-Null
    (Get-PortBlock $Port) -eq 'ours'
}
function Protect-AdbPort([int]$Port = 58526) {
    $state = Get-PortBlock $Port
    if ($state -eq 'ours') { Write-Host "  OK port $Port is already reserved for WSA"; return $true }
    if ($state -eq 'free') {
        if (Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue) {
            Write-Warning "Port $Port is in use, probably by WSA. Turn WSA off, then run: Install-WSA.cmd -FixAdbPort"
            return $false
        }
        $ok = Add-PortReservation $Port
    } else {
        Write-Host '  Windows is holding the port. Restarting its NAT service; WSL and Docker may lose network for a few seconds.'
        $ok = $false
        try {
            # Stopping can hang, so do not wait for it: retry while it releases the port.
            $stop = Start-Process sc.exe -ArgumentList 'stop winnat' -WindowStyle Hidden -PassThru
            for ($i = 0; $i -lt 15 -and -not $ok; $i++) { Start-Sleep 1; if ((Get-PortBlock $Port) -eq 'free') { $ok = Add-PortReservation $Port } }
            if (-not $stop.HasExited) { $stop.Kill() }
        } finally {
            for ($i = 0; $i -lt 10; $i++) {
                if ((Get-Service winnat).Status -eq 'Running') { break }
                sc.exe start winnat | Out-Null
                Start-Sleep 1
            }
            if ((Get-Service winnat).Status -ne 'Running') { Write-Warning 'The Windows NAT service did not start again. Restart Windows to restore WSL and Docker networking.' }
        }
    }
    if ($ok) { Write-Host "  OK port $Port is reserved for WSA" }
    else { Write-Warning "Port $Port could not be reserved. If adb is refused, restart Windows, then run this before starting WSL or Docker: Install-WSA.cmd -FixAdbPort" }
    return $ok
}

function Main {
    Step 'Checking this PC'
    $Folder = [IO.Path]::GetFullPath($Folder)
    if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'This build is for x64 PCs only.' }
    if ([Environment]::OSVersion.Version.Build -lt 22000) { throw 'This build is for Windows 11 only.' }
    if ((Test-Path -LiteralPath $Folder) -and (Get-ChildItem -LiteralPath $Folder -Force | Select-Object -First 1)) { throw "$Folder is not empty. Choose another folder with -Folder." }
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Folder))
    if ($drive.DriveFormat -ne 'NTFS') { throw "$Folder must be on an NTFS drive." }
    if ($drive.AvailableFreeSpace -lt 10GB) { throw 'At least 10 GB of free space is needed.' }
    if (-not $NoInstall) {
        if (Get-AppxPackage MicrosoftCorporationII.WindowsSubsystemForAndroid) { throw 'WSA is already installed. Back up anything you need, uninstall it, then run this again.' }
        $feature = Get-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform
        if ($feature.State -ne 'Enabled') {
            Enable-WindowsOptionalFeature -Online -NoRestart -FeatureName VirtualMachinePlatform | Out-Null
            throw 'Virtual Machine Platform was turned on. Restart Windows, then run this again.'
        }
    }
    New-Item -ItemType Directory -Force -Path $Folder | Out-Null
    $own = -not $Archive
    if ($own) {
        $Archive = "$Folder.download.7z"
        Step 'Downloading the official build (about 640 MB)'
        if (-not ((Test-Path -LiteralPath $Archive) -and (Hash $Archive) -eq $ArchiveHash)) {
            & "$env:SystemRoot\System32\curl.exe" -fL --retry 5 -C - -o $Archive $Url
            if ($LASTEXITCODE) { throw 'Download failed. Run this again to continue it.' }
        }
    }
    Step 'Verifying the download'
    if ((Hash $Archive) -ne $ArchiveHash) { if ($own) { Remove-Item -LiteralPath $Archive }; throw 'The download is damaged or is a different version. Run this again.' }

    Step 'Extracting (this takes a few minutes)'
    & "$env:SystemRoot\System32\tar.exe" -xf $Archive -C $Folder --strip-components 1
    if ($LASTEXITCODE) { throw 'Extraction failed. Delete the folder and run this again.' }
    New-Item -ItemType Directory -Force -Path "$Folder\apex" | Out-Null

    Step 'Patching'
    foreach ($f in $Files) {
        $p = Join-Path $Folder $f.Path
        if ((Hash $p) -ne $f.Before) { throw "$($f.Path) is not the expected version." }
        $s = [IO.File]::Open($p, 'Open', 'ReadWrite')
        try { foreach ($e in $f.Edits) { [void]$s.Seek($e[0], 'Begin'); foreach ($b in $e[1..($e.Count - 1)]) { $s.WriteByte($b) } } } finally { $s.Dispose() }
        if ((Hash $p) -ne $f.After) { throw "$($f.Path) did not patch correctly." }
        Write-Host "  OK $($f.Path)"
    }
    if ($NoInstall) { Write-Host "`nPatched build is in $Folder" -ForegroundColor Green; return }

    Step 'Reserving the adb port'
    try { [void](Protect-AdbPort) } catch { Write-Warning "The adb port was not reserved: $($_.Exception.Message)" }

    Step 'Installing'
    reg.exe add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' /t REG_DWORD /f /v AllowDevelopmentWithoutDevLicense /d 1 | Out-Null
    [xml]$m = Get-Content -LiteralPath "$Folder\AppxManifest.xml"
    foreach ($d in $m.Package.Dependencies.PackageDependency) {
        $have = Get-AppxPackage -Name $d.Name | Where-Object { $_.Architecture -eq 'X64' -and [version]$_.Version -ge [version]$d.MinVersion }
        if (-not $have) { Add-AppxPackage -Path "$Folder\uwp\$($d.Name)_x64.appx" }
    }
    Add-AppxPackage -ForceApplicationShutdown -ForceUpdateFromAnyVersion -Register "$Folder\AppxManifest.xml"
    if ($own) { Remove-Item -LiteralPath $Archive }
    Write-Host "`nDone. WSA is in your Start menu. Do not delete $Folder, WSA runs from it." -ForegroundColor Green
    Write-Host 'To use adb, turn on Developer mode in the WSA settings, then run: adb connect 127.0.0.1:58526'
    Start-Process 'wsa://com.android.vending'
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $NoInstall -and -not $admin) {
    $a = "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`" -Folder `"$($Folder.TrimEnd('\'))`""
    if ($FixAdbPort) { $a += ' -FixAdbPort' }
    if ($Archive) { $a += " -Archive `"$((Resolve-Path -LiteralPath $Archive).Path)`"" }
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList $a; Write-Host 'Continuing in the administrator window.' } catch { Write-Host 'Administrator permission is needed to install WSA.' -ForegroundColor Red; exit 1 }
    exit 0
}
try {
    if ($FixAdbPort) { Step 'Reserving the adb port'; if (-not (Protect-AdbPort)) { exit 1 } } else { Main }
} catch { Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
