<#
.SYNOPSIS
  Package the prebuilt Windows binaries, sign for the requested channel and stage the MSI.
#>
param(
  [Parameter(Mandatory)] [ValidateSet('stable', 'test')] [string] $Channel,
  [Parameter(Mandatory)] [string] $Version,
  [string] $Ref
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Assert-Signature([string] $Path, [string] $ExpectedThumbprint) {
  $signature = Get-AuthenticodeSignature -LiteralPath $Path
  if ($signature.Status -ne 'Valid' -or -not $signature.SignerCertificate -or
      ($ExpectedThumbprint -and $signature.SignerCertificate.Thumbprint -ne $ExpectedThumbprint)) {
    throw "Unexpected Authenticode signature on $([IO.Path]::GetFileName($Path))."
  }
}

function Invoke-TestSigning([string[]] $Paths, [string] $Thumbprint) {
  & $signTool sign /fd SHA256 /sha1 $Thumbprint /s My /d 'FilmCraft Reels Test' @Paths
  if ($LASTEXITCODE -ne 0) { throw 'Test Authenticode signing failed.' }
  foreach ($path in $Paths) { Assert-Signature $path $Thumbprint }
}

$verifiedVersion = & (Join-Path $PSScriptRoot 'verify.ps1') -Ref $Ref
if ($Version -cne $verifiedVersion -or $env:FILMCRAFT_VERSION -cne $verifiedVersion) {
  throw 'Build environment version does not match Cargo.toml.'
}

$msiName = "filmcraft-$Version-windows-x64.msi"
$msi = Join-Path $env:DIST $msiName
$artifact = $env:DIST_ARTIFACT
New-Item -ItemType Directory -Force -Path $artifact | Out-Null
$bin = Join-Path $env:CARGO_TARGET_DIR 'x86_64-pc-windows-msvc/release'
$package = Join-Path $PSScriptRoot '../package.ps1'
$testCert = $null
$rootPath = $null
$signed = $Channel -eq 'test' -or [bool]$env:WINDOWS_CERTIFICATE

try {
  if ($Channel -eq 'test') {
    if ($env:WINDOWS_CERTIFICATE -or $env:WINDOWS_CERTIFICATE_PASSWORD) {
      throw 'Production signing credentials must not be present in the test channel.'
    }
    $kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10/bin'
    $signTool = Get-ChildItem -LiteralPath $kits -Filter signtool.exe -Recurse -File |
      Where-Object { $_.Directory.Name -eq 'x64' } |
      Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
    if (-not $signTool) { throw 'Could not find x64 SignTool in the Windows SDK.' }
    $testCert = New-SelfSignedCertificate -Subject 'CN=FilmCraft Reels Test, O=Bluetwinklez' `
      -Type CodeSigningCert -CertStoreLocation 'Cert:\CurrentUser\My' -HashAlgorithm SHA256 `
      -KeyExportPolicy NonExportable -NotAfter (Get-Date).AddDays(30)
    $cer = Join-Path $artifact 'filmcraft-test-signing.cer'
    Export-Certificate -Cert $testCert -FilePath $cer | Out-Null
    $rootPath = "Cert:\CurrentUser\Root\$($testCert.Thumbprint)"
    Import-Certificate -FilePath $cer -CertStoreLocation 'Cert:\CurrentUser\Root' | Out-Null
    Invoke-TestSigning -Paths @((Join-Path $bin 'filmcraft.exe'), (Join-Path $bin 'filmcraft-cli.exe')) -Thumbprint $testCert.Thumbprint
  }

  # The existing packager checks PE architecture, creates the real MSI, and signs the
  # staged EXEs before embedding them in the MSI when stable credentials are present.
  & $package -Arch x64 -SkipBuild

  if ($Channel -eq 'test') {
    Invoke-TestSigning -Paths @($msi) -Thumbprint $testCert.Thumbprint
  } elseif ($signed) {
    $stage = Join-Path $env:CARGO_TARGET_DIR 'windows-package/x64'
    Assert-Signature (Join-Path $stage 'filmcraft.exe')
    Assert-Signature (Join-Path $stage 'filmcraft-cli.exe')
    Assert-Signature $msi
  }

  & (Join-Path $PSScriptRoot 'verify.ps1') -Ref $Ref -MsiPath $msi | Out-Null
} finally {
  if ($testCert) {
    try { Remove-Item -LiteralPath "Cert:\CurrentUser\My\$($testCert.Thumbprint)" -DeleteKey }
    finally {
      if ($rootPath -and (Test-Path -LiteralPath $rootPath)) { Remove-Item -LiteralPath $rootPath }
    }
  }
}

if (-not $signed) {
  $msiName = "filmcraft-$Version-windows-x64-unsigned.msi"
  Write-Output '::warning::No stable certificate configured. The unsigned MSI is only an Actions artifact and cannot self-update.'
}
$destination = Join-Path $artifact $msiName
Copy-Item -LiteralPath $msi -Destination $destination
$hash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $msiName" | Set-Content -LiteralPath (Join-Path $artifact 'SHA256SUMS.txt') -Encoding ascii
"signed=$($signed.ToString().ToLowerInvariant())" >> $env:GITHUB_OUTPUT
