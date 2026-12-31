# Tess.Sqlite L2 plugin .tlb build script (tessc 0.6.29+)
#
# Usage (Windows PowerShell 5.1 / PowerShell 7+; other platforms may use pwsh):
#   powershell -File build.ps1 [-SourceDir src/sqlite] [-OutputDir dist] [-Platform win|posix]
#
# Reads the version from `[package].version` in tess.toml and compiles
# <SourceDir>/tess.sqlite.tess into <OutputDir>/tess.sqlite.<version>.tlb.
# Any failure aborts the build.
#
# Platform backends:
#   - win   : build directly from <SourceDir>/tess.sqlite.tess (imports win.tess).
#   - posix : stage sources in a temp directory, replace win.tess with posix.tess,
#             swap the package_platform literal to posix-x64, and build there.
#             Nothing is written into the repository (staging is removed in `finally`).

param(
    [string]$SourceDir = "src/sqlite",
    [string]$OutputDir = "dist",
    [ValidateSet("win", "posix")]
    [string]$Platform = $(if ($env:OS -eq "Windows_NT") { "win" } else { "posix" })
)

function Show-Step([string]$Command) {
    Write-Host "> $Command"
}

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path $PSScriptRoot).Path
if (-not [System.IO.Path]::IsPathRooted($SourceDir)) {
    $SourceDir = Join-Path $RepoRoot $SourceDir
}
if (-not [System.IO.Path]::IsPathRooted($OutputDir)) {
    $OutputDir = Join-Path $RepoRoot $OutputDir
}

Show-Step "Get-Command tessc -ErrorAction SilentlyContinue"
if ($null -eq (Get-Command tessc -ErrorAction SilentlyContinue)) {
    throw "tessc not found in PATH"
}

$Manifest = Join-Path $RepoRoot "tess.toml"
Show-Step "Test-Path `"$Manifest`""
if (-not (Test-Path $Manifest)) {
    throw "manifest not found: $Manifest"
}
Show-Step "Get-Content -Raw -Encoding UTF8 `"$Manifest`""
$ManifestText = Get-Content -Raw -Encoding UTF8 $Manifest
if ($ManifestText -notmatch '(?m)^\s*version\s*=\s*"([^"]+)"\s*$') {
    throw "version not found in [package] section of $Manifest"
}
$Version = $Matches[1]

$RootSource = Join-Path $SourceDir "tess.sqlite.tess"
Show-Step "Test-Path `"$RootSource`""
if (-not (Test-Path $RootSource)) {
    throw "plugin source not found: $RootSource"
}

$Tlb = Join-Path $OutputDir "tess.sqlite.$Version.tlb"
Show-Step "New-Item -ItemType Directory -Path `"$OutputDir`" -Force"
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Get-RelativePathOrFull([string]$Root, [string]$Path) {
    $rootFull = (Resolve-Path $Root).Path.TrimEnd("\") + "\"
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    if ($pathFull.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $pathFull.Substring($rootFull.Length).Replace("\", "/")
    }
    return $pathFull
}

if ($Platform -eq "win") {
    # tessc matches --plugin-mode inputs against the manifest, so use repo-relative paths.
    $SourceRel = Get-RelativePathOrFull $RepoRoot $RootSource
    $TlbRel = Get-RelativePathOrFull $RepoRoot $Tlb
    if (Test-Path $Tlb) {
        Show-Step "Remove-Item -Force `"$Tlb`""
        Remove-Item -Force $Tlb
    }
    Show-Step "Push-Location `"$RepoRoot`""
    Push-Location $RepoRoot
    try {
        Show-Step "tessc build --plugin-mode=dynamic -o `"$TlbRel`" `"$SourceRel`""
        & tessc build --plugin-mode=dynamic -o $TlbRel $SourceRel
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $Tlb)) {
            throw "tessc build --plugin-mode=dynamic failed"
        }
    } finally {
        Show-Step "Pop-Location"
        Pop-Location
    }
} else {
    $Stage = Join-Path ([System.IO.Path]::GetTempPath()) ("tess-sqlite-plugin-" + [System.Guid]::NewGuid().ToString("N"))
    $StageSrc = Join-Path $Stage "src/sqlite"
    Show-Step "New-Item -ItemType Directory -Path `"$StageSrc`" -Force"
    New-Item -ItemType Directory -Path $StageSrc -Force | Out-Null
    try {
        Show-Step "Copy-Item `"$SourceDir/*.tess`" `"$StageSrc`""
        Copy-Item (Join-Path $SourceDir "*.tess") $StageSrc

        # Swap the platform backend and the package_platform literal.
        $StageWin = Join-Path $StageSrc "win.tess"
        $StagePosix = Join-Path $StageSrc "posix.tess"
        Show-Step "Copy-Item `"$StagePosix`" `"$StageWin`" -Force"
        Copy-Item $StagePosix $StageWin -Force
        $StagedRoot = Join-Path $StageSrc "tess.sqlite.tess"
        Show-Step "[System.IO.File]::ReadAllText(`"$StagedRoot`").Replace('return `"win-x64`";', 'return `"posix-x64`";')"
        $StagedText = [System.IO.File]::ReadAllText($StagedRoot)
        $StagedText = $StagedText.Replace('return "win-x64";', 'return "posix-x64";')
        [System.IO.File]::WriteAllText($StagedRoot, $StagedText, $Utf8NoBom)

        $StagedManifestPath = Join-Path $Stage "tess.toml"
        Show-Step "[System.IO.File]::WriteAllText(`"$StagedManifestPath`", <manifest with posix tlb>, UTF8NoBOM)"
        $StagedManifest = $ManifestText.Replace("dist/tess.sqlite.$Version.tlb", "out/tess.sqlite.$Version.tlb")
        [System.IO.File]::WriteAllText($StagedManifestPath, $StagedManifest, $Utf8NoBom)

        $StagedTlb = Join-Path $Stage "out/tess.sqlite.$Version.tlb"
        Show-Step "Push-Location `"$Stage`""
        Push-Location $Stage
        try {
            Show-Step "tessc build --plugin-mode=dynamic -o `"out/tess.sqlite.$Version.tlb`" `"src/sqlite/tess.sqlite.tess`""
            & tessc build --plugin-mode=dynamic -o "out/tess.sqlite.$Version.tlb" "src/sqlite/tess.sqlite.tess"
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path $StagedTlb)) {
                throw "tessc build --plugin-mode=dynamic failed"
            }
        } finally {
            Show-Step "Pop-Location"
            Pop-Location
        }

        if (Test-Path $Tlb) {
            Show-Step "Remove-Item -Force `"$Tlb`""
            Remove-Item -Force $Tlb
        }
        Show-Step "Copy-Item `"$StagedTlb`" `"$Tlb`""
        Copy-Item $StagedTlb $Tlb
    } finally {
        if (Test-Path $Stage) {
            Show-Step "Remove-Item -Recurse -Force `"$Stage`""
            Remove-Item -Recurse -Force $Stage
        }
    }
}

Write-Host "Tess.Sqlite L2 plugin .tlb built"
Write-Host "  platform : $Platform"
Write-Host "  version  : $Version"
Write-Host "  tlb      : $Tlb"
Write-Host "  size     : $((Get-Item $Tlb).Length) bytes"
