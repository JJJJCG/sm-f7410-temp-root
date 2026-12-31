$ErrorActionPreference = 'Stop'
$wf = $PSScriptRoot
$rmg = Join-Path (Split-Path $wf -Parent) 'rmg'
$sdk = Join-Path $rmg 'tools\android-sdk'
$bt = Join-Path $sdk 'build-tools\35.0.0'
$jar = Join-Path $sdk 'platforms\android-35\android.jar'
$javaBin = 'C:\Program Files\Java\jdk-21.0.10\bin'
$template = Join-Path $rmg 'apk_src\b6q-root.apk'

$stage = Join-Path $env:LOCALAPPDATA 'b6qapk'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null

$apkSrc = Join-Path $wf 'apk'
Copy-Item (Join-Path $apkSrc 'src') (Join-Path $stage 'src') -Recurse
Copy-Item (Join-Path $apkSrc 'pack_apk.py') $stage
Copy-Item $jar (Join-Path $stage 'android.jar')
Copy-Item $template (Join-Path $stage 'template.apk')
Copy-Item (Join-Path $wf 'out\b6q\stable.so') (Join-Path $stage 'payload.so')
Copy-Item (Join-Path $wf 'out\b6q\rmg-root') (Join-Path $stage 'rmg-root')
$jar = Join-Path $stage 'android.jar'

Push-Location $stage
try {
  & (Join-Path $javaBin 'javac.exe') '--release' '8' '-classpath' $jar '-d' 'classes' 'src\dev\b6q\tempcssu\MainActivity.java'
  if ($LASTEXITCODE -ne 0) { throw 'javac failed' }

  New-Item -ItemType Directory -Force 'dex' | Out-Null
  & (Join-Path $bt 'd8.bat') '--lib' $jar '--release' '--min-api' '29' '--output' 'dex' 'classes\dev\b6q\tempcssu\MainActivity.class'
  if ($LASTEXITCODE -ne 0) { throw 'd8 failed' }

  python pack_apk.py template.apk dex\classes.dex payload.so rmg-root unsigned.apk
  if ($LASTEXITCODE -ne 0) { throw 'pack failed' }

  $ks = Join-Path $stage 'debug.keystore'
  & (Join-Path $javaBin 'keytool.exe') '-genkeypair' '-keystore' $ks '-storepass' 'android' `
      '-keypass' 'android' '-alias' 'androiddebugkey' '-dname' 'CN=Android Debug,O=Android,C=US' `
      '-keyalg' 'RSA' '-keysize' '2048' '-validity' '10000'
  if ($LASTEXITCODE -ne 0) { throw 'keytool failed' }

  & (Join-Path $bt 'apksigner.bat') 'sign' '--ks' $ks '--ks-pass' 'pass:android' '--key-pass' 'pass:android' `
      '--ks-key-alias' 'androiddebugkey' '--out' 'signed.apk' 'unsigned.apk'
  if ($LASTEXITCODE -ne 0) { throw 'apksigner failed' }

  & (Join-Path $bt 'apksigner.bat') 'verify' '--print-certs' 'signed.apk' | Select-Object -First 4
  Copy-Item (Join-Path $stage 'signed.apk') (Join-Path $wf 'out\b6q\b6q-temp-root.apk') -Force
} finally {
  Pop-Location
}

Get-Item (Join-Path $wf 'out\b6q\b6q-temp-root.apk') | Select-Object FullName, Length
