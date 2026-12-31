# Retry driver for the PC root flow.
#   per boot: one normal attempt, then one forced repeat (the race is probabilistic)
#   between boots: reboot and wait, up to -Boots times
# Stops as soon as root is obtained. ASCII only.
param([int]$Boots = 3, [int]$IdleSeconds = 180)
$ErrorActionPreference = 'Continue'
$wf = $PSScriptRoot
$finish = Join-Path $wf 'finish_root.ps1'

function Get-Device {
  $out = (& adb devices 2>$null) -join "`n"
  if ($out -match '(?m)^(\S+)\s+device$') { return $matches[1] }
  return $null
}

function Sh([string]$cmd) { return ((& adb shell $cmd 2>$null) -join "`n") }

function Test-Root {
  $r = (Sh '/data/local/tmp/rmg-root -c id').Trim()
  if ($r -match 'uid=0') { return $r }
  $r = (Sh 'su -c id').Trim()
  if ($r -match 'uid=0') { return $r }
  return $null
}

function Wait-Device([int]$timeoutSec) {
  $deadline = (Get-Date).AddSeconds($timeoutSec)
  while ((Get-Date) -lt $deadline) {
    if (Get-Device) { return $true }
    Start-Sleep -Seconds 5
  }
  return $false
}

function Wait-Boot([int]$timeoutSec) {
  $deadline = (Get-Date).AddSeconds($timeoutSec)
  while ((Get-Date) -lt $deadline) {
    if (Get-Device) {
      if ((Sh 'getprop sys.boot_completed').Trim() -eq '1') { return $true }
    }
    Start-Sleep -Seconds 5
  }
  return $false
}

for ($boot = 1; $boot -le $Boots; $boot++) {
  Write-Host "########## boot attempt $boot/$Boots ##########" -ForegroundColor Cyan
  if (-not (Wait-Device 300)) { Write-Host 'device not connected (unlock the phone)' -ForegroundColor Red; exit 1 }
  $null = Wait-Boot 300

  $r = Test-Root
  if ($r) { Write-Host "already rooted: $r" -ForegroundColor Green; exit 0 }

  $dirty = $false
  for ($try = 1; $try -le 2; $try++) {
    Write-Host "===== exploit try $try/2 on this boot =====" -ForegroundColor Cyan
    $args = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $finish, '-IdleSeconds', $IdleSeconds)
    if ($try -gt 1) { $args += '-Force' }
    & powershell @args
    $code = $LASTEXITCODE
    Start-Sleep -Seconds 3
    $r = Test-Root
    if ($r) { Write-Host "SUCCESS: $r" -ForegroundColor Green; exit 0 }
    if ($code -eq 2) { $dirty = $true; break }
    Write-Host "try $try missed the window" -ForegroundColor Yellow
  }

  if ($boot -lt $Boots) {
    if ($dirty) { Write-Host 'dirty boot: rebooting for a clean session' } else { Write-Host 'rebooting for a clean session' }
    & adb reboot 2>$null | Out-Null
    Start-Sleep -Seconds 30
    $null = Wait-Device 300
  }
}

Write-Host 'all attempts failed' -ForegroundColor Red
exit 1
