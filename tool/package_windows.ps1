$ErrorActionPreference = 'Stop'

$repo = Split-Path -Parent $PSScriptRoot
$release = Join-Path $repo 'build\windows\x64\runner\Release'
$target = Join-Path $repo 'target'
$zip = Join-Path $target 'FollowCodex-windows-x64.zip'

if (!(Test-Path $release)) {
  throw "Windows release folder not found: $release"
}

New-Item -ItemType Directory -Force -Path $target | Out-Null
if (Test-Path $zip) {
  Remove-Item -LiteralPath $zip -Force
}
Compress-Archive -Path (Join-Path $release '*') -DestinationPath $zip
Write-Host "Created $zip"
