$ErrorActionPreference = 'Stop'
$wf = $PSScriptRoot
$tree = Join-Path $wf 'build-tree'
$bin = Join-Path (Split-Path $wf -Parent) 'rmg\tools\android-ndk-r29\toolchains\llvm\prebuilt\windows-x86_64\bin'
$clang = Join-Path $bin 'clang.exe'
$out = Join-Path $wf 'out\b6q'
$env:TMP = Join-Path $wf 'out\tmp'; New-Item -ItemType Directory -Force $env:TMP | Out-Null

$common = @(
  '--target=aarch64-linux-android35',
  '-DAPP_PAYLOAD=1', '-DAPP_S928_STABLE_RACE=1', '-DAPP_S928_ROUTE_DIAG=1', '-fPIC', '-Oz', '-g0', '-fvisibility=hidden',
  '-fno-semantic-interposition', '-fstack-protector-strong',
  '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
  '-ffunction-sections', '-fdata-sections',
  '-Isrc', '-DTARGET_HEADER=<targets/b6q-F741NKSU4EZIH/target.h>'
)
$link = @('-shared', '-pthread', '-Wl,--gc-sections', '-Wl,--icf=all', '-s')
$srcs = @('src\main.c','src\util.c','src\slide_app.c','src\fops.c','src\pipe.c','src\root.c','src\preload.c')

$variants = @(
  @{ n='t300.so'; d=@('-DSLIDE_PSELECT_TIMEOUT_NSEC=300000000L') },
  @{ n='t500.so'; d=@('-DSLIDE_PSELECT_TIMEOUT_NSEC=500000000L') },
  @{ n='t300d80.so'; d=@('-DSLIDE_PSELECT_TIMEOUT_NSEC=300000000L','-DPSELECT_ENTER_DELAY_USEC=80000') }
)

Push-Location $tree
try {
  foreach ($v in $variants) {
    $argv = $common + $v.d + $srcs + $link + @('-o', (Join-Path $out $v.n))
    Write-Host ("--- " + $v.n)
    & $clang @argv
    if ($LASTEXITCODE -ne 0) { throw ("clang failed for " + $v.n) }
    $p = Join-Path $out $v.n
    $b = [System.IO.File]::ReadAllBytes($p)
    if ($b.Length -lt 104128) {
      $fs = [System.IO.File]::Open($p, 'Append', 'Write')
      try { $fs.Write((New-Object byte[] (104128 - $b.Length)), 0, (104128 - $b.Length)) } finally { $fs.Dispose() }
    }
    Write-Output ("{0}: {1} bytes" -f $v.n, (Get-Item $p).Length)
  }
} finally { Pop-Location }
