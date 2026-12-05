# Builds ZeroHook.exe from ZeroHook.ps1 and launcher\ZeroHookLauncher.cs: windowed (no console), asks for admin
# rights, native 64-bit (x64), STA for WPF, standard .NET resources, and version info read from $AppVersion in
# ZeroHook.ps1. Uses modern Roslyn (.NET SDK csc.dll / Visual Studio csc.exe) when installed so the exe gets modern
# PE headers (Subsystem 6.0, High-Entropy ASLR, deterministic build), falling back to Windows' built-in .NET 4.x
# csc.exe if no .NET SDK is present (unless -RequireRoslyn is passed).
#
# Run from this folder:  powershell -NoProfile -ExecutionPolicy Bypass -File .\Build-ZeroHook.ps1
# Or double-click Build-ZeroHook.cmd.
param(
    [string]$OutputFile = (Join-Path $PSScriptRoot "ZeroHook.exe"),
    [switch]$RequireRoslyn
)

$ErrorActionPreference = "Stop"

$scriptFile   = Join-Path $PSScriptRoot "ZeroHook.ps1"
$launcherCs   = Join-Path $PSScriptRoot "launcher\ZeroHookLauncher.cs"
$manifestFile = Join-Path $PSScriptRoot "launcher\ZeroHook.manifest"
$iconFile     = Join-Path $PSScriptRoot "assets\ZeroHook.ico"

$fxDir    = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319"
$legacyCsc = Join-Path $fxDir "csc.exe"
$wpfDir   = Join-Path $fxDir "WPF"
$refs = @(
    (Join-Path $fxDir "mscorlib.dll"),
    (Join-Path $fxDir "System.dll"),
    (Join-Path $fxDir "System.Core.dll"),
    (Join-Path $fxDir "System.Xaml.dll"),
    (Join-Path $wpfDir "PresentationFramework.dll"),
    (Join-Path $wpfDir "PresentationCore.dll"),
    (Join-Path $wpfDir "WindowsBase.dll"),
    ([System.Management.Automation.PowerShell].Assembly.Location)
)

foreach ($f in (@($scriptFile, $launcherCs, $manifestFile, $iconFile) + $refs)) {
    if (-not $f -or -not (Test-Path -LiteralPath $f -PathType Leaf)) {
        throw "Missing required file: $f"
    }
}

# Locate modern Roslyn compiler (.NET SDK csc.dll via dotnet, or Visual Studio MSBuild Roslyn csc.exe)
$compilerMode = $null
$compilerExe  = $null
$roslynDll    = $null
$compilerTag  = ""

$dotnetCmd = Get-Command dotnet -ErrorAction SilentlyContinue
if ($dotnetCmd -and $dotnetCmd.Source -and (Test-Path -LiteralPath $dotnetCmd.Source -PathType Leaf)) {
    $sdkRoots = @((Split-Path -Parent $dotnetCmd.Source), (Join-Path $env:ProgramFiles "dotnet")) | Select-Object -Unique
    $sdkDlls = @()
    foreach ($root in $sdkRoots) {
        $sdkDir = Join-Path $root "sdk"
        if (Test-Path -LiteralPath $sdkDir -PathType Container) {
            $sdkDlls += Get-ChildItem -LiteralPath $sdkDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $cand = Join-Path $_.FullName "Roslyn\bincore\csc.dll"
                if (Test-Path -LiteralPath $cand -PathType Leaf) {
                    $ver = [version]"0.0.0"
                    if ($_.Name -match '^(\d+\.\d+\.\d+)') { $ver = [version]$Matches[1] }
                    [PSCustomObject]@{ Path = $cand; Ver = $ver; Label = $_.Name }
                }
            }
        }
    }
    $best = $sdkDlls | Sort-Object Ver -Descending | Select-Object -First 1
    if ($best) {
        $compilerMode = "roslyn-dotnet"
        $compilerExe  = $dotnetCmd.Source
        $roslynDll    = $best.Path
        $compilerTag  = "Roslyn (.NET SDK $($best.Label))"
    }
}

if (-not $compilerMode) {
    $vsRoots = @(
        (Join-Path $env:ProgramFiles "Microsoft Visual Studio"),
        (Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio")
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) }
    foreach ($vsRoot in $vsRoots) {
        $vsCsc = Get-ChildItem -Path "$vsRoot\*\*\MSBuild\Current\Bin\Roslyn\csc.exe" -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -First 1
        if ($vsCsc) {
            $compilerMode = "roslyn-exe"
            $compilerExe  = $vsCsc.FullName
            $compilerTag  = "Roslyn (Visual Studio)"
            break
        }
    }
}

if (-not $compilerMode) {
    if ($RequireRoslyn) {
        throw "Modern Roslyn compiler (.NET SDK or Visual Studio) was not found. Install the .NET SDK or run without -RequireRoslyn to fall back to Windows' built-in csc.exe."
    }
    if (-not (Test-Path -LiteralPath $legacyCsc -PathType Leaf)) {
        throw "No C# compiler found (neither .NET SDK Roslyn nor $legacyCsc)."
    }
    Write-Warning "Roslyn (.NET SDK) not found; falling back to Windows' built-in .NET 4.x csc.exe."
    $compilerMode = "legacy-csc"
    $compilerExe  = $legacyCsc
    $compilerTag  = "Windows .NET 4.x csc.exe"
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$content = [System.IO.File]::ReadAllText($scriptFile, $utf8NoBom)
if ($content -notmatch '\$AppVersion\s*=\s*"(\d+\.\d+\.\d+)"') {
    throw "Could not find `$AppVersion in ZeroHook.ps1"
}
$version = $Matches[1]
# Optional pre-release tag ("beta1"); shown in the description and build output, not in the numeric FileVersion
$preRelease = if ($content -match '\$AppPreRelease\s*=\s*"([^"]*)"') { $Matches[1] } else { "" }
$displayVersion = if ($preRelease) { "$version $preRelease" } else { $version }
$asmVer = "$version.0"

# ZeroHook runs as administrator, so from a normal window its path can't be read; check that the
# exe can actually be replaced instead (a running copy, or an antivirus scan, keeps it locked)
if (Test-Path -LiteralPath $OutputFile) {
    try {
        $fs = [System.IO.File]::Open($OutputFile, 'Open', 'ReadWrite', 'None')
        $fs.Close()
    } catch {
        throw "$OutputFile is in use. Close ZeroHook (and any window started from it) and run the build again."
    }
    Copy-Item -LiteralPath $OutputFile -Destination "$OutputFile.bak" -Force
    Write-Host "Previous build kept as $(Split-Path -Leaf $OutputFile).bak"
} else {
    $outDir = Split-Path -Parent $OutputFile
    if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    }
}

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("ZeroHook-Build-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

try {
    $asmInfoPath = Join-Path $tempDir "AssemblyInfo.generated.cs"
    $asmInfo = @"
using System.Reflection;
using System.Resources;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;

[assembly: AssemblyTitle("ZeroHook")]
[assembly: AssemblyDescription("ZeroHook v$displayVersion - Made by: GS | Bloat & Overlay Blocker + Real-Time Game DLL Hook Detector")]
[assembly: AssemblyConfiguration("Release")]
[assembly: AssemblyCompany("GS")]
[assembly: AssemblyProduct("ZeroHook")]
[assembly: AssemblyCopyright("Copyright (C) 2026 GS-ZeroHook and contributors")]
[assembly: AssemblyVersion("$asmVer")]
[assembly: AssemblyFileVersion("$asmVer")]
[assembly: AssemblyInformationalVersion("$displayVersion")]
[assembly: NeutralResourcesLanguage("en-US")]
[assembly: ComVisible(false)]
[assembly: Guid("9e6b4f3d-4a2b-4d7c-9c8a-2f1e0d5a7b3c")]
[assembly: TargetFramework(".NETFramework,Version=v4.8", FrameworkDisplayName = ".NET Framework 4.8")]
[assembly: CompilationRelaxations(8)]
[assembly: RuntimeCompatibility(WrapNonExceptionThrows = true)]
"@
    [System.IO.File]::WriteAllText($asmInfoPath, $asmInfo, $utf8NoBom)

    # Embed ZeroHook.ps1 inside a standard .NET .resources table (read via ResourceManager)
    $resPath = Join-Path $tempDir "ZeroHook.Properties.Resources.resources"
    $rw = New-Object System.Resources.ResourceWriter($resPath)
    try {
        $rw.AddResource("MainScript", $content)
        $rw.Generate()
    } finally {
        $rw.Close()
    }

    $cscArgs = @()
    if ($compilerMode -eq "roslyn-dotnet") {
        $cscArgs += $roslynDll
    }
    $cscArgs += @(
        "/nologo",
        "/nostdlib+",
        "/noconfig",
        "/target:winexe",
        "/platform:x64",
        "/optimize+",
        "/filealign:512",
        "/debug-",
        "/out:$OutputFile",
        "/win32icon:$iconFile",
        "/win32manifest:$manifestFile",
        "/resource:$resPath,ZeroHook.Properties.Resources.resources"
    )
    if ($compilerMode -ne "legacy-csc") {
        $cscArgs += @("/langversion:7.3", "/deterministic+", "/highentropyva+", "/subsystemversion:6.00")
    }
    foreach ($r in $refs) { $cscArgs += "/reference:$r" }
    $cscArgs += @($launcherCs, $asmInfoPath)

    Write-Host "Building ZeroHook $displayVersion with $compilerTag ..."
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $compilerExe
    $psi.Arguments = ($cscArgs | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdOut = $proc.StandardOutput.ReadToEnd()
    $stdErr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()

    if ($proc.ExitCode -ne 0) {
        throw "Compiler ($compilerTag) failed (exit $($proc.ExitCode)):`n$stdOut`n$stdErr"
    }
} finally {
    Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}

$info = (Get-Item -LiteralPath $OutputFile).VersionInfo
$sizeKb = [math]::Round((Get-Item -LiteralPath $OutputFile).Length / 1KB)
Write-Host "Built $OutputFile ($sizeKb KB) | ZeroHook v$displayVersion | FileVersion $($info.FileVersion) | $compilerTag"
