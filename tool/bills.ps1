# Moves real bill photos between the laptop and the phone.
#
#   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 push   # bills\inbox\*  -> phone inbox/
#   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pull   # phone fixtures/ -> bills\fixtures\
#   add -Serial <id> when more than one device is connected (adb devices)
#
# bills\ is git-ignored: bill photos and their OCR text are never committed.

param(
  [Parameter(Mandatory = $true)][ValidateSet('push', 'pull')][string]$Action,
  [string]$Serial = ''
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot\..").Path
$app = '/sdcard/Android/data/com.fyntrest.bill_scan_spike/files'
$adb = @()
if ($Serial) { $adb = @('-s', $Serial) }

if ($Action -eq 'push') {
  $files = Get-ChildItem "$repo\bills\inbox" -File |
    Where-Object { $_.Extension -match '^\.(jpe?g|png|webp)$' }
  if (-not $files) { Write-Host 'bills\inbox has no images.'; exit 0 }
  & adb @adb shell mkdir -p "$app/inbox"
  foreach ($f in $files) {
    & adb @adb push $f.FullName "$app/inbox/$($f.Name)" | Out-Null
    Write-Host "pushed $($f.Name)"
  }
  Write-Host "On the phone: Read inbox folder -> Read all. Then run: tool\bills.ps1 pull"
} else {
  New-Item -ItemType Directory -Force "$repo\bills\fixtures" | Out-Null
  & adb @adb pull "$app/fixtures/." "$repo\bills\fixtures"
  & adb @adb pull "$app/timings.csv" "$repo\bills\timings.csv"
  Get-ChildItem "$repo\bills\fixtures" | Select-Object Name, Length
}
