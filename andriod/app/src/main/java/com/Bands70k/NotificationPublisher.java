package com.Bands70k;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.media.AudioAttributes;
import android.os.Build;
import android.util.Log;

import androidx.core.app.NotificationManagerCompat;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.ObjectInputStream;
import java.io.ObjectOutputStream;
import java.util.HashMap;
import java.util.Iterator;
import java.util.Map;

/**
 * Receives local show-alert alarms and posts the notification.
 */


public class NotificationPublisher extends BroadcastReceiver {

    public static String NOTIFICATION = "notification";
    public static String TAG = "NotifLogs";
    private static final long DUPLICATE_WINDOW_MS = 60L * 60L * 1000L;
    private static final String ALERT_DUPLICATE_CACHE_FILE = "70kLocalAlertRecentFires.data";


    @Override
    public void onReceive(Context context, Intent intent) {
        NotificationManager notificationManager = (NotificationManager)context.getSystemService(Context.NOTIFICATION_SERVICE);

        Notification notification = readNotification(intent);
        final int intent_id= (int) System.currentTimeMillis();

        if (intent.getExtras() != null) {
            for (String index: intent.getExtras().keySet()){
                Log.d(TAG, "data: " + index + "=" + intent.getExtras().get(index));
            }
        }

        try {
            String message = intent.getStringExtra("messageText");
            if (message == null && intent.getExtras() != null && intent.getExtras().get("messageText") != null) {
                message = intent.getExtras().get("messageText").toString();
            }
            Log.d(TAG, "setingAlertString: " + message);
            MyFcmListenerService.messageString = message;

            if (shouldSuppressDuplicateLocalAlert(context, message)) {
                Log.w(TAG, "SUPPRESSED local duplicate alert (within 1h), messageText=\"" + message + "\"");
                return;
            }

            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) {
                Log.w(TAG, "Notifications are disabled; cannot show local show alert");
                return;
            }

            if (notification == null) {
                notification = buildFallbackNotification(context, message);
            }

            try {
                notificationManager.notify(intent_id, notification);
                recordLocalAlertFire(context, message);
            } catch (Exception error) {
                Log.d(TAG, error.getMessage());
            }
        } catch (Exception error){
            //Log.d(TAG, error.getMessage());
        }
    }

    private Notification readNotification(Intent intent) {
        if (Build.VERSION.SDK_INT >= 33) {
            return intent.getParcelableExtra(NOTIFICATION, Notification.class);
        }
        return intent.getParcelableExtra(NOTIFICATION);
    }

    private Notification buildFallbackNotification(Context context, String message) {
        ensureAlertChannel(context);

        Intent showApp = new Intent(context, showBands.class);
        PendingIntent launchApp = PendingIntent.getActivity(
                context,
                0,
                showApp,
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Notification.Builder builder;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder = new Notification.Builder(context, staticVariables.getNotificationChannelID());
        } else {
            builder = new Notification.Builder(context);
        }

        builder.setContentTitle(context.getString(R.string.app_name));
        builder.setContentText(message != null ? message : context.getString(R.string.app_name));
        builder.setSmallIcon(R.drawable.new_bands_70k_icon);
        builder.setContentIntent(launchApp);
        builder.setSound(staticVariables.alarmSound);
        builder.setAutoCancel(true);
        builder.setVibrate(new long[]{1000, 1000, 1000, 1000});
        return builder.build();
    }

    private void ensureAlertChannel(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        NotificationManager notificationManager = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
        if (notificationManager == null) {
            return;
        }
        if (notificationManager.getNotificationChannel(staticVariables.getNotificationChannelID()) != null) {
            return;
        }
        AudioAttributes att = new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .build();
        NotificationChannel channel = new NotificationChannel(
                staticVariables.getNotificationChannelID(),
                staticVariables.getNotificationChannelName(),
                NotificationManager.IMPORTANCE_HIGH);
        channel.setDescription(staticVariables.getNotificationChannelDescription());
        channel.setSound(staticVariables.alarmSound, att);
        channel.enableLights(true);
        channel.setLightColor(Color.RED);
        channel.enableVibration(true);
        notificationManager.createNotificationChannel(channel);
    }

    private File getRecentAlertFile(Context context) {
        File directory = new File(context.getFilesDir().getPath() + FileHandler70k.directoryName);
        if (!directory.exists()) {
            directory.mkdirs();
        }
        return new File(directory, ALERT_DUPLICATE_CACHE_FILE);
    }

    private Map<String, Long> loadRecentAlertFires(Context context) {
        Map<String, Long> recentFires = new HashMap<String, Long>();
        File file = getRecentAlertFile(context);
        if (!file.exists()) {
            return recentFires;
        }
        try {
            ObjectInputStream in = new ObjectInputStream(new FileInputStream(file));
            recentFires = (Map<String, Long>) in.readObject();
            in.close();
        } catch (Exception error) {
            Log.w(TAG, "Unable to load local alert duplicate cache: " + error.getMessage());
        }
        return recentFires;
    }

    private void saveRecentAlertFires(Context context, Map<String, Long> recentFires) {
        try {
            ObjectOutputStream out = new ObjectOutputStream(new FileOutputStream(getRecentAlertFile(context)));
            out.writeObject(recentFires);
            out.close();
        } catch (Exception error) {
            Log.w(TAG, "Unable to save local alert duplicate cache: " + error.getMessage());
        }
    }

    private void pruneOldEntries(Map<String, Long> recentFires, long nowMs) {
        Iterator<Map.Entry<String, Long>> iterator = recentFires.entrySet().iterator();
        while (iterator.hasNext()) {
            Map.Entry<String, Long> entry = iterator.next();
            Long firedAt = entry.getValue();
            if (firedAt == null || (nowMs - firedAt) > DUPLICATE_WINDOW_MS) {
                iterator.remove();
            }
        }
    }

    private boolean shouldSuppressDuplicateLocalAlert(Context context, String messageText) {
        if (messageText == null || messageText.trim().isEmpty()) {
            return false;
        }
        long nowMs = System.currentTimeMillis();
        Map<String, Long> recentFires = loadRecentAlertFires(context);
        pruneOldEntries(recentFires, nowMs);
        Long lastFiredAt = recentFires.get(messageText);
        boolean suppress = lastFiredAt != null && (nowMs - lastFiredAt) <= DUPLICATE_WINDOW_MS;
        if (!recentFires.isEmpty()) {
            saveRecentAlertFires(context, recentFires);
        }
        return suppress;
    }

    private void recordLocalAlertFire(Context context, String messageText) {
        if (messageText == null || messageText.trim().isEmpty()) {
            return;
        }
        long nowMs = System.currentTimeMillis();
        Map<String, Long> recentFires = loadRecentAlertFires(context);
        pruneOldEntries(recentFires, nowMs);
        recentFires.put(messageText, nowMs);
        saveRecentAlertFires(context, recentFires);
    }

}
