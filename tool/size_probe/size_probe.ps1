# Size probe: builds small Flutter apps that differ only in their ML Kit
# dependencies, and records the release APK sizes (universal and per ABI).
#
#   powershell -ExecutionPolicy Bypass -File tool\size_probe\size_probe.ps1 [-Only v1,v3]
#
# Output: build\size_probe\<variant>\ (projects) and build\size_probe\sizes.csv.
# Every variant uses this app's proguard-rules.pro, kotlin.incremental=false
# and the same INTERNET removal, so only the dependencies differ.
#
#   v0  empty Flutter app (flutter create)
#   v1  v0 + google_mlkit_text_recognition (bundled Latin model, package default)
#   v2  v1 + google_mlkit_document_scanner
#   v3  v2 with the model unbundled (Google Play services)
#   v4  v2 + bundled Devanagari recognizer (reference only)

param([string[]]$Only = @('v0', 'v1', 'v2', 'v3', 'v4'))

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$out = Join-Path $repo 'build\size_probe'
New-Item -ItemType Directory -Force $out | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)   # no BOM: Gradle's Kotlin DSL rejects it

$tr = '^1.0.3'      # google_mlkit_text_recognition, as in pubspec.yaml
$ds = '^0.7.2'      # google_mlkit_document_scanner
$unbundled = 'com.google.android.gms:play-services-mlkit-text-recognition:19.0.1'
$devanagari = 'com.google.mlkit:text-recognition-devanagari:16.0.1'

function Write-Text($path, $text) { [IO.File]::WriteAllText($path, $text, $utf8) }

$mainEmpty = @'
import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('v0')))));
'@

$mainText = @'
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

void main() => runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => recognizer.processImage(InputImage.fromFilePath('/x.jpg')),
            child: const Text('probe'),
          ),
        ),
      ),
    ));
'@

$mainBoth = @'
import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
final scanner = DocumentScanner(
  options: DocumentScannerOptions(documentFormats: {DocumentFormat.jpeg}, pageLimit: 1),
);

void main() => runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              final r = await scanner.scanDocument();
              await recognizer.processImage(InputImage.fromFilePath(r.images!.first));
            },
            child: const Text('probe'),
          ),
        ),
      ),
    ));
'@

$variants = [ordered]@{
  v0 = @{ deps = @(); main = $mainEmpty; gradle = ''; meta = '' }
  v1 = @{ deps = @("google_mlkit_text_recognition:$tr"); main = $mainText; gradle = ''; meta = '' }
  v2 = @{ deps = @("google_mlkit_text_recognition:$tr", "google_mlkit_document_scanner:$ds"); main = $mainBoth; gradle = ''; meta = '' }
  v3 = @{
    deps   = @("google_mlkit_text_recognition:$tr", "google_mlkit_document_scanner:$ds"); main = $mainBoth
    gradle = @"

// Unbundled model: swap ML Kit's bundled artifact for the Play-services one.
configurations.all {
    exclude(group = "com.google.mlkit", module = "text-recognition")
}
dependencies {
    implementation("$unbundled")
}
"@
    meta   = '        <meta-data android:name="com.google.mlkit.vision.DEPENDENCIES" android:value="ocr" />'
  }
  v4 = @{
    deps   = @("google_mlkit_text_recognition:$tr", "google_mlkit_document_scanner:$ds"); main = $mainBoth
    gradle = @"

dependencies {
    implementation("$devanagari")
}
"@
    meta   = ''
  }
}

$csv = Join-Path $out 'sizes.csv'
if (-not (Test-Path $csv)) { Write-Text $csv "variant,apk,bytes`n" }

foreach ($name in $variants.Keys) {
  if ($Only -notcontains $name) { continue }
  $v = $variants[$name]
  $dir = Join-Path $out $name
  Write-Host "=== $name ==="
  if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
  flutter create --org com.fyntrest.sizeprobe --platforms android --project-name "probe_$name" $dir | Out-Null
  Push-Location $dir
  try {
    foreach ($d in $v.deps) { flutter pub add $d | Out-Null }
    Remove-Item -Recurse -Force test -ErrorAction SilentlyContinue
    Write-Text "$dir\lib\main.dart" $v.main

    # Same build settings as the spike app.
    Copy-Item "$repo\android\app\proguard-rules.pro" "$dir\android\app\proguard-rules.pro"
    Add-Content "$dir\android\gradle.properties" "`nkotlin.incremental=false"
    $g = [IO.File]::ReadAllText("$dir\android\app\build.gradle.kts")
    $g = $g.Replace('signingConfig = signingConfigs.getByName("debug")',
      "signingConfig = signingConfigs.getByName(`"debug`")`n            proguardFiles(getDefaultProguardFile(`"proguard-android-optimize.txt`"), `"proguard-rules.pro`")")
    Write-Text "$dir\android\app\build.gradle.kts" ($g + $v.gradle)
    $m = [IO.File]::ReadAllText("$dir\android\app\src\main\AndroidManifest.xml")
    $m = $m.Replace('<manifest xmlns:android="http://schemas.android.com/apk/res/android">',
      "<manifest xmlns:android=`"http://schemas.android.com/apk/res/android`" xmlns:tools=`"http://schemas.android.com/tools`">`n    <uses-permission android:name=`"android.permission.INTERNET`" tools:node=`"remove`" />`n    <uses-permission android:name=`"android.permission.ACCESS_NETWORK_STATE`" tools:node=`"remove`" />")
    if ($v.meta) { $m = $m.Replace('    </application>', "$($v.meta)`n    </application>") }
    Write-Text "$dir\android\app\src\main\AndroidManifest.xml" $m

    flutter build apk --release | Select-Object -Last 1
    if ($LASTEXITCODE -ne 0) { throw "$name universal build failed" }
    $apk = "$dir\build\app\outputs\flutter-apk"
    Add-Content $csv "$name,universal,$((Get-Item "$apk\app-release.apk").Length)"
    flutter build apk --release --split-per-abi | Select-Object -Last 1
    if ($LASTEXITCODE -ne 0) { throw "$name split build failed" }
    foreach ($abi in 'arm64-v8a', 'armeabi-v7a', 'x86_64') {
      Add-Content $csv "$name,$abi,$((Get-Item "$apk\app-$abi-release.apk").Length)"
    }
  } finally {
    Pop-Location
  }
}
Write-Host "Sizes: $csv"
