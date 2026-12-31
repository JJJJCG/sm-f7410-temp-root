$ErrorActionPreference = 'Stop'
$wf = $PSScriptRoot
$tree = Join-Path $wf 'build-tree'
$rmg = Join-Path (Split-Path $wf -Parent) 'rmg'
$bin = Join-Path $rmg 'tools\android-ndk-r29\toolchains\llvm\prebuilt\windows-x86_64\bin'
$clang = Join-Path $bin 'clang.exe'
$out = Join-Path $wf 'out\b6q'
New-Item -ItemType Directory -Force $out | Out-Null
$env:TMP = Join-Path $wf 'out\tmp'; New-Item -ItemType Directory -Force $env:TMP | Out-Null

$common = @(
  '--target=aarch64-linux-android35',
  '-fPIC', '-Oz', '-g0', '-fvisibility=hidden',
  '-fno-semantic-interposition', '-fstack-protector-strong',
  '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
  '-ffunction-sections', '-fdata-sections',
  '-Isrc', '-DTARGET_HEADER=<targets/b6q-F741NKSU4EZIH/target.h>'
)
$link = @('-shared', '-pthread', '-Wl,--gc-sections', '-Wl,--icf=all', '-s')
$srcs = @('src\main.c','src\util.c','src\slide_app.c','src\fops.c','src\pipe.c','src\root.c','src\preload.c')

Push-Location $tree
try {
  foreach ($v in @(
      @{ n='canonical.so'; d=@('-DAPP_PAYLOAD=1') },
      @{ n='stable.so';    d=@('-DAPP_PAYLOAD=1','-DAPP_S928_STABLE_RACE=1','-DAPP_S928_ROUTE_DIAG=1') })) {
    $argv = $common + $v.d + $srcs + $link + @('-o', (Join-Path $out $v.n))
    Write-Host ("--- " + $v.n)
    & $clang @argv
    if ($LASTEXITCODE -ne 0) { throw ("clang failed for " + $v.n) }
  }
} finally { Pop-Location }

foreach ($f in Get-ChildItem $out -Filter '*.so') {
  $b = [System.IO.File]::ReadAllBytes($f.FullName)
  $natural = $b.Length
  if ($natural -lt 104128) {
    $fs = [System.IO.File]::Open($f.FullName, 'Append', 'Write')
    try { $fs.Write((New-Object byte[] (104128 - $natural)), 0, (104128 - $natural)) } finally { $fs.Dispose() }
  }
  Write-Output ("{0}: natural={1} padded={2} sha256={3}" -f $f.Name, $natural, (Get-Item $f.FullName).Length, (Get-FileHash $f.FullName -Algorithm SHA256).Hash)
}
