[CmdletBinding()]
param(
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
$serverRoot = Join-Path $repoRoot 'server'
$outputRoot = Resolve-FullPath $OutputRoot
$targetDir = Join-Path $outputRoot 'server'
$targetPath = Join-Path $targetDir 'lenswebaudit_server.exe'

if ($Clean -and (Test-Path $targetDir)) {
  Remove-Item -Recurse -Force $targetDir
}

New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

Push-Location $serverRoot
try {
  & go build -o $targetPath ./cmd/lenswebaudit-server
  if ($LASTEXITCODE -ne 0) {
    throw "go build failed with exit code $LASTEXITCODE"
  }
}
finally {
  Pop-Location
}

Write-Host "Server artifact: $targetPath"
