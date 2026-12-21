package in.aapnogaon.mobile;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.provider.Settings;
import androidx.core.content.FileProvider;
import io.flutter.plugin.common.MethodChannel;
import java.io.*;
import java.net.URL;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.concurrent.atomic.AtomicBoolean;
import javax.net.ssl.HttpsURLConnection;

final class PreviewUpdate {
    private static final AtomicBoolean busy = new AtomicBoolean();
    private final Activity activity;
    private final File dir;
    private final File apk;
    private final File partial;
    private int expected;
    private String digest;
    private String version;
    private MethodChannel.Result reply;

    private static long currentCode(Activity a) {
        try { return a.getPackageManager().getPackageInfo(a.getPackageName(),0).getLongVersionCode(); }
        catch (PackageManager.NameNotFoundException e) { return 0; }
    }

    PreviewUpdate(Activity activity) {
        this.activity = activity;
        dir = new File(activity.getCacheDir(), "updates");
        apk = new File(dir, "release.apk");
        partial = new File(dir, "release.part");
        if (!busy.get()) {
            partial.delete();
            if (apk.exists()) {
                PackageInfo info = activity.getPackageManager().getPackageArchiveInfo(apk.getPath(), 0);
                if (info == null || info.getLongVersionCode() <= currentCode(activity)) apk.delete();
            }
        }
    }

    private boolean verified(File file) throws Exception {
        if (!file.isFile()) return false;
        MessageDigest hash = MessageDigest.getInstance("SHA-256");
        byte[] buf = new byte[65536];
        try (InputStream in = new FileInputStream(file)) {
            for (int n; (n = in.read(buf)) != -1;) hash.update(buf, 0, n);
        }
        StringBuilder hex = new StringBuilder();
        for (byte b : hash.digest()) hex.append(String.format("%02x", b & 255));
        if (!digest.equals(hex.toString())) return false;
        PackageManager pm = activity.getPackageManager();
        PackageInfo self = pm.getPackageInfo(activity.getPackageName(), PackageManager.GET_SIGNING_CERTIFICATES);
        PackageInfo next = pm.getPackageArchiveInfo(file.getPath(), PackageManager.GET_SIGNING_CERTIFICATES);
        return next != null && next.signingInfo != null && self.signingInfo != null
            && self.packageName.equals(next.packageName) && version.equals(next.versionName)
            && next.getLongVersionCode() == expected && expected > self.getLongVersionCode()
            && Arrays.equals(next.signingInfo.getApkContentsSigners(), self.signingInfo.getApkContentsSigners());
    }

    private void download() throws Exception {
        URL url = new URL("https://github.com/labishbardiya/aapna-gaon/releases/download/v"
            + version + "/Aapna-Gaon-" + version + ".apk");
        for (int hop = 0; hop < 5; hop++) {
            if (!"https".equals(url.getProtocol()) || !("github.com".equals(url.getHost())
                    || url.getHost().endsWith(".githubusercontent.com"))) throw new IOException();
            HttpsURLConnection c = (HttpsURLConnection) url.openConnection();
            try {
                c.setInstanceFollowRedirects(false);
                c.setConnectTimeout(15000);
                c.setReadTimeout(30000);
                int status = c.getResponseCode();
                if (status >= 300 && status < 400) {
                    url = new URL(url, c.getHeaderField("Location"));
                    continue;
                }
                if (status != 200) throw new IOException();
                try (InputStream in = c.getInputStream(); FileOutputStream out = new FileOutputStream(partial)) {
                    byte[] buf = new byte[65536];
                    long total = 0;
                    for (int n; (n = in.read(buf)) != -1;) {
                        total += n;
                        if (total > 150000000) throw new IOException();
                        out.write(buf, 0, n);
                    }
                }
                if (!partial.renameTo(apk)) throw new IOException();
                return;
            } finally { c.disconnect(); }
        }
        throw new IOException();
    }

    void start(String version, Integer code, String digest, MethodChannel.Result result) {
        if (code == null || version == null || !version.matches("[0-9]+[.][0-9]+[.][0-9]+")
                || digest == null || !digest.matches("[a-f0-9]{64}") || !busy.compareAndSet(false, true)) {
            result.error("update", "Invalid or pending update", null);
            return;
        }
        this.version = version;
        this.expected = code;
        this.digest = digest;
        reply = result;
        new Thread(() -> {
            try {
                if (!verified(apk)) {
                    apk.delete();
                    if (!dir.isDirectory() && !dir.mkdirs()) throw new IOException();
                    download();
                    if (!verified(apk)) throw new IOException();
                }
                activity.runOnUiThread(() -> install(true));
            } catch (Exception failure) {
                partial.delete();
                apk.delete();
                activity.runOnUiThread(() -> finish(false));
            }
        }, "gaon-update").start();
    }

    void install(boolean ask) {
        if (reply == null) return;
        try {
            if (!activity.getPackageManager().canRequestPackageInstalls()) {
                if (!ask) { finish(false); return; }
                activity.startActivityForResult(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:" + activity.getPackageName())), 519);
                return;
            }
            Uri uri = FileProvider.getUriForFile(activity, activity.getPackageName()+".camera", apk);
            activity.startActivity(new Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
            finish(true);
        } catch (Exception failure) { finish(false); }
    }

    void finish(boolean success) {
        if (reply == null) return;
        MethodChannel.Result result = reply;
        reply = null;
        busy.set(false);
        if (success) result.success(null);
        else result.error("update", "Update unavailable", null);
    }
}
