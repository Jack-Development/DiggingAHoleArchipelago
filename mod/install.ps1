<#
Installs UE4SS and the Archipelago mod into A Game About Digging A Hole.

  .\install.ps1                          finds the game through Steam
  .\install.ps1 -GamePath "D:\...\A Game About Digging A Hole"

UE4SS is downloaded from its official GitHub release and checked against a known hash.
If UE4SS is already there, only the mod is updated.
#>
param([string]$GamePath, [string]$Ue4ssZip)
$ErrorActionPreference = 'Stop'

$Ue4ssUrl = 'https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip'
$Ue4ssHash = '251ad0d1381a241750e036f5918cbf2b5d7ec58ebc608cb2dd09d459d0c81e45'
$GameFolder = 'A Game About Digging A Hole'

function Find-Game {
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if (-not $steam) { return $null }
    $libraries = @($steam)
    $list = Join-Path $steam 'steamapps/libraryfolders.vdf'
    if (Test-Path -LiteralPath $list) {
        $libraries += [regex]::Matches((Get-Content -LiteralPath $list -Raw), '"path"\s+"([^"]+)"') |
            ForEach-Object { $_.Groups[1].Value -replace '\\\\', '\' }
    }
    foreach ($library in $libraries) {
        $path = Join-Path $library "steamapps/common/$GameFolder"
        if (Test-Path -LiteralPath $path) { return $path }
    }
}

if (-not $GamePath) { $GamePath = Find-Game }
if (-not $GamePath) { throw 'Could not find the game. Run again with -GamePath "<game folder>".' }
$bin = Join-Path $GamePath 'DiggingGame/Binaries/Win64'
if (-not (Test-Path -LiteralPath (Join-Path $bin 'DiggingGame-Win64-Shipping.exe'))) {
    throw "This does not look like the game folder: $GamePath"
}

$ue4ss = Join-Path $bin 'ue4ss'
if (Test-Path -LiteralPath (Join-Path $ue4ss 'UE4SS.dll')) {
    Write-Host 'UE4SS is already installed, leaving it as it is.'
} else {
    if ($Ue4ssZip) { $zip = $Ue4ssZip } else {
        $zip = Join-Path ([IO.Path]::GetTempPath()) 'UE4SS_v4.0.0.zip'
        Write-Host 'Downloading UE4SS 4.0.0 ...'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $Ue4ssUrl -OutFile $zip -UseBasicParsing
    }
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $Ue4ssHash) {
        throw 'The UE4SS download does not match the expected file. Nothing was installed.'
    }
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($entry in $archive.Entries) {
            if (-not $entry.Name) { continue } # a folder
            $file = Join-Path $bin $entry.FullName
            New-Item -ItemType Directory -Force -Path (Split-Path $file) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $file, $true)
        }
    } finally { $archive.Dispose() }

    # The game's version string is blank, so UE4SS is told the engine version.
    $settings = Join-Path $ue4ss 'UE4SS-settings.ini'
    $text = [IO.File]::ReadAllText($settings)
    $text = $text -replace '(?m)^MajorVersion =[^\S\r\n]*(?=\r?$)', 'MajorVersion = 5'
    $text = $text -replace '(?m)^MinorVersion =[^\S\r\n]*(?=\r?$)', 'MinorVersion = 5'
    [IO.File]::WriteAllText($settings, $text)

    # The sample mods that come with UE4SS are not needed.
    $mods = Join-Path $ue4ss 'Mods/mods.txt'
    $text = [IO.File]::ReadAllText($mods) -replace '(?m)^(\w+ : )1', '${1}0'
    [IO.File]::WriteAllText($mods, $text)
}

$target = Join-Path $ue4ss 'Mods/AGADAHArchipelago'
$config = Join-Path $target 'Scripts/config.lua'
$keep = if (Test-Path -LiteralPath $config) { [IO.File]::ReadAllText($config) } else { $null }
New-Item -ItemType Directory -Force -Path $target | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot 'AGADAHArchipelago/*') -Destination $target -Recurse -Force
if ($keep) { [IO.File]::WriteAllText($config, $keep) } # keep the player's settings
Write-Host "Installed to $target"
