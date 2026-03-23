[CmdletBinding()]
param(
  [ValidateSet('Release', 'Debug', 'Profile')]
  [string]$Configuration = 'Release',
  [string]$OutputRoot = '',
  [switch]$Clean
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptRoot = $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($OutputRoot)) {
  $OutputRoot = Join-Path $scriptRoot '..\build'
}

function Resolve-FullPath {
  param([Parameter(Mandatory = $true)][string]$Path)

  return [System.IO.Path]::GetFullPath($Path)
}

function Copy-ServerBundle {
  param([Parameter(Mandatory = $true)][string]$OutputRoot)

  $resolvedOutputRoot = Resolve-FullPath $OutputRoot
  $serverSource = Join-Path $resolvedOutputRoot 'server\lenswebaudit_server.exe'
  $serverTargetDir = Join-Path $resolvedOutputRoot 'windows\data\server'
  $serverTarget = Join-Path $serverTargetDir 'lenswebaudit_server.exe'

  if (-not (Test-Path $serverSource)) {
    throw "Server artifact not found: $serverSource"
  }

  New-Item -ItemType Directory -Force -Path $serverTargetDir | Out-Null
  Copy-Item -Path $serverSource -Destination $serverTarget -Force
  Write-Host "Bundled server artifact: $serverTarget"
}

& (Join-Path $scriptRoot 'build-server.ps1') -OutputRoot $OutputRoot -Clean:$Clean
if ($LASTEXITCODE -ne 0) {
  throw "Server build failed with exit code $LASTEXITCODE"
}

& (Join-Path $scriptRoot 'build-ui-windows.ps1') -Configuration $Configuration -OutputRoot $OutputRoot -Clean:$Clean
if ($LASTEXITCODE -ne 0) {
  throw "UI build failed with exit code $LASTEXITCODE"
}

Copy-ServerBundle -OutputRoot $OutputRoot

Write-Host "Root build is ready: $([System.IO.Path]::GetFullPath($OutputRoot))"
