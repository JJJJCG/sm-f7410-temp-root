$ErrorActionPreference = 'Stop'
$wf = 'F:\个人文件\操作间\Root-My-Galaxy'
$tree = Join-Path $wf 'build-tree'
$ndk = Join-Path $wf 'tools\android-ndk-r29'
$cc = Join-Path $ndk 'toolchains\llvm\prebuilt\windows-x86_64\bin\aarch64-linux-android35-clang.cmd'
$target = 'b6q-F741NKSU4EZIH'
$out = Join-Path $wf "out\$target"
New-Item -ItemType Directory -Force $out | Out-Null

if (-not (Test-Path $cc)) { throw "missing compiler: $cc" }

$common = @(
    '-DAPP_PAYLOAD=1', '-fPIC', '-Oz', '-g0',
    '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
    '-ffunction-sections', '-fdata-sections',
    '-Wall', '-Wextra', '-Wno-unused-parameter', '-Wno-sign-compare',
    '-Isrc', "-DTARGET_HEADER=`"targets/$target/target.h`""
)
$srcs = @(
    'src/main.c', 'src/util.c', 'src/slide_app.c', 'src/fops.c',
    'src/pipe.c', 'src/root.c', 'src/preload.c'
)

Write-Host "== building app payload =="
Push-Location $tree
try {
    & $cc @common @srcs '-shared' '-pthread' '-Wl,--gc-sections' '-Wl,--icf=all' '-s' '-o' (Join-Path $out 'cve-2026-43499-app.so')
    if ($LASTEXITCODE -ne 0) { throw "payload compile failed: $LASTEXITCODE" }

    Write-Host "== building root helper =="
    & $cc '-fPIE' '-pie' '-O2' '-g0' '-Wall' '-Wextra' 'src/su_daemon.c' '-ldl' '-o' (Join-Path $out 'cve-2026-43499-root')
    if ($LASTEXITCODE -ne 0) { throw "helper compile failed: $LASTEXITCODE" }
} finally {
    Pop-Location
}

$so = Join-Path $out 'cve-2026-43499-app.so'
$size = (Get-Item $so).Length
Write-Host "payload size: $size (limit 104128)"
if ($size -gt 104128) { throw "payload too large" }
# pad to the fixed release size
$null = & fsutil file seteof $so 104128
Get-ChildItem $out | Select-Object Name, Length | Format-Table -AutoSize
Get-FileHash $so -Algorithm SHA256 | Select-Object Hash
