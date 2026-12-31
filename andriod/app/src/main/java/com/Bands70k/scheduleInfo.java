package com.Bands70k;

import android.os.Environment;
import android.os.Looper;
import android.util.Log;

import java.io.BufferedReader;
import java.io.DataInputStream;
import java.io.File;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.FileReader;
import java.io.IOException;
import java.io.InputStream;
import java.net.MalformedURLException;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Created by rdorn on 8/19/15.
 */
public class scheduleInfo {

    /** True when the last DownloadScheduleFile call actually updated the schedule file (processIfChanged returned true). */
    private static volatile boolean lastScheduleDataChanged = false;

    public static boolean getLastScheduleDataChanged() {
        return lastScheduleDataChanged;
    }

    public static void clearLastScheduleDataChanged() {
        lastScheduleDataChanged = false;
    }

    /** Set when schedule data is known to have changed (e.g. mass add detected by event count delta). */
    public static void setLastScheduleDataChanged(boolean value) {
        lastScheduleDataChanged = value;
    }

    public Map<String, scheduleTimeTracker> DownloadScheduleFile(String scheduleUrl){
        lastScheduleDataChanged = false;

        Log.d("ScheduleLine", "DownloadScheduleFile - 1");
        //Log.d("bandUrlIs", scheduleUrl);

        if ((OnlineStatus.isOnline() == true && Looper.myLooper() != Looper.getMainLooper())
                ||  staticVariables.inUnitTests == true
                || FileHandler70k.schedule.exists() == false) {
                
            // CRITICAL FIX: Validate URL before attempting download
            if (scheduleUrl == null || scheduleUrl.trim().isEmpty()) {
                Log.e("ScheduleLine", "Schedule URL is null or empty, cannot download schedule data");
                return new HashMap<String, scheduleTimeTracker>(); // Return empty map
            }
                
            CacheHashManager cacheManager = CacheHashManager.getInstance();
            // Create temp file for hash comparison
            File tempSchedule = new File(showBands.newRootDir + FileHandler70k.directoryName + "70kScheduleInfo.csv.temp");
            boolean downloadSuccessful = false;
            
            try {
                Log.d("ScheduleLine", "DownloadScheduleFile - 2 URL=" + scheduleUrl);
                java.net.HttpURLConnection connection = HttpConnectionHelper.openNoCacheConnection(scheduleUrl);
                InputStream is = connection.getInputStream();

                DataInputStream dis = new DataInputStream(is);

                byte[] buffer = new byte[1024];
                int length;

                // Download to temp file first
                FileOutputStream fos = new FileOutputStream(tempSchedule);
                while ((length = dis.read(buffer)) > 0) {
                    fos.write(buffer, 0, length);
                }
                fos.close();
                dis.close();
                is.close();
                try { connection.disconnect(); } catch (Exception ignored) {}
                
                downloadSuccessful = true;
                Log.d("ScheduleLine", "DownloadScheduleFile - 3 - Downloaded to temp file");
                
            } catch (MalformedURLException mue) {
                Log.e("SYNC getUpdate", "DownloadScheduleFile malformed url error", mue);
            } catch (IOException ioe) {
                Log.e("SYNC getUpdate", "DownloadScheduleFile io error", ioe);
            } catch (SecurityException se) {
                Log.e("SYNC getUpdate", "DownloadScheduleFile security error", se);
            } catch (Exception generalError) {
                Log.e("General Exception", "DownloadScheduleFile Downloading bandData", generalError);
            }
            
            // Process temp file only if download was successful and content changed
            if (downloadSuccessful) {
                boolean dataChanged = cacheManager.processIfChanged(tempSchedule, FileHandler70k.schedule, "scheduleInfo");
                lastScheduleDataChanged = dataChanged;
                if (dataChanged) {
                    Log.i("ScheduleInfo", "Schedule data has changed, processed new file");
                } else {
                    Log.i("ScheduleInfo", "Schedule data unchanged, using cached version");
                }
            } else {
                // Clean up temp file on download failure
                if (tempSchedule.exists()) {
                    tempSchedule.delete();
                }
            }
        }

        Log.d("ScheduleLine", "DownloadScheduleFile - 4");
        Map<String, scheduleTimeTracker> bandSchedule = ParseScheduleCSV();
        Log.d("ScheduleLine", "DownloadScheduleFile - 5");
        Log.d("FILTER_DEBUG", "🔍 SCHEDULE DATA LOADING: DownloadScheduleFile returning " + bandSchedule.size() + " schedule records");
        return bandSchedule;
    }

    /** Normalize CSV header labels and map common aliases to canonical column names. */
    private static String normalizeScheduleHeader(String header) {
        if (header == null) return "";
        String h = header.trim();
        if (!h.isEmpty() && h.charAt(0) == '\uFEFF') {
            h = h.substring(1).trim();
        }
        if ("Venue".equalsIgnoreCase(h)) {
            return staticVariables.schedLocationRow;
        }
        if ("Start".equalsIgnoreCase(h)) {
            return staticVariables.schedStartTimeRow;
        }
        if ("End".equalsIgnoreCase(h)) {
            return staticVariables.schedEndTimeRow;
        }
        return h;
    }

    private static String getScheduleField(List<String> row, Map<String, Integer> labelKeys, String column) {
        Integer idx = labelKeys.get(column);
        if (idx == null || idx < 0 || idx >= row.size()) {
            return "";
        }
        String value = row.get(idx);
        return value != null ? value : "";
    }

    private static boolean hasScheduleColumn(Map<String, Integer> labelKeys, String... columns) {
        for (String column : columns) {
            if (labelKeys.containsKey(column)) {
                return true;
            }
        }
        return false;
    }

    public Map <String, scheduleTimeTracker> ParseScheduleCSV(){

        Map<String, scheduleTimeTracker> bandSchedule = new HashMap<>();
        List<String> locationsInCSVOrder = new ArrayList<>();

        Log.d("ParseScheduleCSV", "ParseScheduleCSV - 1");
        Log.d("FILTER_DEBUG", "🔍 SCHEDULE PARSING: Starting to parse schedule CSV");
        try {
            File file = FileHandler70k.schedule;
            Log.d("FILTER_DEBUG", "🔍 SCHEDULE FILE: file exists=" + file.exists() + ", path=" + file.getAbsolutePath() + ", length=" + file.length());

            if (!file.exists()) {
                Log.d("FILTER_DEBUG", "🔍 SCHEDULE FILE: File does not exist, returning empty schedule");
                return bandSchedule;
            }

            BufferedReader br = new BufferedReader(new FileReader(file));
            String line;

            boolean labelRow = true;
            Map<String, Integer> labelKeys = new HashMap<>();
            int lineCount = 0;

            Log.d("ParseScheduleCSV", "ParseScheduleCSV - 2");
            while ((line = br.readLine()) != null) {
                lineCount++;
                try {
                    List<String> rowFields = ScheduleQRCompression.parseCSVLine(line.trim());
                    if (rowFields.isEmpty()) {
                        continue;
                    }
                    if (labelRow == true){
                        Integer subCounter = 0;
                        for (String row : rowFields){
                            labelKeys.put(normalizeScheduleHeader(row), subCounter);
                            subCounter = subCounter + 1;
                        }
                        labelRow = false;
                    } else {
                        scheduleHandler scheduleLine = new scheduleHandler();

                        if (labelKeys.containsKey(staticVariables.schedLocationRow)) {
                            int locIdx = labelKeys.get(staticVariables.schedLocationRow);
                            if (locIdx < rowFields.size()) {
                                String location = rowFields.get(locIdx);
                                if (location != null && !location.isEmpty()) {
                                    locationsInCSVOrder.add(location);
                                }
                            }
                        }

                        if (!labelKeys.containsKey(staticVariables.schedBandRow)) {
                            continue;
                        }
                        String bandName = getScheduleField(rowFields, labelKeys, staticVariables.schedBandRow);
                        if (bandName.isEmpty()) {
                            continue;
                        }

                        if (hasScheduleColumn(labelKeys, staticVariables.schedStartTimeRow)) {
                            staticVariables.schedulePresent = true;
                            scheduleLine.setBandName(bandName);
                            scheduleLine.setShowLocation(getScheduleField(rowFields, labelKeys, staticVariables.schedLocationRow));
                            scheduleLine.setShowDay(getScheduleField(rowFields, labelKeys, staticVariables.schedDayRow));
                            scheduleLine.setShowType(getScheduleField(rowFields, labelKeys, staticVariables.schedTypeRow));

                            String dateValue = getScheduleField(rowFields, labelKeys, staticVariables.schedDateRow);
                            String startTimeValue = getScheduleField(rowFields, labelKeys, staticVariables.schedStartTimeRow);
                            String endTimeValue = getScheduleField(rowFields, labelKeys, staticVariables.schedEndTimeRow);

                            scheduleLine.setStartTimeString(startTimeValue);
                            scheduleLine.setEndTimeString(endTimeValue);

                            scheduleLine.setStartTime(dateValue, startTimeValue);
                            scheduleLine.setEndTime(dateValue, endTimeValue);
                        }

                        if (labelKeys.containsKey(staticVariables.schedDescriptionURLRow)) {
                            int descIdx = labelKeys.get(staticVariables.schedDescriptionURLRow);
                            if (descIdx < rowFields.size()) {
                                String descUrl = rowFields.get(descIdx);
                                if (descUrl != null && descUrl.length() > 5) {
                                    staticVariables.showNotesMap.put(bandName, descUrl);
                                }
                            }
                        }

                        if (labelKeys.containsKey(staticVariables.schedNotesRow)) {
                            scheduleLine.setShowNotes(getScheduleField(rowFields, labelKeys, staticVariables.schedNotesRow));
                        }

                        if (labelKeys.containsKey(staticVariables.schedImageURLRow)) {
                            int imageIdx = labelKeys.get(staticVariables.schedImageURLRow);
                            if (imageIdx < rowFields.size()) {
                                String imageUrl = rowFields.get(imageIdx);
                                if (imageUrl != null && imageUrl.length() > 5) {
                                    staticVariables.imageUrlMap.put(bandName, imageUrl);

                                    if (labelKeys.containsKey(staticVariables.schedImageDateRow)) {
                                        String imageDate = getScheduleField(rowFields, labelKeys, staticVariables.schedImageDateRow);
                                        if (!imageDate.isEmpty()) {
                                            staticVariables.imageDateMap.put(bandName, imageDate.trim());
                                            Log.d("ScheduleImageDate", "Parsed ImageDate '" + imageDate.trim() + "' for band '" + bandName + "'");
                                        }
                                    }
                                }
                            }
                        }

                        if (bandSchedule.get(bandName) == null){
                            scheduleTimeTracker timeTrack = new scheduleTimeTracker();
                            timeTrack.addToscheduleByTime(scheduleLine.getEpochStart(), scheduleLine);
                            bandSchedule.put(bandName, timeTrack);
                        } else {
                            bandSchedule.get(bandName).addToscheduleByTime(scheduleLine.getEpochStart(), scheduleLine);
                        }


                    }

                } catch (Exception error) {
                    Log.d("ParseScheduleCSV", "ParseScheduleCSV - 5 line=" + lineCount);
                    Log.d("ScheduleLine", "Error" + error.toString() + "-" + error.getMessage());
                    //just keep going
                }

            }
            try { br.close(); } catch (Exception ignored) {}

        } catch (Exception e) {
            Log.d("ParseScheduleCSV", "ParseScheduleCSV - 6");
            Log.e("ScheduleLine Exception", "Parsing bandData", e);

        }
        //Log.d("Output of bandData", bandSchedule.toString());

        Log.d("ParseScheduleCSV", "ParseScheduleCSV - 7");
        Log.d("ScheduleInfo", "Parsed schedule CSV: " + bandSchedule.size() + " bands");
        if (staticVariables.context != null && staticVariables.eventYear != null && staticVariables.eventYear > 0) {
            VenueColorAssignment.getInstance().updateFromCsvLocations(
                    staticVariables.context, locationsInCSVOrder, staticVariables.eventYear);
        }
        showsAttended.invalidateAttendanceCollisionCache();
        return bandSchedule;
    }

    /** Local broadcast sent after a download replaces {@link BandInfo#scheduleRecords} with different events. */
    public static final String ACTION_SCHEDULE_DATA_CHANGED = "ScheduleDataChanged";

    private static final Object APPLY_LOCK = new Object();

    /**
     * Makes a downloaded schedule the one the list, calendar, and alerts read.
     * Keeps the current in-memory schedule when the schedule file is missing or empty.
     *
     * @return true when the in-memory events changed
     */
    static boolean applyDownloadedSchedule(Map<String, scheduleTimeTracker> downloaded, File scheduleFile) {
        if (downloaded == null || scheduleFile == null || !scheduleFile.exists() || scheduleFile.length() == 0) {
            Log.w("ScheduleInfo", "No usable schedule file after download — keeping in-memory schedule");
            return false;
        }
        synchronized (APPLY_LOCK) {
            Map<String, scheduleTimeTracker> previous = BandInfo.scheduleRecords;
            boolean changed = !scheduleFingerprint(previous).equals(scheduleFingerprint(downloaded));
            BandInfo.scheduleRecords = downloaded;
            // Parse invalidates this before the swap; drop anything rebuilt from the old map since.
            showsAttended.invalidateAttendanceCollisionCache();
            Log.i("ScheduleInfo", "Applied downloaded schedule: " + countEvents(downloaded)
                    + " events, changed=" + changed);
            return changed;
        }
    }

    /** Compares raw CSV values; unparsed times default to "now" and would differ on every parse. */
    private static Set<List<String>> scheduleFingerprint(Map<String, scheduleTimeTracker> schedule) {
        Set<List<String>> events = new HashSet<>();
        if (schedule == null) return events;
        for (Map.Entry<String, scheduleTimeTracker> bandEntry : schedule.entrySet()) {
            scheduleTimeTracker tracker = bandEntry.getValue();
            if (tracker == null || tracker.scheduleByTime == null) continue;
            for (scheduleHandler h : tracker.scheduleByTime.values()) {
                if (h == null) continue;
                events.add(java.util.Arrays.asList(bandEntry.getKey(), h.getShowLocation(), h.getShowDay(),
                        h.getShowType(), h.getShowDate(), h.getStartTimeString(), h.getEndTimeString(),
                        h.getShowNotes()));
            }
        }
        return events;
    }

    /** Total number of events in the schedule. Used to trigger AI wizard when 30+ for current year. */
    public static int countEvents(Map<String, scheduleTimeTracker> schedule) {
        if (schedule == null) return 0;
        int n = 0;
        for (scheduleTimeTracker t : schedule.values()) {
            if (t != null && t.scheduleByTime != null) n += t.scheduleByTime.size();
        }
        return n;
    }

    /**
     * Keys from the schedule we had before this refresh/load. Used only for "30+ new events this load" detection;
     * not persisted (reload/update of existing events must not trigger the wizard).
     */
    private static volatile Set<String> lastPreviousEventKeysForWizard = null;

    /** Capture schedule keys before replacing with new data; call from loading code paths before updating BandInfo.scheduleRecords. */
    public static void setLastPreviousEventKeysForWizard(Set<String> keys) {
        lastPreviousEventKeysForWizard = keys != null ? new java.util.HashSet<String>(keys) : new java.util.HashSet<String>();
    }

    /** Get and clear the previous keys so we can compute how many events are new in this load. */
    public static Set<String> getAndClearLastPreviousEventKeysForWizard() {
        Set<String> prev = lastPreviousEventKeysForWizard;
        lastPreviousEventKeysForWizard = null;
        return prev != null ? prev : new java.util.HashSet<String>();
    }

    /**
     * Build a stable key for one event (bandName|epochStart|location). Sanitizes so keys are safe to join/split.
     */
    private static String eventKey(String bandName, long epochStart, String location) {
        String b = (bandName != null ? bandName : "").replace("\n", " ").replace("\r", " ");
        String loc = (location != null ? location : "").replace("\n", " ").replace("\r", " ");
        return b + "|" + epochStart + "|" + loc;
    }

    /**
     * Collect stable event keys from the schedule for "never before seen" detection.
     * Key format: bandName|epochStart|location (matches iOS logic).
     */
    public static Set<String> collectEventKeys(Map<String, scheduleTimeTracker> schedule) {
        Set<String> keys = new HashSet<>();
        if (schedule == null) return keys;
        for (Map.Entry<String, scheduleTimeTracker> bandEntry : schedule.entrySet()) {
            scheduleTimeTracker tracker = bandEntry.getValue();
            if (tracker == null || tracker.scheduleByTime == null) continue;
            String bandName = bandEntry.getKey();
            for (Map.Entry<Long, scheduleHandler> timeEntry : tracker.scheduleByTime.entrySet()) {
                scheduleHandler h = timeEntry.getValue();
                if (h == null) continue;
                Long epoch = h.getEpochStart();
                String loc = h.getShowLocation();
                keys.add(eventKey(bandName, epoch != null ? epoch : 0L, loc));
            }
        }
        return keys;
    }

}
