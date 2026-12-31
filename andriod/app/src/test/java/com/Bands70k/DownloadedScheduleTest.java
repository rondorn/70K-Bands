package com.Bands70k;

import org.junit.After;
import org.junit.Before;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.HashMap;
import java.util.Map;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertSame;
import static org.junit.Assert.assertTrue;

public class DownloadedScheduleTest {

    @Rule
    public TemporaryFolder folder = new TemporaryFolder();

    private Map<String, scheduleTimeTracker> saved;
    private File scheduleFile;

    @Before
    public void setUp() throws Exception {
        saved = BandInfo.scheduleRecords;
        scheduleFile = folder.newFile("schedule.csv");
        Files.write(scheduleFile.toPath(), "Band,Location,Date,Day,Start Time,End Time,Type\n"
                .getBytes(StandardCharsets.UTF_8));
    }

    @After
    public void tearDown() {
        BandInfo.scheduleRecords = saved;
    }

    private static Map<String, scheduleTimeTracker> schedule(String end, String... bands) {
        Map<String, scheduleTimeTracker> map = new HashMap<>();
        for (String band : bands) {
            scheduleHandler event = new scheduleHandler();
            event.setBandName(band);
            event.setShowLocation("Rink");
            event.setShowDay("Day 1");
            event.setShowType("Show");
            event.setStartTimeString("13:00");
            event.setEndTimeString(end);
            event.setStartTime("01/28/2027", "13:00");
            event.setEndTime("01/28/2027", end);
            scheduleTimeTracker tracker = new scheduleTimeTracker();
            tracker.addToscheduleByTime(event.getEpochStart(), event);
            map.put(band, tracker);
        }
        return map;
    }

    @Test
    public void newEventsReplaceTheInMemorySchedule() {
        BandInfo.scheduleRecords = schedule("13:45", "Exhumed");
        Map<String, scheduleTimeTracker> downloaded = schedule("13:45", "Exhumed", "Absolute Darkness");

        assertTrue(scheduleInfo.applyDownloadedSchedule(downloaded, scheduleFile));
        assertSame(downloaded, BandInfo.scheduleRecords);
    }

    @Test
    public void changedEndTimeCountsAsAChange() {
        BandInfo.scheduleRecords = schedule("13:45", "Exhumed");
        assertTrue(scheduleInfo.applyDownloadedSchedule(schedule("14:00", "Exhumed"), scheduleFile));
    }

    @Test
    public void identicalEventsAreNotAChange() {
        BandInfo.scheduleRecords = schedule("13:45", "Exhumed");
        Map<String, scheduleTimeTracker> downloaded = schedule("13:45", "Exhumed");

        assertFalse(scheduleInfo.applyDownloadedSchedule(downloaded, scheduleFile));
        assertSame(downloaded, BandInfo.scheduleRecords);
    }

    @Test
    public void firstLoadCountsAsAChange() {
        BandInfo.scheduleRecords = null;
        assertTrue(scheduleInfo.applyDownloadedSchedule(schedule("13:45", "Exhumed"), scheduleFile));
    }

    @Test
    public void clearedScheduleReplacesOldEvents() {
        BandInfo.scheduleRecords = schedule("13:45", "Exhumed");
        assertTrue(scheduleInfo.applyDownloadedSchedule(new HashMap<>(), scheduleFile));
        assertTrue(BandInfo.scheduleRecords.isEmpty());
    }

    @Test
    public void missingOrEmptyFileKeepsCurrentSchedule() throws Exception {
        Map<String, scheduleTimeTracker> current = schedule("13:45", "Exhumed");
        BandInfo.scheduleRecords = current;

        assertFalse(scheduleInfo.applyDownloadedSchedule(new HashMap<>(), new File(folder.getRoot(), "missing.csv")));
        assertFalse(scheduleInfo.applyDownloadedSchedule(new HashMap<>(), folder.newFile("empty.csv")));
        assertSame(current, BandInfo.scheduleRecords);
    }
}
