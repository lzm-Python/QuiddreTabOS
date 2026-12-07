# ============================================================
#  Quiddre Tab OS - 一键构建 APK
#  依赖: JDK 17 + Android SDK (build-tools 34.0.0 / platforms;android-34)
#  用法: powershell -ExecutionPolicy Bypass -File .\build.ps1
# ============================================================
param(
  [string]$Sdk    = "C:\android-sdk",
  [string]$Jdk    = "",
  [string]$OutDir = "dist"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Definition
$android = Join-Path $root "android"
$build = Join-Path $root "build"
$dist  = Join-Path $root $OutDir

Write-Host ""
Write-Host "=== Quiddre Tab OS build ===" -ForegroundColor Cyan

# ---------- 1. 定位 JDK ----------
if (-not $Jdk -or -not (Test-Path $Jdk)) {
  $cand = @()
  if ($env:JAVA_HOME) { $cand += $env:JAVA_HOME }
  $cand += (Get-ChildItem "D:\build\jdk" -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
  $cand += (Get-ChildItem "C:\Program Files\Java","C:\Program Files\Eclipse Adoptium" -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
  foreach ($c in $cand) {
    if ($c -and (Test-Path (Join-Path $c "bin\javac.exe"))) { $Jdk = $c; break }
  }
}
if (-not $Jdk -or -not (Test-Path (Join-Path $Jdk "bin\javac.exe"))) {
  throw "未找到 JDK，请用 -Jdk <路径> 指定"
}
Write-Host "[1/8] JDK: $Jdk"

# ---------- 2. 定位 SDK ----------
$bt = Join-Path $Sdk "build-tools\34.0.0"
$platformJar = Join-Path $Sdk "platforms\android-34\android.jar"
if (-not (Test-Path (Join-Path $bt "aapt2.exe"))) { throw "未找到 aapt2: $bt" }
if (-not (Test-Path $platformJar)) { throw "未找到 android.jar: $platformJar" }
Write-Host "[2/8] SDK: $Sdk"

$env:JAVA_HOME = $Jdk
$env:Path = "$Jdk\bin;$env:Path"

# ---------- 3. 清理 ----------
Remove-Item $build -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $build, "$build\dex", "$build\classes", $dist | Out-Null
Write-Host "[3/8] 清理构建目录"

# ---------- 4. 同步 H5 资源（assets 不在仓库中，需先创建） ----------
New-Item -ItemType Directory -Force -Path (Join-Path $android "assets") | Out-Null
Copy-Item (Join-Path $root "web\index.html") (Join-Path $android "assets\index.html") -Force
if (-not (Test-Path (Join-Path $android "res\drawable-mdpi\ic_launcher.png"))) {
  $py = (Get-Command python -ErrorAction SilentlyContinue).Source
  if ($py) { & $py (Join-Path $root "tools\gen_icon.py") (Join-Path $android "res") | Out-Null }
}
Write-Host "[4/8] 同步 web/index.html 到 assets"

# ---------- 5. 编译资源 ----------
Push-Location $android
& "$bt\aapt2.exe" compile --dir res -o "$build\res.zip"
if ($LASTEXITCODE -ne 0) { throw "aapt2 compile 失败" }

& "$bt\aapt2.exe" link -o "$build\base.apk" `
    -I $platformJar `
    --manifest AndroidManifest.xml `
    -A assets `
    --min-sdk-version 11 --target-sdk-version 34 `
    --java "$build\gen" `
    "$build\res.zip"
if ($LASTEXITCODE -ne 0) { throw "aapt2 link 失败" }
Pop-Location
Write-Host "[5/8] aapt2 编译资源完成"

# ---------- 6. 编译 Java + dex ----------
$javaFiles = Get-ChildItem (Join-Path $android "src") -Recurse -Filter *.java | ForEach-Object { $_.FullName }
& (Join-Path $Jdk "bin\javac.exe") -encoding UTF-8 -source 8 -target 8 -nowarn `
    -bootclasspath $platformJar -d "$build\classes" $javaFiles
if ($LASTEXITCODE -ne 0) { throw "javac 失败" }

$classFiles = Get-ChildItem "$build\classes" -Recurse -Filter *.class | ForEach-Object { $_.FullName }
& "$bt\d8.bat" --lib $platformJar --min-api 11 --output "$build\dex" $classFiles
if ($LASTEXITCODE -ne 0) { throw "d8 失败" }
Write-Host "[6/8] Java 编译 + dex 完成"

# ---------- 7. 组装 APK ----------
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open("$build\base.apk", "Update")
$existing = $zip.Entries | Where-Object { $_.FullName -eq "classes.dex" }
if ($existing) { $existing.Delete() }
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, "$build\dex\classes.dex", "classes.dex", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
$zip.Dispose()

& "$bt\zipalign.exe" -f -p 4 "$build\base.apk" "$build\aligned.apk"
if ($LASTEXITCODE -ne 0) { throw "zipalign 失败" }
Write-Host "[7/8] 打包 classes.dex + 对齐完成"

# ---------- 8. 签名 ----------
$ks = Join-Path $env:USERPROFILE ".android\debug.keystore"
if (-not (Test-Path $ks)) {
  & (Join-Path $Jdk "bin\keytool.exe") -genkeypair -v -keystore $ks -storepass android `
      -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 `
      -dname "CN=Android Debug,O=Android,C=US"
}
$apkOut = Join-Path $dist "QuiddreTabOS-1.0.apk"
& "$bt\apksigner.bat" sign --ks $ks --ks-pass pass:android --ks-key-alias androiddebugkey `
    --key-pass pass:android --out $apkOut "$build\aligned.apk"
if ($LASTEXITCODE -ne 0) { throw "apksigner 签名失败" }

& "$bt\apksigner.bat" verify --print-certs $apkOut | Select-Object -First 3

$size = [math]::Round((Get-Item $apkOut).Length / 1KB, 1)
Write-Host "[8/8] 签名完成 -> $apkOut ($size KB)" -ForegroundColor Green
Write-Host ""
Write-Host "OK" -ForegroundColor Green