package cn.ezl7.shizuroot;

import android.app.Activity;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.io.InputStream;
import java.io.OutputStream;
import java.lang.reflect.Method;

import rikka.shizuku.Shizuku;
import rikka.shizuku.ShizukuRemoteProcess;

/**
 * Temporary root for SM-F7410 (F7410ZCU4EZL7, kernel 6.1.162-3610365) via Shizuku.
 * Runs the 98260 payload as uid 2000 shell using Shizuku's remote process API.
 * No PC needed once Shizuku is running on the phone.
 */
public class MainActivity extends Activity {

    private TextView logView;
    private Button rootBtn;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private volatile boolean running = false;

    private final Shizuku.OnRequestPermissionResultListener permListener =
            new Shizuku.OnRequestPermissionResultListener() {
                @Override
                public void onRequestPermissionResult(int requestCode, int grantResult) {
                    if (grantResult == PackageManager.PERMISSION_GRANTED) {
                        append("Shizuku 权限已授予");
                        startRootFlow();
                    } else {
                        append("Shizuku 权限被拒绝，请重新点击并允许");
                    }
                }
            };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        int pad = dp(12);
        root.setPadding(pad, pad, pad, pad);

        TextView title = new TextView(this);
        title.setText("ezl7 临时 root（SM-F7410 / F7410ZCU4EZL7）");
        title.setTextSize(18);
        title.setTypeface(null, Typeface.BOLD);
        root.addView(title);

        TextView hint = new TextView(this);
        hint.setText("原理：CVE-2026-98260 内核漏洞 → late-load KernelSU 3.2.5（重启即消失，不碰 BL）。\n需要 Shizuku 正在运行。一次开机只能试一次，失败请重启手机后再点。");
        hint.setTextSize(12);
        hint.setPadding(0, dp(6), 0, dp(8));
        root.addView(hint);

        rootBtn = new Button(this);
        rootBtn.setText("开始临时 root");
        rootBtn.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                onRootClicked();
            }
        });
        root.addView(rootBtn);

        ScrollView sv = new ScrollView(this);
        logView = new TextView(this);
        logView.setTextSize(11);
        logView.setTypeface(Typeface.MONOSPACE);
        logView.setTextIsSelectable(true);
        sv.addView(logView, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        root.addView(sv, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        setContentView(root);
        Shizuku.addRequestPermissionResultListener(permListener);
        append("准备就绪。Shizuku 运行状态：" + (safePing() ? "已连接" : "未连接/未运行"));
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        try { Shizuku.removeRequestPermissionResultListener(permListener); } catch (Throwable ignored) {}
    }

    private int dp(int v) {
        return (int) (v * getResources().getDisplayMetrics().density + 0.5f);
    }

    private boolean safePing() {
        try { return Shizuku.pingBinder(); } catch (Throwable t) { return false; }
    }

    private void append(final String line) {
        ui.post(new Runnable() {
            @Override public void run() {
                logView.append(line + "\n");
            }
        });
    }

    private void onRootClicked() {
        if (running) return;
        try {
            if (!Shizuku.pingBinder()) {
                append("Shizuku 未运行：请先在 Shizuku App 里启动服务（无线调试或已授权的 adb）。");
                return;
            }
            if (Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED) {
                append("向 Shizuku 申请权限，请在弹出的窗口里点「允许」…");
                Shizuku.requestPermission(0);
                return;
            }
        } catch (Throwable t) {
            append("Shizuku 接口异常：" + t);
            return;
        }
        startRootFlow();
    }

    private void startRootFlow() {
        if (running) return;
        running = true;
        ui.post(new Runnable() { @Override public void run() { rootBtn.setEnabled(false); } });
        Thread t = new Thread(new Runnable() {
            @Override public void run() {
                try {
                    runChain();
                } catch (Throwable e) {
                    append("异常：" + e);
                } finally {
                    running = false;
                    ui.post(new Runnable() { @Override public void run() { rootBtn.setEnabled(true); } });
                }
            }
        }, "ezl7-root");
        t.start();
    }

    // ---------- Shizuku shell plumbing ----------

    private static ShizukuRemoteProcess newProc(String[] cmd) throws Exception {
        Method m = Shizuku.class.getDeclaredMethod("newProcess",
                String[].class, String[].class, String.class);
        m.setAccessible(true);
        return (ShizukuRemoteProcess) m.invoke(null, cmd, null, null);
    }

    private static String readAll(InputStream in) {
        if (in == null) return "";
        StringBuilder sb = new StringBuilder();
        byte[] buf = new byte[8192];
        try {
            int n;
            while ((n = in.read(buf)) > 0) sb.append(new String(buf, 0, n, "UTF-8"));
        } catch (Throwable ignored) {}
        return sb.toString();
    }

    /** Run a shell command as uid 2000 via Shizuku; returns combined output. */
    private String sh(String script) throws Exception {
        ShizukuRemoteProcess p = newProc(new String[]{"/system/bin/sh", "-c", script});
        try { p.getOutputStream().close(); } catch (Throwable ignored) {}
        String out = readAll(p.getInputStream());
        String err = readAll(p.getErrorStream());
        try { p.waitFor(); } catch (Throwable ignored) {}
        if (err != null && err.length() > 0) out = out + err;
        return out.trim();
    }

    private void pushAsset(String assetName, String dest) throws Exception {
        InputStream in = getAssets().open(assetName);
        ShizukuRemoteProcess p = newProc(new String[]{"/system/bin/sh", "-c", "cat > '" + dest + "'"});
        OutputStream os = p.getOutputStream();
        byte[] buf = new byte[65536];
        int n;
        while ((n = in.read(buf)) > 0) os.write(buf, 0, n);
        os.flush();
        os.close();
        in.close();
        String out = readAll(p.getInputStream()) + readAll(p.getErrorStream());
        int rc = p.waitFor();
        if (rc != 0) throw new RuntimeException("push " + assetName + " -> " + dest + " rc=" + rc + " " + out);
    }

    // ---------- main chain ----------

    private void runChain() throws Exception {
        String ver = sh("cat /proc/version");
        append("内核：" + (ver.length() > 110 ? ver.substring(0, 110) + "…" : ver));
        if (ver.indexOf("6.1.162-android14-11-3610365-") < 0) {
            append("中止：内核不是 6.1.162-android14-11-3610365（本载荷只适配该构建号）。");
            return;
        }
        String model = sh("getprop ro.product.model");
        append("机型：" + model + " / 固件：" + sh("getprop ro.build.version.incremental"));
        if (!"SM-F7410".equals(model)) {
            append("警告：本载荷按 SM-F7410 定标，当前机型不同，仍继续尝试。");
        }

        String idNow = sh("su -c id 2>&1");
        if (idNow.indexOf("uid=0") >= 0) {
            append("已经是 root 状态：" + idNow);
            return;
        }

        String bootId = sh("cat /proc/sys/kernel/random/boot_id");
        String marker = sh("cat /data/local/tmp/w/.shizuku_boot_id 2>/dev/null");
        if (bootId.length() > 0 && bootId.equals(marker)) {
            append("本次开机已经试过一次。请重启手机，等 2 分钟后再点「开始」。");
            return;
        }

        append("推送载荷到 /data/local/tmp/w …");
        sh("mkdir -p /data/local/tmp/w /data/local/tmp/samtimer");
        pushAsset("libtimer", "/data/local/tmp/w/libtimer");
        pushAsset("uhexec", "/data/local/tmp/w/uhexec");
        pushAsset("umh_action.sh", "/data/local/tmp/w/umh_action.sh");
        pushAsset("ksud-32525", "/data/local/tmp/w/ksud");
        pushAsset("ksud-32525", "/data/local/tmp/ksud-s25u-kdp");
        pushAsset("ksud-32525", "/data/local/tmp/.ksud-stage");
        pushAsset("ksud-32525", "/data/local/tmp/samtimer/ksud");
        sh("chmod 755 /data/local/tmp/w/libtimer /data/local/tmp/w/uhexec /data/local/tmp/w/umh_action.sh /data/local/tmp/w/ksud /data/local/tmp/ksud-s25u-kdp /data/local/tmp/.ksud-stage /data/local/tmp/samtimer/ksud");

        String up = sh("cat /proc/uptime");
        append("系统运行时间：" + up);
        try {
            double sec = Double.parseDouble(up.split("\\s+")[0]);
            if (sec < 90) {
                int wait = (int) (90 - sec);
                append("刚开机不久，等待 " + wait + " 秒让系统空闲…");
                Thread.sleep(wait * 1000L);
            }
        } catch (Throwable ignored) {}

        // 64MB trace ring buffer is REQUIRED (default 7KB loses the cred-alloc records).
        String buf = sh("echo 65536 > /sys/kernel/tracing/buffer_size_kb; cat /sys/kernel/tracing/buffer_size_kb");
        append("trace buffer_size_kb=" + buf);

        sh("echo '" + bootId + "' > /data/local/tmp/w/.shizuku_boot_id");

        append("启动 98260 载荷（umhpipe），约需 10~60 秒…");
        sh("cd /data/local/tmp/w && rm -f run.log umh-kdp.log uhexec.log umh-action.log && setsid ./libtimer umhpipe > run.log 2>&1 < /dev/null & echo launched");

        boolean live = false;
        for (int i = 0; i < 45; i++) {
            Thread.sleep(2000);
            String mod = sh("grep -ci kernelsu /proc/modules 2>/dev/null");
            if (mod.length() > 0 && !mod.equals("0") && mod.indexOf("1") == 0) {
                live = true;
                break;
            }
            if (i % 5 == 4) {
                append("  …等待中（" + ((i + 1) * 2) + "s）");
            }
        }
        if (!live) {
            append("未检测到 kernelsu 模块，最后几行日志：");
            append(sh("tail -8 /data/local/tmp/w/run.log 2>/dev/null"));
            append("如手机自动重启或内核 panic，等开机完成 2 分钟后重试。");
            return;
        }

        append("KernelSU 模块已加载！等待 su 就绪…");
        String id = "";
        for (int i = 0; i < 20; i++) {
            id = sh("su -c id 2>&1");
            if (id.indexOf("uid=0") >= 0) break;
            Thread.sleep(1000);
        }
        if (id.indexOf("uid=0") >= 0) {
            append("ROOT OK: " + id);
            append("临时 root 已生效（重启消失）。如 su 不可用，请安装 KernelSU v3.2.5 (32525) 管理器。");
            append("用完建议重启；不要强杀 /data/local/tmp/w/libtimer。");
        } else {
            append("模块已加载但 su 还没就绪：" + id);
            append("请确认已安装官方 KernelSU v3.2.5 (32525) 管理器后再试/重进。");
        }
    }
}
