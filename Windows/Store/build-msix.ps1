# Builds the Microsoft Store package: Triage (STORE flavor) for each architecture, an .msixbundle, and the
# Triage-Store.msixupload Partner Center takes. Unsigned: the Store signs it. Runs on Windows with the .NET 8 SDK,
# the Windows SDK (MakeAppx, MakePri, SignTool) and Python with Pillow.
#
#   ./Windows/Store/build-msix.ps1 -Version 1.2.0                 # x64 + arm64, into ./msix
#   ./Windows/Store/build-msix.ps1 -Version 1.2.0 -TestSign       # also a self-signed copy to sideload (see Store/LISTING.md)
param(
    [Parameter(Mandatory)] [string] $Version,          # A.B.C; the package gets A.B.C.0 (the Store keeps the last part)
    [string[]] $Arch = @('x64', 'arm64'),
    [string] $Out = 'msix',
    [switch] $TestSign,
    [string] $Revision = ''
)
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$parts = ($Version -split '[.+-]')[0..2] | ForEach-Object { if ($_ -match '^\d+$') { $_ } else { '0' } }
while ($parts.Count -lt 3) { $parts += '0' }
$v3 = $parts -join '.'
$v4 = "$v3.0"
$store = Get-Content (Join-Path $PSScriptRoot 'store.json') -Raw | ConvertFrom-Json
Write-Host "Triage $v4 for the Store as '$($store.PublisherDisplayName)' ($($store.Name)), $($Arch -join ' + ')"

# the newest Windows SDK that has the packaging tools
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*" -Directory | Sort-Object { [version]$_.Name } -Descending |
    ForEach-Object { Join-Path $_.FullName 'x64' } | Where-Object { Test-Path (Join-Path $_ 'makeappx.exe') } | Select-Object -First 1
if (-not $sdk) { throw "No Windows SDK with makeappx.exe found" }
Write-Host "Windows SDK tools: $sdk"
$makeappx = Join-Path $sdk 'makeappx.exe'; $makepri = Join-Path $sdk 'makepri.exe'; $signtool = Join-Path $sdk 'signtool.exe'
function Run([string] $exe, [string[]] $a) { & $exe @a; if ($LASTEXITCODE -ne 0) { throw "$(Split-Path $exe -Leaf) failed ($LASTEXITCODE)" } }

$work = Join-Path $root 'obj-msix'
Remove-Item -Recurse -Force $work, $Out -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $work, $Out, "$work\pkgs" | Out-Null
$Out = Resolve-Path $Out

# visual assets and resources.pri (made once from the assets and the manifest; the same for every architecture)
$pri = Join-Path $work 'pri'
& python (Join-Path $PSScriptRoot 'make-assets.py') $pri; if ($LASTEXITCODE -ne 0) { throw "make-assets.py failed" }
$template = Get-Content (Join-Path $PSScriptRoot 'Package.appxmanifest') -Raw
function Manifest([string] $arch) {
    $template.Replace('$NAME$', $store.Name).Replace('$PUBLISHER$', $store.Publisher).Replace('$VERSION$', $v4).Replace('$ARCH$', $arch).
        Replace('$PUBLISHERDISPLAYNAME$', [Security.SecurityElement]::Escape($store.PublisherDisplayName))
}
Set-Content -Encoding utf8 "$pri\AppxManifest.xml" (Manifest $Arch[0])
Run $makepri @('createconfig', '/cf', "$work\priconfig.xml", '/dq', 'en-US', '/pv', '10.0.0', '/o')
# one resources.pri with every scale in it (the default config splits scales into resource packs this bundle doesn't make)
$cfg = [xml](Get-Content "$work\priconfig.xml" -Raw)
foreach ($n in @($cfg.SelectNodes('//packaging'))) { [void]$n.ParentNode.RemoveChild($n) }
$cfg.Save("$work\priconfig.xml")
Run $makepri @('new', '/pr', $pri, '/cf', "$work\priconfig.xml", '/mn', "$pri\AppxManifest.xml", '/of', "$work\resources.pri", '/o')

foreach ($a in $Arch) {
    $dir = Join-Path $work $a
    $publish = @('publish', "$root\Windows\Triage.App\Triage.App.csproj", '-c', 'Release', '-r', "win-$a", '--self-contained', 'true',
        '-p:PublishSingleFile=true', '-p:IncludeNativeLibrariesForSelfExtract=false', '-p:TriageStore=true', "-p:Version=$v3", '-o', $dir)
    if ($Revision) { $publish += "-p:SourceRevisionId=$Revision" }
    Run dotnet $publish
    Get-ChildItem $dir -Filter *.pdb | Remove-Item
    Copy-Item -Recurse "$pri\Assets" "$dir\Assets"
    Copy-Item "$work\resources.pri" "$dir\resources.pri"
    Set-Content -Encoding utf8 "$dir\AppxManifest.xml" (Manifest $a)
    Run $makeappx @('pack', '/d', $dir, '/p', "$work\pkgs\Triage_${v4}_$a.msix", '/o')
}

$bundle = Join-Path $Out "Triage_$v4.msixbundle"
Run $makeappx @('bundle', '/d', "$work\pkgs", '/p', $bundle, '/bv', $v4, '/o')
# .msixupload: a zip holding the bundle, what Partner Center's Packages page wants
Compress-Archive -Path $bundle -DestinationPath "$work\upload.zip" -Force
Move-Item "$work\upload.zip" (Join-Path $Out 'Triage-Store.msixupload') -Force
"MSIX_VERSION=$v4" | Out-File -Append -Encoding utf8 ($env:GITHUB_ENV ?? "$work\env.txt")

if ($TestSign) {
    # A throwaway certificate with the Store publisher's name, only for installing on a test PC. Never uploaded.
    $cert = New-SelfSignedCertificate -Type Custom -Subject $store.Publisher -KeyUsage DigitalSignature -FriendlyName 'Triage Store test (throwaway)' `
        -CertStoreLocation 'Cert:\CurrentUser\My' -NotAfter (Get-Date).AddDays(30) `
        -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
    $pfxPass = ConvertTo-SecureString -String 'triage-test' -Force -AsPlainText
    Export-PfxCertificate -Cert $cert -FilePath "$work\test.pfx" -Password $pfxPass | Out-Null
    Export-Certificate -Cert $cert -FilePath (Join-Path $Out 'Triage-Store-test.cer') | Out-Null
    New-Item -ItemType Directory -Force "$work\signed" | Out-Null
    foreach ($a in $Arch) {
        $p = "$work\signed\Triage_${v4}_$a.msix"
        Copy-Item "$work\pkgs\Triage_${v4}_$a.msix" $p
        Run $signtool @('sign', '/fd', 'SHA256', '/f', "$work\test.pfx", '/p', 'triage-test', $p)
    }
    $signed = Join-Path $Out 'Triage-Store-test.msixbundle'
    Run $makeappx @('bundle', '/d', "$work\signed", '/p', $signed, '/bv', $v4, '/o')
    Run $signtool @('sign', '/fd', 'SHA256', '/f', "$work\test.pfx", '/p', 'triage-test', $signed)
    Remove-Item "Cert:\CurrentUser\My\$($cert.Thumbprint)"
    Write-Host "Test-signed: $signed (trust Triage-Store-test.cer first)"
}
Get-ChildItem $Out | Select-Object Name, Length | Format-Table | Out-String | Write-Host
