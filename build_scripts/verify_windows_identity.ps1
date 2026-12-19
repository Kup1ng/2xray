# Installs 2xray and the latest original OneXray side by side on a disposable
# Windows runner and fails when either one touches the other.
param([Parameter(Mandatory)][string]$Setup)

$ErrorActionPreference = 'Stop'
$work = New-Item -ItemType Directory -Force (Join-Path $env:RUNNER_TEMP 'identity')
$programs = Join-Path $env:LOCALAPPDATA 'Programs'
$silent = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CURRENTUSER'
$uninstallKeys = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'

function Assert-That([bool]$Condition, [string]$Message) {
  if (-not $Condition) { throw "FAILED: $Message" }
  Write-Host "ok: $Message"
}

function Invoke-Installer([string]$Path, [string[]]$Arguments) {
  $process = Start-Process -FilePath $Path -ArgumentList $Arguments -Wait -PassThru
  if ($process.ExitCode -ne 0) { throw "$Path exited with $($process.ExitCode)" }
}

function Get-Installed([string]$Name) {
  Get-ItemProperty $uninstallKeys -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -like "$Name *" -or $_.DisplayName -eq $Name }
}

function Get-TreeHash([string]$Directory) {
  Get-ChildItem $Directory -Recurse -File |
    Where-Object Name -NotLike 'unins*' |
    Get-FileHash | Sort-Object Path | ForEach-Object { "$($_.Path) $($_.Hash)" } |
    Out-String
}

# Both apps run at the same time, as they would on a user's computer.
function Start-Together([string[]]$Executables) {
  $processes = @($Executables | ForEach-Object { Start-Process -FilePath $_ -PassThru })
  Start-Sleep -Seconds 12
  for ($i = 0; $i -lt $processes.Count; $i++) {
    $process = $processes[$i]
    $name = Split-Path $Executables[$i] -Leaf
    $alive = -not $process.HasExited
    if ($alive) { Stop-Process -Id $process.Id -Force }
    Assert-That $alive "$name starts and stays open"
  }
}

$twoDir = Join-Path $programs '2xray'
$oneDir = Join-Path $programs 'OneXray'

Invoke-Installer (Resolve-Path $Setup).Path $silent
Assert-That (Test-Path "$twoDir\2xray.exe") '2xray installs into its own folder'
Assert-That (Test-Path "$twoDir\2xrayCore.exe") '2xray ships its own Core name'
Assert-That (-not (Get-ChildItem $twoDir -Filter 'OneXray*')) 'no OneXray file name is left'
Assert-That (@(Get-Installed '2xray').Count -eq 1) '2xray has one uninstall entry'
Assert-That (-not (Test-Path 'HKCU:\Software\Classes\onexray')) '2xray leaves onexray:// links alone'
# Without arguments the Core prints its usage and exits; a missing DLL or a
# broken binary ends in a negative NTSTATUS code instead.
& "$twoDir\2xrayCore.exe" 2>&1 | Select-Object -First 1 | Write-Host
Assert-That ($LASTEXITCODE -ge 0 -and $LASTEXITCODE -le 255) 'the renamed Core starts'
$before = Get-TreeHash $twoDir

gh release download --repo YuanDevTeam/OneXray --pattern 'OneXray-windows-amd64.exe' --dir $work --clobber
if ($LASTEXITCODE -ne 0) { throw 'OneXray download failed' }
Invoke-Installer "$work\OneXray-windows-amd64.exe" $silent
Assert-That (Test-Path "$oneDir\OneXray.exe") 'OneXray installs into its own folder'
Assert-That (@(Get-Installed 'OneXray').Count -eq 1) 'OneXray has one uninstall entry'
Assert-That (@(Get-Installed '2xray').Count -eq 1) 'installing OneXray keeps 2xray'
Assert-That ($before -eq (Get-TreeHash $twoDir)) 'installing OneXray changes no 2xray file'

Start-Together "$twoDir\2xray.exe", "$oneDir\OneXray.exe"
Assert-That (Test-Path "$env:APPDATA\YuanDevLLC\2xray") '2xray uses its own data folder'
Assert-That (Test-Path "$env:APPDATA\YuanDevLLC\OneXray") 'OneXray uses its own data folder'

Invoke-Installer "$oneDir\unins000.exe" $silent
Assert-That (@(Get-Installed '2xray').Count -eq 1) 'removing OneXray keeps 2xray'
Assert-That ($before -eq (Get-TreeHash $twoDir)) 'removing OneXray changes no 2xray file'
