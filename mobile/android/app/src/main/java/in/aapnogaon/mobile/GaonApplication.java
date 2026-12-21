package in.aapnogaon.mobile;

import android.app.Application;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.content.Context;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import com.google.firebase.messaging.FirebaseMessaging;

public final class GaonApplication extends Application {
    private static final String PROJECT = "aapno-gaon-push-152467ab";
    private static final String SENDER = "601102324416";

    @Override public void onCreate() {
        super.onCreate();
        // Restore the default app even when Play Services starts only a receiver.
        var prefs = getSharedPreferences("bloodPush", Context.MODE_PRIVATE);
        if (configure(prefs.getString("appId",""), prefs.getString("apiKey",""))) {
            finishPushTest(); // Recover a test interrupted by process death.
        }
    }

    boolean configure(String appId, String apiKey) {
        if (appId == null || apiKey == null || !appId.startsWith("1:"+SENDER+":android:")
            || !apiKey.matches("AIza[A-Za-z0-9_-]{35}")) return false;
        try {
            if (FirebaseApp.getApps(this).isEmpty()) {
                FirebaseOptions options = new FirebaseOptions.Builder().setProjectId(PROJECT)
                    .setApplicationId(appId).setGcmSenderId(SENDER).setApiKey(apiKey).build();
                FirebaseApp.initializeApp(this, options);
                getSharedPreferences("bloodPush", Context.MODE_PRIVATE).edit()
                    .putString("appId", appId).putString("apiKey", apiKey).apply();
            }
            NotificationManager manager = getSystemService(NotificationManager.class);
            manager.createNotificationChannel(new NotificationChannel("blood_requests",
                "खून की ज़रूरत · Blood requests", NotificationManager.IMPORTANCE_HIGH));
            manager.createNotificationChannel(new NotificationChannel("issue_updates",
                "मेरी रिपोर्ट · Issue updates", NotificationManager.IMPORTANCE_HIGH));
            return true;
        } catch (RuntimeException e) {
            android.util.Log.w("GaonPush","Notifications unavailable");
            return false;
        }
    }

    private final java.util.Set<String> desired = new java.util.HashSet<>();
    private final java.util.Set<String> subscribed = new java.util.HashSet<>();

    void follow(java.util.List<String> topics) {
        for (String topic : topics) {
            if (topic.matches("gi_[0-9a-f]{64}")) desired.add(topic);
        }
        if (FirebaseApp.getApps(this).isEmpty() ||
            !getSystemService(NotificationManager.class).areNotificationsEnabled()) return;
        for (String topic : desired) {
            if (!subscribed.add(topic)) continue;
            FirebaseMessaging.getInstance().subscribeToTopic(topic).addOnCompleteListener(task -> {
                if (!task.isSuccessful()) subscribed.remove(topic);
                android.util.Log.i("GaonPush",task.isSuccessful() ? "Issue subscribed" : "Issue subscription failed");
            });
        }
    }

    private static final String TEST_TOPIC = "temporaryTestTopic";
    private final android.os.Handler timer = new android.os.Handler(android.os.Looper.getMainLooper());
    private final Runnable expireTest = this::finishPushTest;

    void startPushTest(io.flutter.plugin.common.MethodChannel.Result result) {
        var prefs = getSharedPreferences("bloodPush", Context.MODE_PRIVATE);
        if (FirebaseApp.getApps(this).isEmpty() || prefs.contains(TEST_TOPIC) ||
            !getSystemService(NotificationManager.class).areNotificationsEnabled()) {
            result.success(null);
            return;
        }
        byte[] bytes = new byte[32];
        new java.security.SecureRandom().nextBytes(bytes);
        String topic = "gi_" + String.format(java.util.Locale.ROOT, "%064x", new java.math.BigInteger(1, bytes));
        prefs.edit().putString(TEST_TOPIC, topic).apply();
        timer.postDelayed(expireTest, 300_000);
        FirebaseMessaging.getInstance().subscribeToTopic(topic).addOnCompleteListener(task -> {
            boolean current = topic.equals(prefs.getString(TEST_TOPIC, null));
            if (task.isSuccessful() && current) {
                result.success(topic);
            } else {
                if (current) finishPushTest();
                result.success(null);
            }
        });
    }

    void finishPushTest() {
        timer.removeCallbacks(expireTest);
        var prefs = getSharedPreferences("bloodPush", Context.MODE_PRIVATE);
        String topic = prefs.getString(TEST_TOPIC, null);
        if (topic == null || !topic.matches("gi_[0-9a-f]{64}")) return;
        // Keep the marker until FCM confirms cleanup, even across restarts.
        FirebaseMessaging.getInstance().unsubscribeFromTopic(topic).addOnSuccessListener(unused -> {
            if (topic.equals(prefs.getString(TEST_TOPIC, null))) prefs.edit().remove(TEST_TOPIC).apply();
        });
    }

    void subscribe() {
        if (!getSystemService(NotificationManager.class).areNotificationsEnabled()) return;
        FirebaseMessaging.getInstance().setAutoInitEnabled(true);
        follow(java.util.Collections.emptyList());
        FirebaseMessaging.getInstance().subscribeToTopic("gaon_blood_v1")
            .addOnCompleteListener(task -> android.util.Log.i("GaonPush",
                task.isSuccessful() ? "Subscribed" : "Subscription unavailable"));
    }
}
