<#
.SYNOPSIS
  Publish the checked Windows distribution. Only the test channel may leave draft state.
#>
param(
  [Parameter(Mandatory)] [ValidateSet('stable', 'test')] [string] $Channel,
  [Parameter(Mandatory)] [string] $Version,
  [Parameter(Mandatory)] [string] $ArtifactDirectory
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Invoke-Gh([string[]] $Arguments) {
  $result = & gh @Arguments
  if ($LASTEXITCODE -ne 0) { throw "GitHub CLI failed ($($Arguments[0]), exit $LASTEXITCODE)." }
  $result
}

$repo = if ($Channel -eq 'stable') { 'Bluetwinklez/filmcraft-releases' } else { 'Bluetwinklez/filmcraft-releases-test' }
$tag = "v$Version"
$msiName = "filmcraft-$Version-windows-x64.msi"
$assetNames = @($msiName, 'SHA256SUMS.txt')
$paths = $assetNames | ForEach-Object { Join-Path $ArtifactDirectory $_ }
$hashes = @{}
foreach ($path in $paths) {
  $hashes[[IO.Path]::GetFileName($path)] = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}
$manifest = (Get-Content -Raw -LiteralPath $paths[1]).TrimEnd("`r", "`n")
if ($manifest -cne "$($hashes[$msiName])  $msiName") { throw 'SHA256SUMS.txt does not match the staged MSI.' }
if (-not (Get-AuthenticodeSignature -LiteralPath $paths[0]).SignerCertificate) {
  throw 'Release MSI has no Authenticode signer.'
}

# List rather than GET by tag so the API includes authenticated drafts.
$ids = @(Invoke-Gh @('api', '--paginate', "repos/$repo/releases", '--jq', ".[] | select(.tag_name == `"$tag`") | .id"))
if ($ids.Count -gt 1) { throw "More than one release already uses $tag in $repo." }
if ($ids.Count -eq 0) {
  Invoke-Gh (@('release', 'create', $tag) + $paths + @('--repo', $repo, '--title', "FilmCraft Reels $tag",
    '--notes', 'Windows x64 MSI and SHA-256 checksum.', '--draft'))
  $ids = @(Invoke-Gh @('api', '--paginate', "repos/$repo/releases", '--jq', ".[] | select(.tag_name == `"$tag`") | .id"))
  if ($ids.Count -ne 1) { throw "Could not identify exactly one draft for $tag in $repo." }
}

$release = Invoke-Gh @('api', "repos/$repo/releases/$($ids[0])") | ConvertFrom-Json
if ($release.prerelease) {
  throw "Existing $tag has an incompatible release state in $repo."
}
if (@($release.assets).Count -ne $assetNames.Count) { throw "Release $tag has a different asset count." }
foreach ($name in $assetNames) {
  $asset = @($release.assets | Where-Object { $_.name -ceq $name -and $_.state -eq 'uploaded' })
  if ($asset.Count -ne 1) { throw "Release $tag is missing the uploaded asset '$name'." }
  $digestProperty = $asset[0].PSObject.Properties['digest']
  $digest = if ($digestProperty) { $digestProperty.Value }
  if (-not $digest) {
    $temporary = [IO.Path]::GetTempFileName()
    try {
      & gh api "repos/$repo/releases/assets/$($asset[0].id)" -H 'Accept: application/octet-stream' > $temporary
      if ($LASTEXITCODE -ne 0) { throw "Failed to download release asset '$name' for comparison." }
      $digest = 'sha256:' + (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash
    } finally { Remove-Item -LiteralPath $temporary -Force }
  }
  if ($digest -ine "sha256:$($hashes[$name])") {
    throw "Release $tag already contains different bytes for '$name'."
  }
}

if ($Channel -eq 'test' -and $release.draft) {
  Invoke-Gh @('api', '--method', 'PATCH', "repos/$repo/releases/$($release.id)", '-F', 'draft=false', '-f', 'make_latest=true', '--jq', '.html_url')
} else {
  Write-Output "Verified existing assets at $($release.html_url)"
}
