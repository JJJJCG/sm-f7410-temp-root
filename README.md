# Flip6 (SM-F741N / F741NKSU4EZIH) 临时 root —— 使用说明

## 每次开机后怎么 root

1. 手机用 USB 连电脑，**解锁屏幕**（这台机器解锁后 adb 才会起来；若弹“允许 USB 调试”点允许）。
2. 双击 `root-now.bat`，等它自己跑完。
3. 看到 `ROOT OK: uid=0(root) ...` 和 `KERNELSU OK: uid=0(root) ... context=u:r:ksu:s0` 即成功。

`root-now.bat` 现在调用 `root-retry.ps1`（驱动脚本），全自动：

- **每个 boot 内先跑 1 次，失败再强制重试 1 次**（exploit 的 pselect 写窗口是概率性的，同一次开机第二次常常才命中）；
- 两次都没中才自动重启换干净 boot，最多 3 个 boot；
- 每次运行前自动：等开机完成 → 空闲等待（默认 180 秒）→ **临时开飞行模式并等射频 POWER_OFF** → 跑 exploit → `id` 验证 → `rmg-root --late-load` 加载 KernelSU-Next → `su -c id` 验证 → 成功后还原飞行模式；
- 检测“本次开机已跑过 exploit”，不会在脏 boot 上盲试。

> **关键经验 1：射频开着（插 SIM / 蜂窝待机）时 pselect 写窗口很难命中**。2026-11-06 实测：SIM 在线连续 10+ 次 `window=0`；飞行模式后命中。
> **关键经验 2：同一个 boot 内第二次重试有意义**。2026-11-06 17:14 的验证就是 boot 2 的 try 2 命中（try 1 仍是 `window=0`），所以脚本不再一次失败就重启。



## root 之后怎么用

KernelSU 已加载，直接用它：

```
adb shell "su -c id"                      # uid=0(root) ... context=u:r:ksu:s0
adb shell "su -c 'cat /proc/iomem'"
```

App 级 root：打开 KernelSU-Next 管理器，在“超级用户”里给需要的 App 授权即可。

exploit 自己的通道（KSU 加载前可用，加载后 SELinux 恢复 Enforcing 会关闭）：

```
adb shell "/data/local/tmp/rmg-root -c id"
```


交互式 root shell：双击 `root-shell.bat`（或 `adb shell -t "/data/local/tmp/rmg-root"`）。

## 注意

- **临时 root**：重启即消失，恢复原样；每次开机跑一次 `root-now.bat`。
- root 期间 **SELinux 被置为 permissive**（`enforce=0`），这是提权链设计需要；重启恢复。
- 每个 boot 只有一次干净机会。脚本若提示 "an exploit already ran on this boot"，先 `adb reboot` 并解锁再跑。
- 极端情况下 exploit 失败可能导致内核 panic 自动重启，设备不会变砖；重启解锁后再跑一次即可。

## 文件

| 路径 | 作用 |
| --- | --- |
| `root-now.bat` / `finish_root.ps1` | 一键 root |
| `root-shell.bat` | 交互式 root shell |
| `out/b6q/stable.so` | exploit 载荷（app 变体，104,128 B） |
| `out/b6q/rmg-root` | root 守护进程（PIE，27,232 B） |
| `out/b6q/su` | root 命令包装脚本 |
| `docs/SM-F741N-F741NKSU4EZIH.md` | 完整适配/验证记录 |
| `build_b6q.ps1` / `build_apk.ps1` | 载荷 / APK 构建脚本 |
| `build-tree/src/targets/b6q-F741NKSU4EZIH/` | 本机 target.h + P0 指纹 |

## 关于那个 App

`out/b6q/b6q-temp-root.apk` 已构建（一键运行、日志落盘、可热换载荷），但实测**以 App（untrusted_app）身份运行会在 exploit 的 pselect 竞态处失败**（`window=0`），而以 shell 身份运行成功。这是 exploit 对执行上下文的敏感性，需要换栈写入路径（mcast）或集成 Shizuku 才能做到纯手机端，当前先走电脑一键方案。

---

## 国行 SM-F7410（F7410ZCU4EZL7）适配 —— 2026-12-31 新增

本仓库原先只适配韩版 SM-F741N（`F741NKSU4EZIH`，CVE-2026-43499）。
国行 Z Flip6（SM-F7410 / `6.1.162-android14-11-3610365-abF7410ZCU4EZL7`，Android 17 / One UI 9.0）已实测走通**临时 root**（不碰 BL、不熔断 KNOX）：

- 引擎换成 **CVE-2026-98260**（posix-cpu-timers UAF，43499 在 6.1.162 已修复）
- 按同内核构建号 `3610365` 重新定标并编译 `libtimer`
- 提供两种用法：
  - `root-ezl7.bat` / `root-ezl7.ps1`：电脑端一键 root
  - `ezl7/ezl7-shizuku-root.apk`：手机端 App，经 Shizuku 一键 root（无需电脑）
- 完整说明、定标数据与注意事项见 [`ezl7/README.md`](ezl7/README.md)
