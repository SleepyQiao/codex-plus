$ErrorActionPreference = 'Stop'

$repo = Split-Path -Parent $PSScriptRoot
$release = Join-Path $repo 'build\windows\x64\runner\Release'
$target = Join-Path $repo 'target'
$staging = Join-Path $target 'installer-staging'
$payloadZip = Join-Path $staging 'FollowCodexPayload.zip'
$setupExe = Join-Path $target 'FollowCodexSetup.exe'
$sedPath = Join-Path $staging 'FollowCodexSetup.sed'
$installPs1 = Join-Path $staging 'install.ps1'
$installVbs = Join-Path $staging 'install.vbs'

if (!(Test-Path $release)) {
  throw "Windows release folder not found: $release"
}

$iexpress = Join-Path $env:SystemRoot 'System32\iexpress.exe'
if (!(Test-Path $iexpress)) {
  throw 'iexpress.exe not found. Cannot build setup installer on this Windows machine.'
}

New-Item -ItemType Directory -Force -Path $target | Out-Null
if (Test-Path $staging) {
  Remove-Item -LiteralPath $staging -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $staging | Out-Null

if (Test-Path $payloadZip) {
  Remove-Item -LiteralPath $payloadZip -Force
}
Compress-Archive -Path (Join-Path $release '*') -DestinationPath $payloadZip

@'
$ErrorActionPreference = 'Stop'

$appName = 'FollowCodex'
$defaultInstallDir = Join-Path $env:LOCALAPPDATA $appName
$payload = Join-Path $PSScriptRoot 'FollowCodexPayload.zip'
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$programs = [Environment]::GetFolderPath('Programs')
$startMenuDir = Join-Path $programs $appName

function Select-InstallDirectory {
  param([string]$DefaultPath)

  try {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Select the FollowCodex installation folder'
    $dialog.ShowNewFolderButton = $true

    $initialPath = $DefaultPath
    if (!(Test-Path $initialPath)) {
      New-Item -ItemType Directory -Force -Path $DefaultPath | Out-Null
    }
    $dialog.SelectedPath = $initialPath

    $result = $dialog.ShowDialog()
    if ($result -eq [System.Windows.Forms.DialogResult]::OK -and ![string]::IsNullOrWhiteSpace($dialog.SelectedPath)) {
      return $dialog.SelectedPath
    }
    return $null
  } catch {
    Write-Host "Install folder picker unavailable, using default folder. $($_.Exception.Message)"
  }

  return $DefaultPath
}

$installDir = Select-InstallDirectory -DefaultPath $defaultInstallDir
if ([string]::IsNullOrWhiteSpace($installDir)) {
  Write-Host 'FollowCodex installation canceled.'
  exit 1223
}
$exePath = Join-Path $installDir 'follow_codex.exe'

if (!(Test-Path $payload)) {
  throw "Payload not found: $payload"
}

if (Test-Path $installDir) {
  Get-Process -Name follow_codex -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $installDir -Recurse -Force
}

New-Item -ItemType Directory -Force -Path $installDir | Out-Null
Expand-Archive -Path $payload -DestinationPath $installDir -Force

New-Item -ItemType Directory -Force -Path $startMenuDir | Out-Null
$shell = New-Object -ComObject WScript.Shell

function New-Shortcut($path, $targetPath, $workingDirectory) {
  $shortcut = $shell.CreateShortcut($path)
  $shortcut.TargetPath = $targetPath
  $shortcut.WorkingDirectory = $workingDirectory
  $shortcut.IconLocation = $targetPath
  $shortcut.Save()
}

New-Shortcut -path (Join-Path $desktop 'FollowCodex.lnk') -targetPath $exePath -workingDirectory $installDir
New-Shortcut -path (Join-Path $startMenuDir 'FollowCodex.lnk') -targetPath $exePath -workingDirectory $installDir

$uninstallScript = Join-Path $installDir 'uninstall.ps1'
@"
`$ErrorActionPreference = 'SilentlyContinue'
Get-Process -Name follow_codex | Stop-Process -Force
Remove-Item -LiteralPath '$($desktop.Replace("'", "''"))\FollowCodex.lnk' -Force
Remove-Item -LiteralPath '$($startMenuDir.Replace("'", "''"))' -Recurse -Force
Remove-Item -LiteralPath '$($installDir.Replace("'", "''"))' -Recurse -Force
"@ | Set-Content -Path $uninstallScript -Encoding UTF8

$uninstallShortcut = Join-Path $startMenuDir 'Uninstall FollowCodex.lnk'
$shortcut = $shell.CreateShortcut($uninstallShortcut)
$shortcut.TargetPath = 'powershell.exe'
$shortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$uninstallScript`""
$shortcut.WorkingDirectory = $installDir
$shortcut.Save()

Start-Process -FilePath $exePath -WorkingDirectory $installDir
Start-Process -FilePath 'explorer.exe' -ArgumentList $installDir

Write-Host "$appName installed to $installDir"
'@ | Set-Content -Path $installPs1 -Encoding UTF8

@'
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptPath = fso.BuildPath(fso.GetParentFolderName(WScript.ScriptFullName), "install.ps1")
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & scriptPath & Chr(34)
exitCode = shell.Run(command, 0, True)
WScript.Quit exitCode
'@ | Set-Content -Path $installVbs -Encoding ASCII

$targetForSed = $target.Replace('\', '\\')
$stagingForSed = $staging.Replace('\', '\\')
$setupForSed = $setupExe.Replace('\', '\\')

@"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=1
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$setupForSed
FriendlyName=FollowCodex Setup
AppLaunched=wscript.exe install.vbs
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
SourceFiles=SourceFiles
[Strings]
FILE0="FollowCodexPayload.zip"
FILE1="install.ps1"
FILE2="install.vbs"
[SourceFiles]
SourceFiles0=$stagingForSed
[SourceFiles0]
%FILE0%=
%FILE1%=
%FILE2%=
"@ | Set-Content -Path $sedPath -Encoding ASCII

if (Test-Path $setupExe) {
  Remove-Item -LiteralPath $setupExe -Force
}

$iexpressExitCode = 0
try {
  $iexpressProcess = Start-Process -FilePath $iexpress -ArgumentList @('/N', '/Q', $sedPath) -Wait -PassThru -WindowStyle Hidden
  $iexpressExitCode = $iexpressProcess.ExitCode
} catch {
  $iexpressExitCode = $LASTEXITCODE
  Write-Host "IExpress returned exit code $iexpressExitCode after packaging attempt."
}
if (!(Test-Path $setupExe)) {
  throw "Setup was not created: $setupExe. IExpress exit code: $iexpressExitCode"
}
if ($iexpressExitCode -ne 0) {
  Write-Host "IExpress exit code $iexpressExitCode ignored because setup file was created."
}

Write-Host "Created $setupExe"
exit 0
