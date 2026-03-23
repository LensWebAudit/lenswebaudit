[CmdletBinding()]
param(
  [ValidateSet('Release', 'Debug', 'Profile')]
  [string]$Configuration = 'Release',
  [string]$OutputRoot = '',
  [switch]$Clean
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($OutputRoot)) {
  $OutputRoot = Join-Path $PSScriptRoot '..\build'
}

function Resolve-FullPath {
  param([Parameter(Mandatory = $true)][string]$Path)

  return [System.IO.Path]::GetFullPath($Path)
}

$repoRoot = Resolve-FullPath (Join-Path $PSScriptRoot '..')
$uiRoot = Join-Path $repoRoot 'ui'
$outputRoot = Resolve-FullPath $OutputRoot
$targetDir = Join-Path $outputRoot 'windows'

$buildFlag = switch ($Configuration) {
  'Debug' { '--debug' }
  'Profile' { '--profile' }
  default { '--release' }
}

Push-Location $uiRoot
try {
  if ($Clean) {
    & flutter clean
    if ($LASTEXITCODE -ne 0) {
      throw "flutter clean failed with exit code $LASTEXITCODE"
    }
  }

  & flutter pub get
  if ($LASTEXITCODE -ne 0) {
    throw "flutter pub get failed with exit code $LASTEXITCODE"
  }

  & flutter build windows $buildFlag
  if ($LASTEXITCODE -ne 0) {
    throw "flutter build windows failed with exit code $LASTEXITCODE"
  }
}
finally {
  Pop-Location
}

$sourceDir = Join-Path $uiRoot "build\windows\x64\runner\$Configuration"
if (-not (Test-Path $sourceDir)) {
  throw "Flutter output directory not found: $sourceDir"
}

if (Test-Path $targetDir) {
  Remove-Item -Recurse -Force $targetDir
}

New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
Copy-Item -Path (Join-Path $sourceDir '*') -Destination $targetDir -Recurse -Force

Write-Host "Windows UI artifact: $targetDir"
