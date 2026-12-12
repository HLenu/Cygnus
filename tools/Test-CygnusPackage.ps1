# SPDX-License-Identifier: MIT
# Validate the contents of a local Cygnus HAP or a single-module APP. This does not validate signatures.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Path,
    [Parameter(Mandatory)][ValidateSet('release', 'debug')][string]$Mode
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Read-CygnusZipText([IO.Compression.ZipArchive]$Archive, [string]$Name) {
    $entry = $Archive.GetEntry($Name)
    if ($null -eq $entry) { throw "Missing archive entry $Name" }
    $reader = [IO.StreamReader]::new($entry.Open())
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}

function Test-CygnusArchiveEntries([IO.Compression.ZipArchive]$Archive) {
    foreach ($entry in $Archive.Entries) {
        if ($entry.FullName -match '(^|/)(signature|material|tests|\.build|node_modules)/|\.(p12|pfx|jks|dpapi|p7b|pem|key|cer|csr|so|dll|har|log)$|agconnect-services\.json|(?:list|filters?|rules?)\.txt$|device-fixture|viapad\.svg') {
            throw "Unwanted file in package $($entry.FullName)"
        }
        if ($Mode -eq 'release' -and $entry.FullName -match '\.map$') {
            throw "Found debug map in release $($entry.FullName)"
        }
    }
}

function Assert-CygnusReleaseDevices($Devices, [string]$Location) {
    if ($Mode -eq 'release' -and (@($Devices).Count -ne 1 -or $Devices[0] -cne 'tablet')) {
        throw "The first release must target only tablet in $Location"
    }
}

$profile = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../AppScope/app.json5') -Encoding UTF8 |
    Where-Object { $_ -notmatch '^\s*//' } | ConvertFrom-Json
$file = Get-Item -LiteralPath $Path
if ($file.Extension -notin @('.app', '.hap')) { throw 'Expected a HAP or APP' }
$outer = [IO.Compression.ZipFile]::OpenRead($file.FullName)
$hap = $outer
$nested = $null
try {
    Test-CygnusArchiveEntries $outer
    if ($file.Extension -eq '.app') {
        $modules = @($outer.Entries | Where-Object { $_.FullName -like '*.hap' })
        if ($modules.Count -ne 1) { throw 'Expected exactly one entry HAP' }
        $pack = Read-CygnusZipText $outer 'pack.info' | ConvertFrom-Json
        if ($pack.summary.app.bundleName -cne $profile.app.bundleName -or
            $pack.summary.app.version.code -ne $profile.app.versionCode -or
            $pack.summary.app.version.name -cne $profile.app.versionName -or
            @($pack.summary.modules).Count -ne 1 -or @($pack.packages).Count -ne 1) { throw 'APP manifest mismatch' }
        Assert-CygnusReleaseDevices $pack.summary.modules[0].deviceType 'pack.info summary'
        Assert-CygnusReleaseDevices $pack.packages[0].deviceType 'pack.info packages'
        $nested = $modules[0].Open()
        $hap = [IO.Compression.ZipArchive]::new($nested, [IO.Compression.ZipArchiveMode]::Read)
        Test-CygnusArchiveEntries $hap
    }
    $manifest = Read-CygnusZipText $hap 'module.json' | ConvertFrom-Json
    $app = $manifest.app
    $module = $manifest.module
    if ($app.bundleName -cne $profile.app.bundleName -or
        $app.versionCode -ne $profile.app.versionCode -or $app.versionName -ne $profile.app.versionName) {
        throw 'Bundle or version mismatch'
    }
    if ($app.buildMode -ne $Mode -or $app.debug -ne ($Mode -eq 'debug')) { throw 'Build mode mismatch' }
    if ($app.minAPIVersion -ne 50003015 -or $app.targetAPIVersion -ne 260000026) { throw 'Unexpected API version' }
    if ($module.name -ne 'pad' -or $module.type -ne 'entry' -or $module.mainElement -ne 'MainAbility' -or
        'tablet' -notin $module.deviceTypes) { throw 'Unexpected module or device configuration' }
    Assert-CygnusReleaseDevices $module.deviceTypes 'module.json'
    if (@($module.requestPermissions).Count -ne 1 -or
        $module.requestPermissions[0].name -cne 'ohos.permission.INTERNET') { throw 'Unexpected permissions' }
    foreach ($name in @('resources/base/media/cygnus.jpg','resources/rawfile/LICENSE.txt','ets/modules.abc')) {
        if ($hap.GetEntry($name).Length -le 0) { throw "Missing or empty $name" }
    }
    # DevEco resizes and recompresses the launcher image. Compare the decoded artwork, not JPEG bytes.
    Add-Type -AssemblyName System.Drawing
    $icon = $hap.GetEntry('resources/base/media/cygnus.jpg').Open()
    $ref = $null
    $bitmap = $null
    try {
        $ref = [Drawing.Bitmap]::new((Join-Path $PSScriptRoot '../AppScope/resources/base/media/cygnus.jpg'))
        $bitmap = [Drawing.Bitmap]::new($icon)
        if ($bitmap.Width -ne $bitmap.Height -or $bitmap.Width -lt 216) { throw 'Invalid launcher icon dimensions' }
        $delta = 0
        for ($y = 1; $y -lt 64; $y += 2) {
            for ($x = 1; $x -lt 64; $x += 2) {
                $a = $ref.GetPixel([math]::Floor($x*$ref.Width/64), [math]::Floor($y*$ref.Height/64))
                $b = $bitmap.GetPixel([math]::Floor($x*$bitmap.Width/64), [math]::Floor($y*$bitmap.Height/64))
                $delta += [math]::Abs([int]$a.R-$b.R) + [math]::Abs([int]$a.G-$b.G) + [math]::Abs([int]$a.B-$b.B)
            }
        }
        if ($delta / (32*32*3) -gt 8) { throw 'Unexpected launcher artwork' }
    } finally {
        if ($bitmap) { $bitmap.Dispose() }
        if ($ref) { $ref.Dispose() }
        $icon.Dispose()
    }
    $license = Read-CygnusZipText $hap 'resources/rawfile/LICENSE.txt'
    $texts = foreach ($pathName in @('LICENSE', 'LICENSES/Cygnus-Icon.txt', 'LICENSES/ISC.txt', 'LICENSES/Apache-2.0.txt')) {
        $source = Get-Content -LiteralPath (Join-Path $PSScriptRoot "../$pathName") -Encoding UTF8 -Raw
        $source.Replace("`r`n", "`n").TrimEnd()
    }
    $license = $license.Replace("`r`n", "`n").TrimEnd()
    if (-not $license.Contains('OpenHarmony applications_browser (da5725e)') -or
        -not $license.EndsWith(($texts -join "`n`n"), [StringComparison]::Ordinal)) {
        throw 'Missing or altered Cygnus attribution, MIT, icon terms, ISC or Apache 2.0 text'
    }
    [PSCustomObject]@{
        File = $file.Name
        Bytes = $file.Length
        SHA256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        Bundle = $app.bundleName
        Version = $app.versionName
        Mode = $app.buildMode
        Devices = $module.deviceTypes -join ','
        Permission = $module.requestPermissions[0].name
    }
} finally {
    if ($hap -ne $outer) { $hap.Dispose() }
    if ($null -ne $nested) { $nested.Dispose() }
    $outer.Dispose()
}
