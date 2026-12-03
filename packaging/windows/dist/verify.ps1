<#
.SYNOPSIS
  Validate the workspace version and ref, and optionally verify an MSI without installing it.
#>
param(
  [string] $Ref,
  [string] $MsiPath,
  [string] $CargoManifest = (Join-Path $PSScriptRoot '../../../Cargo.toml')
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$manifest = Get-Content -Raw -LiteralPath $CargoManifest
$workspacePackage = [regex]::Match($manifest, '(?ms)^\[workspace\.package\][ \t]*\r?\n(.*?)(?=^\[|\z)')
$assignment = [regex]::Match($workspacePackage.Groups[1].Value, '(?m)^[ \t]*version[ \t]*=[ \t]*"([^"]+)"')
$version = $assignment.Groups[1].Value
$numeric = [regex]::Match($version, '\A(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,4})\z')
if (-not $numeric.Success -or [int]$numeric.Groups[1].Value -gt 255 -or
    [int]$numeric.Groups[2].Value -gt 255 -or [int]$numeric.Groups[3].Value -gt 65535) {
  throw "Cargo.toml workspace version '$version' must be a stable MSI version (0–255.0–255.0–65535)."
}
if ($Ref.StartsWith('refs/tags/') -and $Ref -cne "refs/tags/dist-v$version") {
  throw "Tag '$Ref' does not match Cargo.toml version '$version' (expected dist-v$version)."
}

if ($MsiPath) {
  $path = (Resolve-Path -LiteralPath $MsiPath).Path
  if ([IO.Path]::GetFileName($path) -cne "filmcraft-$version-windows-x64.msi") {
    throw "Invalid MSI filename. Expected filmcraft-$version-windows-x64.msi."
  }

  $installer = $database = $view = $null
  $properties = @{}
  try {
    $installer = New-Object -ComObject WindowsInstaller.Installer
    $database = $installer.OpenDatabase($path, 0)
    $view = $database.OpenView('SELECT `Property`, `Value` FROM `Property`')
    [void]$view.Execute()
    while ($null -ne ($record = $view.Fetch())) {
      try {
        $type = $record.GetType()
        $name = $type.InvokeMember('StringData', 'GetProperty', $null, $record, @(1))
        $properties[$name] = $type.InvokeMember('StringData', 'GetProperty', $null, $record, @(2))
      } finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($record) }
    }
  } finally {
    if ($view) {
      try { [void]$view.Close() }
      finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($view) }
    }
    if ($database) { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($database) }
    if ($installer) { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($installer) }
  }

  if ($properties['ProductVersion'] -cne $version) {
    throw "MSI ProductVersion '$($properties['ProductVersion'])' does not match Cargo.toml version '$version'."
  }
  $expectedUpgradeCode = 'C35F047B-E64A-4D1E-82B0-8679484A5457'
  if ([string]$properties['UpgradeCode'] -ine "{$expectedUpgradeCode}") {
    throw "MSI UpgradeCode '$($properties['UpgradeCode'])' does not match '{$expectedUpgradeCode}'."
  }
}

$version
