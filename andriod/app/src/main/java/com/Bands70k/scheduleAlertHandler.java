package com.Bands70k;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.media.AudioAttributes;
import java.util.concurrent.Future;
import android.os.Build;
import android.os.SystemClock;

import android.util.Log;

import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.ObjectInputStream;
import java.io.ObjectOutputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.Comparator;
import java.util.Date;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.TimeZone;

import static com.Bands70k.staticVariables.context;

/**
 * Handles scheduling and management of local notifications for band events.
 * Modernized to use ThreadManager instead of deprecated AsyncTask.
 */
public class scheduleAlertHandler {

    private static String staticBandName;
    private static final Object rebuildLock = new Object();
    private static volatile boolean rerunRequested = false;
    private static final long FIVE_DAY_WINDOW_MS = 5L * 24L * 60L * 60L * 1000L;
    private static Map<String, String> defaultAttendanceSnapshot = new HashMap<String, String>();
    private Map<Integer, String> alarmStorageStringHash = new HashMap<Integer, String>();

    /**
     * Rebuild local show alerts from the current schedule, ranks, and attendance.
     * Safe to call from launch, true sleep, and true wake.
     */
    public static void rebuildLocalAlerts(String reason) {
        Log.i("SchedNotications", "rebuildLocalAlerts reason=" + reason);
        new scheduleAlertHandler().execute();
    }

    /**
     * Default constructor for scheduleAlertHandler. Sets up notification channels if needed.
     */
    public scheduleAlertHandler(){

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {

            NotificationManager notificationManager = (NotificationManager)context.getSystemService(Context.NOTIFICATION_SERVICE);

            AudioAttributes att = new AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .build();

            int importance = NotificationManager.IMPORTANCE_HIGH;
            NotificationChannel mChannel = new NotificationChannel(staticVariables.getNotificationChannelID(), staticVariables.getNotificationChannelName(), importance);
            mChannel.setDescription(staticVariables.getNotificationChannelDescription());
            mChannel.setSound(staticVariables.alarmSound, att);
            mChannel.enableLights(true);
            mChannel.setLightColor(Color.RED);
            mChannel.enableVibration(true);
            mChannel.setVibrationPattern(new long[]{100, 200, 300, 400, 500, 400, 300, 200, 400});
            mChannel.setShowBadge(true);
            mChannel.setLockscreenVisibility(1);
            mChannel.setImportance(NotificationManager.IMPORTANCE_HIGH);
            notificationManager.createNotificationChannel(mChannel);
        }
    }

    /**
     * Executes the alert scheduling operation in the background.
     * Modern replacement for AsyncTask.execute().
     * @return Future representing the background task.
     */
    public Future<?> execute() {
        return ThreadManager.getInstance().executeGeneral(this::scheduleAlerts);
    }
    
    /**
     * Executes the alert scheduling with completion callback.
     * @param onComplete Optional callback to run when scheduling completes.
     * @return Future representing the background task.
     */
    public Future<?> execute(Runnable onComplete) {
        return ThreadManager.getInstance().executeGeneralWithCallbacks(
            this::scheduleAlerts,
            null, // no pre-execute needed
            onComplete
        );
    }

    /**
     * Schedules alerts for all upcoming events based on user preferences.
     */
    public void scheduleAlerts(){
        synchronized (rebuildLock) {
            if (staticVariables.schedulingAlert) {
                rerunRequested = true;
                Log.d("SchedNotications", "scheduleAlerts already running; rerun requested");
                return;
            }
            staticVariables.schedulingAlert = true;
        }

        boolean rerunAfterFinish = false;
        try {
            do {
                synchronized (rebuildLock) {
                    rerunRequested = false;
                }
                rebuildAlertsWithoutClearingFirst();
            } while (consumeRerunRequest());
        } finally {
            synchronized (rebuildLock) {
                staticVariables.schedulingAlert = false;
                if (rerunRequested) {
                    rerunRequested = false;
                    rerunAfterFinish = true;
                }
            }
        }
        if (rerunAfterFinish) {
            scheduleAlerts();
        }
    }

    private boolean consumeRerunRequest() {
        synchronized (rebuildLock) {
            return rerunRequested;
        }
    }

    /**
     * Builds the desired alert map, schedules those alarms, then cancels only stale IDs.
     * Existing alarms stay in place until replacements are scheduled.
     */
    private void rebuildAlertsWithoutClearingFirst() {
        if (BandInfo.scheduleRecords == null || BandInfo.scheduleRecords.keySet().size() == 0) {
            Log.d("SchedNotications", "scheduleAlerts skipped — schedule data is empty");
            return;
        }

        Map<Integer, String> previousAlarms = loadAlarmStringStorage();
        Map<Integer, String> nextAlarms = new HashMap<Integer, String>();
        Map<String, Integer> idsByAlertKey = LocalAlertAlarmIds.invert(previousAlarms);
        int[] nextAlarmId = new int[]{LocalAlertAlarmIds.nextId(previousAlarms)};
        alarmStorageStringHash.clear();
        staticVariables.alertMessages.clear();
        loadDefaultAlertData();

        long nowMs = Calendar.getInstance().getTime().getTime();
        long currentEpoch = nowMs / 1000;
        boolean anyEventInWindow = hasEventStartingWithinFiveDays(nowMs);

        if (!anyEventInWindow) {
            Log.i("SchedNotications", "No events start within 5 days — pruning local show alerts");
            saveAlarmStrings(nextAlarms);
            cancelAlarms(previousAlarms);
            return;
        }

        List<PendingAlertCandidate> candidates = new ArrayList<PendingAlertCandidate>();
        for (String bandName : BandInfo.scheduleRecords.keySet()) {
            Iterator entries = BandInfo.scheduleRecords.get(bandName).scheduleByTime.entrySet().iterator();
            while (entries.hasNext()) {
                Map.Entry thisEntry = (Map.Entry) entries.next();
                Object key = thisEntry.getKey();

                scheduleHandler scheduleDetails = BandInfo.scheduleRecords.get(bandName).scheduleByTime.get(key);
                shipNotifications.unuiqueNumber++;

                Long eventStartMs = scheduleDetails.getEpochStart();
                if (eventStartMs == null || eventStartMs <= 0) {
                    eventStartMs = Long.valueOf(key.toString());
                }
                if (!eventStartsWithinFiveDays(eventStartMs, nowMs)) {
                    continue;
                }

                boolean showAlerts = scheduleAlertHandler.showAlert(scheduleDetails, bandName);
                if (eventStartMs > 0 && showAlerts) {
                    candidates.add(new PendingAlertCandidate(bandName, scheduleDetails, eventStartMs));
                }
            }
        }

        Collections.sort(candidates, new Comparator<PendingAlertCandidate>() {
            @Override
            public int compare(PendingAlertCandidate left, PendingAlertCandidate right) {
                int byTime = Long.compare(left.eventStartMs, right.eventStartMs);
                if (byTime != 0) {
                    return byTime;
                }
                return left.alertKey.compareTo(right.alertKey);
            }
        });

        for (PendingAlertCandidate candidate : candidates) {
            scheduleHandler scheduleDetails = candidate.scheduleDetails;
            String bandName = candidate.bandName;
            String alertMessage = bandName + " has a " + scheduleDetails.getShowType() + " in " + staticVariables.preferences.getMinBeforeToAlert() + " min at the " + scheduleDetails.getShowLocation();
            long alertTimeSeconds = candidate.eventStartMs / 1000;
            int delay = (int) (alertTimeSeconds - currentEpoch) - (((staticVariables.preferences.getMinBeforeToAlert()) * 60));

            Log.d("SchedNotications", bandName + " Alerttime of Epoch is " + String.valueOf(alertTimeSeconds) + " - " + currentEpoch + " delay is " + delay);

            if (delay <= 0) {
                int latenessSeconds = -delay;
                if (latenessSeconds <= 300) {
                    Log.d("SchedNotications", "Late-window alert (" + latenessSeconds + "s late) for " + bandName + " - scheduling immediate fire");
                    delay = 1;
                } else {
                    Log.d("SchedNotications", bandName + " alert skipped - stale by " + latenessSeconds + "s (>300s)");
                    delay = -1;
                }
            }

            if (delay > 0) {
                int alarmId = LocalAlertAlarmIds.allocate(candidate.alertKey, idsByAlertKey, nextAlarmId);
                sendLocalAlert(alertMessage, delay, candidate.alertKey, alarmId);
            } else {
                Log.d("SchedNotications", bandName + " delay is too long or short " + String.valueOf(delay));
            }
        }

        nextAlarms.putAll(alarmStorageStringHash);
        saveAlarmStrings(nextAlarms);
        cancelAlarms(LocalAlertAlarmIds.staleAlarms(previousAlarms, nextAlarms));
    }

    private static final class PendingAlertCandidate {
        final String bandName;
        final scheduleHandler scheduleDetails;
        final long eventStartMs;
        final String alertKey;

        PendingAlertCandidate(String bandName, scheduleHandler scheduleDetails, long eventStartMs) {
            this.bandName = bandName;
            this.scheduleDetails = scheduleDetails;
            this.eventStartMs = eventStartMs;
            this.alertKey = bandName
                    + "|" + scheduleDetails.getShowDay()
                    + "|" + scheduleDetails.getShowType()
                    + "|" + scheduleDetails.getShowLocation()
                    + "|" + scheduleDetails.getEpochStart();
        }
    }

    private boolean hasEventStartingWithinFiveDays(long nowMs) {
        for (String bandName : BandInfo.scheduleRecords.keySet()) {
            if (BandInfo.scheduleRecords.get(bandName) == null || BandInfo.scheduleRecords.get(bandName).scheduleByTime == null) {
                continue;
            }
            for (Object key : BandInfo.scheduleRecords.get(bandName).scheduleByTime.keySet()) {
                scheduleHandler scheduleDetails = BandInfo.scheduleRecords.get(bandName).scheduleByTime.get(key);
                Long eventStartMs = scheduleDetails != null ? scheduleDetails.getEpochStart() : null;
                if (eventStartMs == null || eventStartMs <= 0) {
                    try {
                        eventStartMs = Long.valueOf(key.toString());
                    } catch (Exception ignored) {
                        continue;
                    }
                }
                if (eventStartsWithinFiveDays(eventStartMs, nowMs)) {
                    return true;
                }
            }
        }
        return false;
    }

    private boolean eventStartsWithinFiveDays(long eventStartMs, long nowMs) {
        long delta = eventStartMs - nowMs;
        return delta >= 0 && delta <= FIVE_DAY_WINDOW_MS;
    }

    private void cancelAlarms(Map<Integer, String> alarms) {
        if (alarms == null || alarms.isEmpty()) {
            return;
        }
        try {
            AlarmManager clearAlarm = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
            for (Integer id : alarms.keySet()) {
                String alertKey = alarms.get(id);
                Notification tempNotification = getNotification(context.getString(R.string.app_name));
                Intent notificationIntent = new Intent(context, NotificationPublisher.class);
                notificationIntent.putExtra(NotificationPublisher.NOTIFICATION, tempNotification);
                notificationIntent.putExtra("messageText", context.getString(R.string.app_name));
                notificationIntent.setAction(alertKey);
                PendingIntent pendingIntent = PendingIntent.getBroadcast(
                        context,
                        id,
                        notificationIntent,
                        PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
                Log.d("clearLocalAlerts", "Clearing alert " + id.toString());
                clearAlarm.cancel(pendingIntent);
            }
        } catch (Exception error) {
            Log.e("SchedNotications", "Failed pruning stale alerts " + error.getLocalizedMessage());
        }
    }

    /**
     * Sends a local notification alert after a specified delay.
     * @param alertMessage The message to display.
     * @param delay The delay in seconds before the alert is shown.
     */
    public void sendLocalAlert(String alertMessage, int delay, String alertKey, int alarmId){

        // De-duplicate by unique event key, not user-facing message text.
        if (staticVariables.alertMessages.contains(alertKey) == false) {

            //delay = delay + 60;
            staticVariables.alertMessages.add(alertKey);
            int delayInMilliSeconds = delay * 1000;

            Log.e("SendLocalAlert", "alertMessage = " + alertMessage + " delay = " + delay + " alarmId = " + alarmId + " alertKey=" + alertKey);

            Notification notifyMessage = this.getNotification(alertMessage);
            this.scheduleNotification(notifyMessage, delayInMilliSeconds, alarmId, alertMessage, alertKey);
        }
    }

    /**
     * Schedules a notification with the given parameters.
     * @param notification The notification to schedule.
     * @param delay The delay in milliseconds before the notification is shown.
     * @param unuiqueID The unique ID for the notification.
     * @param content The content/message for the notification.
     */
    public void scheduleNotification(Notification notification, int delay, int unuiqueID, String content, String alertKey) {

        try {
            Intent notificationIntent = new Intent(context, NotificationPublisher.class);
            notificationIntent.putExtra(String.valueOf(delay), 1);
            notificationIntent.putExtra(NotificationPublisher.NOTIFICATION, notification);
            notificationIntent.putExtra("messageText", content);
            notificationIntent.setAction(alertKey);


            PendingIntent pendingIntent = PendingIntent.getBroadcast(
                    context,
                    unuiqueID,
                    notificationIntent,
                    PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

            AlarmManager alarmManager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
            long triggerAtRtc = System.currentTimeMillis() + delay;
            boolean canExact = true;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                canExact = alarmManager.canScheduleExactAlarms();
            }

            if (canExact) {
                Intent showApp = new Intent(context, showBands.class);
                PendingIntent showIntent = PendingIntent.getActivity(
                        context,
                        unuiqueID,
                        showApp,
                        PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
                AlarmManager.AlarmClockInfo alarmClockInfo =
                        new AlarmManager.AlarmClockInfo(triggerAtRtc, showIntent);
                Log.d("SendLocalAlert", "Using setAlarmClock at " + String.valueOf(triggerAtRtc));
                alarmManager.setAlarmClock(alarmClockInfo, pendingIntent);
            } else {
                long futureInMillis = SystemClock.elapsedRealtime() + delay;
                Log.w("SendLocalAlert", "Exact alarms unavailable; using setAndAllowWhileIdle at " + String.valueOf(futureInMillis));
                alarmManager.setAndAllowWhileIdle(
                        AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        futureInMillis,
                        pendingIntent);
            }

            alarmStorageStringHash.put(unuiqueID, alertKey);

        } catch (Exception error){
            Log.d("NotifLogs", "Encountered issue scheduling alert " + error.getMessage());
        }

    }

    public Notification getNotification(String content) {

        Log.d("NotifLogs", "Scheduled alert to day " + context.getPackageName());

        Intent showApp = new Intent(context, showBands.class);
        //Uri defaultSoundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION);

        PendingIntent launchApp = PendingIntent.getActivity(
                context,
                0,
                showApp,
                PendingIntent.FLAG_IMMUTABLE);

        Notification.Builder builder = new Notification.Builder(context);

        builder.setContentTitle(context.getString(R.string.app_name));
        builder.setContentText(content);
        builder.setSmallIcon(getNotificationIcon());
        builder.setContentIntent(launchApp);
        builder.setSound(staticVariables.alarmSound);
        builder.setAutoCancel(true);
        builder.setVibrate(new long[]{1000,1000,1000,1000});
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setChannelId(staticVariables.getNotificationChannelID());
        }

        return builder.build();
    }

    private int getNotificationIcon() {

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            return R.drawable.new_bands_70k_icon;

        } else {
            return R.drawable.alert_icon;
        }
    }

    private static void loadDefaultAlertData() {
        rankStore.invalidateDefaultRankingsCache();
        rankStore.getDefaultBandRankings();
        showsAttended attendanceLoader = staticVariables.attendedHandler != null
                ? staticVariables.attendedHandler
                : new showsAttended();
        Map<String, String> loaded = attendanceLoader.loadDefaultShowsAttended();
        defaultAttendanceSnapshot = loaded != null ? loaded : new HashMap<String, String>();
        Log.d("SchedNotications", "Loaded Default profile data for alerts: ranks="
                + rankStore.getDefaultBandRankings().size()
                + " attendance=" + defaultAttendanceSnapshot.size());
    }

    public static boolean showAlert(scheduleHandler scheduleDetails, String bandName) {

        staticBandName = bandName;
        Calendar cal = Calendar.getInstance();

        showsAttended attendanceLoader = staticVariables.attendedHandler != null
                ? staticVariables.attendedHandler
                : new showsAttended();
        String attendStatus = attendanceLoader.getShowAttendedStatusFromMap(
                defaultAttendanceSnapshot,
                bandName,
                scheduleDetails.getShowLocation(),
                scheduleDetails.getStartTimeString(),
                scheduleDetails.getShowType(),
                String.valueOf(staticVariables.eventYear),
                scheduleDetails.getShowDay());

        if (staticVariables.preferences.getAlertOnlyForShowWillAttend() == true){
            if (attendStatus != staticVariables.sawNoneStatus){
                if (scheduleDetails.getEpochStart() > cal.getTime().getTime()) {
                    Log.d("SchedNotications", "!ShowTiming " + bandName + " at " + scheduleDetails.getShowLocation() + " will get an alert " + attendStatus);
                    return true;
                }
            }
            return false;
        }

        String rank = rankStore.getDefaultRankForBand(bandName);

        if (checkEventType(scheduleDetails) == false){
            //Log.d("SchedNotications", "!Timing " + bandName + " rejected based on event type of " + scheduleDetails.getShowType());
            return false;
        }

        if (!scheduleDetails.getShowType().equals(staticVariables.specialEvent)){
            if (checkRank(rank, attendStatus) == false) {
                //Log.d("SchedNotications", "!Timing " + bandName + " rejected based on rank  of " + rank);
                return false;
            }
        }

        return true;
    }

    private static boolean checkRank (String rank, String attendedStatus){

        if (rank.equals(staticVariables.mustSeeIcon) && staticVariables.preferences.getMustSeeAlert() == true){
            //Log.d("SchedNotications", "!Timing " + staticBandName + " alerting " + staticVariables.preferences.getMustSeeAlert() + " and " + staticVariables.mustSeeIcon);
            return true;

        } else if (rank.equals(staticVariables.mightSeeIcon) && staticVariables.preferences.getMightSeeAlert() == true) {
            //Log.d("SchedNotications", "!Timing " + staticBandName + " alerting " + staticVariables.preferences.getMightSeeAlert() + " and " + staticVariables.mightSeeIcon);

            return true;

        } else if (staticVariables.preferences.getMustSeeAlert() == true && attendedStatus != staticVariables.sawNoneStatus){
            //Log.d("SchedNotications", "!!Timing " + staticBandName + " alerting based on  " + attendedStatus);
            return true;
        }

        Log.d("SchedNotications", "!Timing " + staticBandName + " rejecting " + staticVariables.preferences.getMustSeeAlert() + " and " + staticVariables.mustSeeIcon);


        return false;
    }

    private static boolean checkEventType (scheduleHandler scheduleDetails){

        Log.d ("SendLocalAlertCheck", "'" + staticVariables.meetAndGreet + "' Checking '" + scheduleDetails.getShowType() + "' should send is " +  staticVariables.preferences.getAlertForMeetAndGreet());

        Boolean sendAlert = false;

        if (scheduleDetails.getShowType().equals(staticVariables.show) && staticVariables.preferences.getAlertForShows() == true){
            sendAlert = true;

        } else if (scheduleDetails.getShowType().equals(staticVariables.meetAndGreet) && staticVariables.preferences.getAlertForMeetAndGreet() == true){
            sendAlert = true;

        } else if (scheduleDetails.getShowType().equals(staticVariables.clinic) && staticVariables.preferences.getAlertForClinics() == true){
            sendAlert = true;

        } else if (scheduleDetails.getShowType().equals(staticVariables.specialEvent) && staticVariables.preferences.getAlertForSpecialEvents() == true){
            sendAlert = true;

        } else if (scheduleDetails.getShowType().equals(staticVariables.listeningEvent) && staticVariables.preferences.getAlertForListeningParties() == true){
            sendAlert = true;

        } else if ((scheduleDetails.getShowType().equals(staticVariables.unofficalEvent) || scheduleDetails.getShowType().equals(staticVariables.unofficalEventOld)) && staticVariables.preferences.getAlertForUnofficalEvents() == true){
            sendAlert = true;
        }

        if (sendAlert == true){
            Log.d ("SendLocalAlertCheck", "alerting for " + scheduleDetails.getBandName() + "-" + scheduleDetails.getShowDay() + "-" + scheduleDetails.getShowType());
        }

        return sendAlert;
    }

    public void clearAlerts (){
        try {
            Log.d("clearLocalAlerts", "Looping through previosu alerts");
            Map<Integer, String> storedAlarms = loadAlarmStringStorage();
            cancelAlarms(storedAlarms);
            staticVariables.alertMessages.clear();
            alarmStorageStringHash.clear();
            saveAlarmStrings(alarmStorageStringHash);
        } catch (Exception error){
            Log.e("SchedNotications", "Something has gone wrong " + error.getLocalizedMessage() + "\n" + error.fillInStackTrace());
        }
    }

    //    private Map<Integer, String> alarmStorageStringHash = new HashMap<Integer, String>();
    //private Map<Integer, Notification> alarmStorageNotificationHash = new HashMap<Integer, Notification>();

    public void saveAlarmStrings(Map<Integer, String> alarmStorageHash){

        try {

            //Saving of object in a file
            FileOutputStream file = new FileOutputStream(FileHandler70k.alertStorageFile);
            ObjectOutputStream out = new ObjectOutputStream(file);

            // Method for serialization of object
            out.writeObject(alarmStorageHash);

            out.close();
            file.close();
            Log.e("alert tracing", "able to save alert tracking data");
        } catch (Exception error){
            Log.e("Error", "Unable to save alert tracking data " + error.getLocalizedMessage());
            Log.e("Error", "Unable to save alert tracking data " + error.fillInStackTrace());
        }
    }

    public Map<Integer, String> loadAlarmStringStorage(){

        Map<Integer, String> alarmStorageHash = new HashMap<Integer, String>();

        try
        {
            // Reading the object from a file
            FileInputStream file = new FileInputStream(FileHandler70k.alertStorageFile);
            ObjectInputStream in = new ObjectInputStream(file);

            // Method for deserialization of object
            alarmStorageHash = (Map<Integer, String>)in.readObject();

            in.close();
            file.close();
            Log.d("alertTracking", "able to load alert tracking data ");
        } catch (Exception error){
            Log.e("Error", "Unable to load alert tracking data " + error.getMessage());
        }

        return alarmStorageHash;
    }
}
