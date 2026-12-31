# SM-F7410 国行 Z Flip6 临时 root（F7410ZCU4EZL7 · 内核 6.1.162-3610365）

> 结果：**已在本机实测成功**（2026-12-31）
> 设备：SM-F7410 / b6q / 国行 / Android 17 + One UI 9.0 / `6.1.162-android14-11-3610365-abF7410ZCU4EZL7`
> 方式：**不解除 BL、不刷机、不写 boot**，纯内核漏洞（CVE-2026-98260）→ UMH → late-load KernelSU 3.2.5
> 重启即恢复原样（临时 root）

## 实测结果

```
$ adb shell su -c id
uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0
$ adb shell grep kernelsu /proc/modules
kernelsu 212992 0 - Live 0x0000000000000000 (O)
$ getprop ro.boot.warranty_bit ; getprop ro.boot.verifiedbootstate ; getprop ro.boot.flash.locked
0   green   1
```

KNOX 未熔断（warranty_bit=0、verifiedbootstate=green），bootloader 仍为锁定（flash.locked=1）。

## 为什么原来那套脚本不行

- 原脚本是 CVE-2026-43499（GhostLock），只对 ≤6.1.145 有效；本机 6.1.162 已修复，且载荷按韩版 F741NKSU4EZIH 定标。
- 本机需要第二代引擎 **CVE-2026-98260**（posix-cpu-timers UAF，One UI 9 / 6.1.162）。
- RootMyS24 等公开项目里**还没有 `3610365` 这个内核构建号的 98260 载荷**（截至 2026-12-26 main）。

## 这次是怎么做成的（关键步骤与两个坑）

1. **拿到同构建号内核**：GitHub issue #80 附件里有人上传了 `S9280ZCU6EZK5` 的 boot.img
   （内核串 `6.1.162-android14-11-3610365-abS9280ZCU6EZK5`，与国行 Z Flip6 同构建号 3610365）。
   SHA-256 `41C51B8D…69D7`，提取 raw kernel 38140416 B（`ARMd` Image，text_offset 0）。
2. **恢复符号定标**：`vmlinux-to-elf` 还原出 107,609 条 kallsyms 符号（base `0xffffffc008000000`）。
   反汇编 `do_timer_create` / `prepare_creds` / `dup_task_struct` 取 `kmem_cache_alloc*` 返回地址，
   与 RootMyS24 `docs/release-v3.8.0-alpha.3.md` 的 EZK1 表**完全一致**（相对 EZIF 三处 +0x1c）：

   | 常量 | 值 |
   |---|---|
   | `STATIC_TIMER_SITE` / `TIMER_SITE_LOW21` | `0xffffffc00819395c` / `0x19395c`（+0xa4 call 的返回地址） |
   | `CRED_SITE_STATIC` | `0xffffffc0080e5324`（prepare_creds+0x1c call 的返回地址） |
   | `UMH_EXEC_WORK_STATIC` | `0xffffffc0080d3bfc` |
   | 其余静态符号（`selinux_state` 0xa542618、`panic_on_warn` 0xa25ac08、`kdp_enable` 0x97c5f18、`system_unbound_wq` 0xa25ac60、`anon_pipe_buf_ops` 0x922ad50、`creds_fast_hash` 0xa5c6d08、`root_user`/`init_user_ns`/`init_ucounts`/`init_groups`） | 与 EZIF/EZK1 同址 |

   BTF 核对：cred=0xb0、task_struct=0x12c0(cred@0x838)、k_itimer=0x108、pipe/workqueue 布局均与 6.1.162 一致。
3. **重编 98260 载荷**：以 RootMyS24 的 `app/src/main/cpp/timer_samtimer.c` 为底，仅替换上面 4 个常量，
   用 NDK r29（clang 21）编译：
   ```
   aarch64-linux-android35-clang -O2 -static -pthread -s -Wl,--build-id=none -o libtimer timer_ezl7.c
   ```
   （**不加** `-DRMS_PHYS_SCAN`，e3q/b6q 直接信任 `KERNEL_PHYS_LOAD=0xa8000000 + slide`，与已实测的 EZIF 公共载荷一致）
4. **踩坑 A（最关键的隐蔽点）**：必须先把
   `/sys/kernel/tracing/buffer_size_kb` 写成 `65536`。
   App 流程里 UserService 会替你做；直接用命令行跑时默认只有 7 KB 环形缓冲，trace 立刻被冲掉，
   cred 泄漏会得到 `recs=0 → [-] cred leak failed`（看起来像偏移错，其实不是）。
5. **踩坑 B**：`umh_action.sh` 必须是 **LF** 换行。
   Windows 上 `git clone`（autocrlf）拿到的资产是 CRLF，推到手机后 root 阶段的脚本会静默失败，
   日志显示 `UMHPIPE_MISSING`；转成 LF 后同一份载荷立即打通 late-load。
6. **模式**：`umhpipe` 模式成功（timer UAF → pipe 读写 → 伪造 workqueue → `call_usermodehelper_exec_work`
   → `uhexec`（uid 0, u:r:kernel:s0）→ bind-mount ksud 3.2.5 到 `/system/bin/logcat` → `late-load --ephemeral --allow-shell`）。
   `fake` 模式在本机两次都停在 `kdp_enable` alias 的 plant 处 panic，暂不推荐。
7. **装管理器**：装官方 **KernelSU v3.2.5（32525）** 管理器后 `/system/bin/su` 出现，`su -c id` 通过
   （必须与驱动 32525 版本匹配，且只认官方签名）。

## 日常使用

1. 手机用 USB 连电脑，点亮并解锁屏幕（允许 USB 调试）。
2. 双击 `root-ezl7.bat`（或 `powershell -File root-ezl7.ps1`），等它自己跑完（约 2 分钟，建议期间别动手机）。
3. 看到 `ROOT OK: uid=0(root) ... context=u:r:ksu:s0` 即成功。
4. 重启后 root 消失，重新双击一次即可。

注意：
- **同一个 boot 只能跑一次**。失败/自动重启后，等开机完成 2 分钟再跑。
- 成功后 exploit 会留一个 parked 进程占着内核页（`PARKED`），**用完请重启**；期间别强杀 libtimer。
- 不要在 KernelSU 管理器里点「安装/刷入」（那是写 boot 的永久安装套路）。
- root 期间 SELinux 会被短暂置为 permissive，结束后由 ksud 恢复 Enforcing。
- 概率性内核漏洞，偶发 panic 自动重启属正常，重试即可（数据不受影响）。

## 目录内容

| 文件 | 说明 |
|---|---|
| `../root-ezl7.bat` / `../root-ezl7.ps1` | 一键 root 脚本（自动找 adb、校验内核构建号、设置 64MB trace、推送并启动、装管理器、验证 su） |
| `libtimer` | 为 3610365 重编的 98260 载荷（463,480 B，sha256 `6b563424…c2cd5`） |
| `uhexec` | UMH root 辅助执行器 |
| `umh_action.sh` | root 阶段脚本（**LF 换行修复版**） |
| `ksud-32525` | KernelSU 3.2.5 KDP 补丁版 late-load 守护（含 android14-6.1 模块） |
| `KernelSU_v3.2.5_32525.apk` | 官方管理器（sha256 `1417081413bf…b916`） |
| `src/timer_ezl7.c` | 适配后的载荷源码（仅改 4 处常量） |
| `evidence-run.log` / `evidence-umh-kdp.log` | 本次成功实测的现场日志 |

设备端落盘位置：`/data/local/tmp/w/{libtimer,uhexec,umh_action.sh,ksud}`、`/data/local/tmp/ksud-s25u-kdp`、
`/data/local/tmp/.ksud-stage`、`/data/local/tmp/samtimer/ksud`（都在 /data/local/tmp，重启不丢，可直接复用）。

## 手机端方案（不用电脑，用 Shizuku 获取 shell 权限）

已经做好并安装到手机上的 APK：**`ezl7-shizuku-root.apk`**（包名 `cn.ezl7.shizuroot`，桌面名「ezl7 临时root」）。

原理：Android 上 Shizuku 本身就是以 **uid 2000 (shell)** 身份运行的服务进程
（实测其进程 Groups 含 `3012 readtracefs`，与 adb shell 完全一致），
所以让它代跑同样的 shell 命令即可，截图/命令与电脑版等价；App 通过 Shizuku 的远程进程接口执行：
推送内嵌资产（libtimer / uhexec / umh_action.sh / ksud）→ 设 64MB trace 缓冲 →
`setsid ./libtimer umhpipe` → 轮询 `/proc/modules` → `su -c id` 验证。
App 内已内置“同一 boot 只允许一次”的标记检查（`/data/local/tmp/w/.shizuku_boot_id`）。

### 每次重启后怎么用（全程手机，无需电脑）

1. 先启动 Shizuku：打开 Shizuku App → 按提示用**无线调试**启动（Android 11+ 可在本机配对，不用电脑）。
   Shizuku 显示“正在运行”即可。
2. 打开「ezl7 临时root」→ 点「开始临时 ROOT」→ 首次会弹 Shizuku 授权，点「允许」。
3. 等约 10~60 秒，App 日志出现 `ROOT OK: uid=0(root) ... context=u:r:ksu:s0` 即成功。
4. 想要 `su` 给其他 App 授权，用已装好的 KernelSU 3.2.5 (32525) 管理器；**不要点管理器里的「安装/刷入」**。
5. 用完重启即可恢复原样；下次再用重复 1~3。

### 已验证部分与注意

- **已完整实测（2026-12-31）**：重启到无 root 的干净 boot（`kernelsu` 模块数 0、`su` 不存在，
  Shizuku 自动运行），打开本 App 点「开始临时 ROOT」，App 日志完整走到：
  `trace buffer_size_kb=65538` → `启动 98260 载荷` → `KernelSU 模块已加载！等待 su 就绪…` →
  `ROOT OK: uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0`；
  随后 `grep kernelsu /proc/modules` 为 Live，`warranty_bit=0 / verifiedbootstate=green / flash.locked=1`。
  全程只在电脑上用 adb 点了一下界面按钮，手机端命令链完全由 App 经 Shizuku（uid 2000，组含 3012 readtracefs）执行。
- App 不会自动装管理器：如 `su` 不可用，请确认 KernelSU v3.2.5 (32525) 管理器仍在（本机已装）。
- 源码在 `app-src/`（MainActivity.java + AndroidManifest.xml），编译用 aapt2/javac/d8/apksigner，debug 签名；APK 位于 `ezl7-shizuku-root.apk`（sha256 `2704c43a…f62e`）。
- 本机 Shizuku 在开机后会自动启动（实测重启后 `shizuku_server` 自动在跑）；若某次重启后没有自动启动，打开 Shizuku App 用「无线调试」启动一次即可，同样不需要电脑。
