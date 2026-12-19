# Build Godot double-precision editor / export template and install to
# ../godot-bin/double/windows/<arch>/ (canonical names for build_channel.ps1).
#
# Usage (from godot/):
#   tools/build_double.ps1 all
#   tools/build_double.ps1 editor [-Jobs 8] [-Arch x86_64]
#   tools/build_double.ps1 template
#   tools/build_double.ps1 template-debug
#   tools/build_double.ps1 deps | install | clean
#Requires -Version 5.0
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet("deps", "editor", "template", "template-debug", "all", "install", "clean")]
    [string]$Action = "all",

    [Parameter()]
    [int]$Jobs = 0,

    [Parameter()]
    [ValidateSet("", "x86_64", "arm64")]
    [string]$Arch = ""
)

$ErrorActionPreference = "Stop"

$GodotRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$WorkspaceRoot = (Resolve-Path (Join-Path $GodotRoot "..")).Path
$BinDir = Join-Path $GodotRoot "bin"

function Die([string]$Message) {
    [Console]::Error.WriteLine("[build_double] ERROR: $Message")
    exit 1
}

function Write-Info([string]$Message) {
    Write-Host "[build_double] $Message"
}

function Get-HostArch {
    $a = $env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) {
        $a = $env:PROCESSOR_ARCHITEW6432
    }
    switch -Regex ($a) {
        "ARM64|arm64" { return "arm64" }
        "AMD64|amd64|x86_64" { return "x86_64" }
        default { Die "unsupported host arch: PROCESSOR_ARCHITECTURE='$($env:PROCESSOR_ARCHITECTURE)'" }
    }
}

function Resolve-Jobs {
    if ($Jobs -gt 0) {
        return $Jobs
    }
    $n = 0
    if ($env:NUMBER_OF_PROCESSORS -and [int]::TryParse($env:NUMBER_OF_PROCESSORS, [ref]$n) -and $n -gt 0) {
        return $n
    }
    return 8
}

function Find-Python {
    $candidates = @(
        "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) {
            return $c
        }
    }
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and ($cmd.Source -notmatch "WindowsApps")) {
        return $cmd.Source
    }
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) {
        return "py"
    }
    Die "Python 3 not found (install Python 3.9+ and scons: python -m pip install scons)"
}

function Invoke-SCons([string[]]$ExtraArgs) {
    $py = Find-Python
    $jobsN = Resolve-Jobs
    $archN = if ($Arch) { $Arch } else { Get-HostArch }
    $args = @(
        "-m", "SCons",
        "platform=windows",
        "precision=double",
        "arch=$archN",
        "d3d12=yes",
        "angle=yes",
        "-j$jobsN"
    ) + $ExtraArgs
    Write-Info "scons $($args -join ' ')  (cwd=$GodotRoot)"
    Push-Location $GodotRoot
    try {
        & $py @args
        if ($LASTEXITCODE -ne 0) {
            Die "scons failed with exit $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }
}

function Get-InstallDir {
    $archN = if ($Arch) { $Arch } else { Get-HostArch }
    return (Join-Path $WorkspaceRoot "godot-bin\double\windows\$archN")
}

function Copy-One([string]$From, [string]$To) {
    if (-not (Test-Path -LiteralPath $From)) {
        Die "missing build artifact: $From"
    }
    $destDir = Split-Path -Parent $To
    if (-not (Test-Path -LiteralPath $destDir)) {
        New-Item -ItemType Directory -Force -Path $destDir | Out-Null
    }
    Copy-Item -LiteralPath $From -Destination $To -Force
    $mb = [math]::Round((Get-Item -LiteralPath $To).Length / 1MB, 1)
    Write-Info "install $To ($mb MB)"
}

function Install-Editor {
    $archN = if ($Arch) { $Arch } else { Get-HostArch }
    $dest = Get-InstallDir
    Copy-One (Join-Path $BinDir "godot.windows.editor.double.$archN.exe") (Join-Path $dest "godot.exe")
    $console = Join-Path $BinDir "godot.windows.editor.double.$archN.console.exe"
    if (Test-Path -LiteralPath $console) {
        Copy-One $console (Join-Path $dest "godot_console.exe")
    }
    foreach ($dll in @("D3D12Core.dll", "d3d12SDKLayers.dll")) {
        $src = Join-Path $BinDir $dll
        if (Test-Path -LiteralPath $src) {
            Copy-One $src (Join-Path $dest $dll)
        }
    }
}

function Install-Template {
    $archN = if ($Arch) { $Arch } else { Get-HostArch }
    $dest = Get-InstallDir
    Copy-One (Join-Path $BinDir "godot.windows.template_release.double.$archN.exe") (Join-Path $dest "godot_template_release.exe")
    $console = Join-Path $BinDir "godot.windows.template_release.double.$archN.console.exe"
    if (Test-Path -LiteralPath $console) {
        Copy-One $console (Join-Path $dest "godot_template_release_console.exe")
    }
    foreach ($dll in @("D3D12Core.dll", "d3d12SDKLayers.dll")) {
        $src = Join-Path $BinDir $dll
        if (Test-Path -LiteralPath $src) {
            Copy-One $src (Join-Path $dest $dll)
        }
    }
}

function Install-TemplateDebug {
    $archN = if ($Arch) { $Arch } else { Get-HostArch }
    $dest = Get-InstallDir
    Copy-One (Join-Path $BinDir "godot.windows.template_debug.double.$archN.exe") (Join-Path $dest "godot_template_debug.exe")
    $console = Join-Path $BinDir "godot.windows.template_debug.double.$archN.console.exe"
    if (Test-Path -LiteralPath $console) {
        Copy-One $console (Join-Path $dest "godot_template_debug_console.exe")
    }
    foreach ($dll in @("D3D12Core.dll", "d3d12SDKLayers.dll")) {
        $src = Join-Path $BinDir $dll
        if (Test-Path -LiteralPath $src) {
            Copy-One $src (Join-Path $dest $dll)
        }
    }
}

function Install-AllPresent {
    $archN = if ($Arch) { $Arch } else { Get-HostArch }
    $editor = Join-Path $BinDir "godot.windows.editor.double.$archN.exe"
    $tpl = Join-Path $BinDir "godot.windows.template_release.double.$archN.exe"
    $tplDbg = Join-Path $BinDir "godot.windows.template_debug.double.$archN.exe"
    $any = $false
    if (Test-Path -LiteralPath $editor) {
        Install-Editor
        $any = $true
    }
    if (Test-Path -LiteralPath $tpl) {
        Install-Template
        $any = $true
    }
    if (Test-Path -LiteralPath $tplDbg) {
        Install-TemplateDebug
        $any = $true
    }
    if (-not $any) {
        Die "nothing to install under $BinDir for arch=$archN (build editor/template first)"
    }
}

function Install-Deps {
    $py = Find-Python
    Write-Info "install accesskit / d3d12 / angle via official misc/scripts"
    Push-Location $GodotRoot
    try {
        & $py "misc\scripts\install_accesskit.py"
        if ($LASTEXITCODE -ne 0) { Die "install_accesskit.py failed" }
        & $py "misc\scripts\install_d3d12_sdk_windows.py"
        if ($LASTEXITCODE -ne 0) { Die "install_d3d12_sdk_windows.py failed" }
        & $py "misc\scripts\install_angle.py"
        if ($LASTEXITCODE -ne 0) { Die "install_angle.py failed" }
    } finally {
        Pop-Location
    }
    Write-Info "deps installed under $env:LOCALAPPDATA\Godot\build_deps"
}

Write-Info "action=$Action jobs=$(Resolve-Jobs) arch=$(if ($Arch) { $Arch } else { Get-HostArch })"

switch ($Action) {
    "deps" {
        Install-Deps
    }
    "editor" {
        Invoke-SCons @("target=editor")
        Install-Editor
    }
    "template" {
        Invoke-SCons @("target=template_release")
        Install-Template
    }
    "template-debug" {
        Invoke-SCons @("target=template_debug")
        Install-TemplateDebug
    }
    "all" {
        Invoke-SCons @("target=editor")
        Invoke-SCons @("target=template_release")
        Invoke-SCons @("target=template_debug")
        Install-Editor
        Install-Template
        Install-TemplateDebug
    }
    "install" {
        Install-AllPresent
    }
    "clean" {
        Invoke-SCons @("--clean", "target=editor")
        Invoke-SCons @("--clean", "target=template_release")
        Invoke-SCons @("--clean", "target=template_debug")
    }
}

Write-Info "done ($Action)"
