# Moves bill photos, test sets and reports between the laptop and the phone.
#
#   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 push          # bills\inbox\*  -> phone inbox/
#   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pull          # phone fixtures/ -> bills\fixtures\
#   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pushset A     # bills\setA\    -> phone sets/A/
#   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pushset B     # data\sets\B\   -> phone sets/B/
#   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pullset A     # phone sets/A/ (new photos, drafts, ocr/) and reports/ -> laptop
#   add -Serial <id> when more than one device is connected (adb devices)
#
# bills\ and data\ are git-ignored: bill photos, labels, OCR text and reports
# are never committed.

param(
  [Parameter(Mandatory = $true, Position = 0)][ValidateSet('push', 'pull', 'pushset', 'pullset')][string]$Action,
  [Parameter(Position = 1)][ValidateSet('A', 'B', '')][string]$Set = '',
  [string]$Serial = ''
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot\..").Path
$app = '/sdcard/Android/data/com.fyntrest.bill_scan_spike/files'
$adb = @()
if ($Serial) { $adb = @('-s', $Serial) }
$setDirs = @{ 'A' = "$repo\bills\setA"; 'B' = "$repo\data\sets\B" }

if ($Action -in @('pushset', 'pullset') -and -not $Set) {
  throw 'Name the set: A or B.'
}

switch ($Action) {
  'push' {
    $files = Get-ChildItem "$repo\bills\inbox" -File |
      Where-Object { $_.Extension -match '^\.(jpe?g|png|webp)$' }
    if (-not $files) { Write-Host 'bills\inbox has no images.'; exit 0 }
    & adb @adb shell mkdir -p "$app/inbox"
    foreach ($f in $files) {
      & adb @adb push $f.FullName "$app/inbox/$($f.Name)" | Out-Null
      Write-Host "pushed $($f.Name)"
    }
    Write-Host "On the phone: Read inbox folder -> Read all. Then run: tool\bills.ps1 pull"
  }
  'pull' {
    New-Item -ItemType Directory -Force "$repo\bills\fixtures" | Out-Null
    & adb @adb pull "$app/fixtures/." "$repo\bills\fixtures"
    & adb @adb pull "$app/timings.csv" "$repo\bills\timings.csv"
    Get-ChildItem "$repo\bills\fixtures" | Select-Object Name, Length
  }
  'pushset' {
    $dir = $setDirs[$Set]
    if (-not (Test-Path $dir)) { throw "$dir does not exist." }
    $files = Get-ChildItem $dir -File |
      Where-Object { $_.Extension -match '^\.(jpe?g|png|webp|json)$' }
    & adb @adb shell mkdir -p "$app/sets/$Set"
    # One push of the whole folder is much faster than one per file (set B).
    $stage = Join-Path $env:TEMP "bill_scan_set_$Set"
    if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
    New-Item -ItemType Directory $stage | Out-Null
    $files | Copy-Item -Destination $stage
    & adb @adb push "$stage\." "$app/sets/$Set/"
    Remove-Item -Recurse -Force $stage
    # adb's files belong to the shell user. Some phones (a vivo on Android 15)
    # don't let the app read them through the group bits, so open them up.
    & adb @adb shell chmod -R a+rwX "$app/sets"
    $labels = ($files | Where-Object { $_.Name -like '*.json' -and $_.Name -notlike '*.draft.json' }).Count
    Write-Host "Set ${Set}: pushed $($files.Count) files ($labels labels). On the phone: Test sets -> Run all."
  }
  'pullset' {
    $dir = $setDirs[$Set]
    New-Item -ItemType Directory -Force $dir | Out-Null
    # Photos and drafts saved on the phone with "Add to set A", and the OCR
    # of the last run (for tool\run_eval.dart). Existing laptop files win.
    $tmp = Join-Path $env:TEMP "bill_scan_pull_$Set"
    if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
    & adb @adb pull "$app/sets/$Set/." $tmp | Out-Null
    Get-ChildItem $tmp -File | Where-Object { -not (Test-Path (Join-Path $dir $_.Name)) } |
      ForEach-Object { Copy-Item $_.FullName $dir; Write-Host "new: $($_.Name)" }
    if (Test-Path "$tmp\ocr") {
      New-Item -ItemType Directory -Force "$dir\ocr" | Out-Null
      Copy-Item "$tmp\ocr\*" "$dir\ocr" -Force
    }
    Remove-Item -Recurse -Force $tmp
    New-Item -ItemType Directory -Force "$repo\bills\reports" | Out-Null
    & adb @adb pull "$app/reports/." "$repo\bills\reports" | Out-Null
    Get-ChildItem "$repo\bills\reports" | Sort-Object Name | Select-Object -Last 3 Name, Length
  }
}
