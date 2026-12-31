package com.Bands70k;

import org.junit.Test;

import java.util.HashMap;
import java.util.Map;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

public class LocalAlertAlarmIdsTest {

    @Test
    public void relaunchReusesIdsForTheSameShows() {
        Map<Integer, String> previous = new HashMap<Integer, String>();
        previous.put(1, "BandA|Day1|Show|Pool|100");
        previous.put(2, "BandB|Day1|Show|Pool|200");

        Map<String, Integer> keyToId = LocalAlertAlarmIds.invert(previous);
        int[] nextId = new int[]{LocalAlertAlarmIds.nextId(previous)};

        assertEquals(1, LocalAlertAlarmIds.allocate("BandA|Day1|Show|Pool|100", keyToId, nextId));
        assertEquals(2, LocalAlertAlarmIds.allocate("BandB|Day1|Show|Pool|200", keyToId, nextId));
        assertEquals(3, LocalAlertAlarmIds.allocate("BandC|Day1|Show|Pool|300", keyToId, nextId));
    }

    @Test
    public void staleCancelKeepsReusedIds() {
        Map<Integer, String> previous = new HashMap<Integer, String>();
        previous.put(1, "BandA|Day1|Show|Pool|100");
        previous.put(2, "BandB|Day1|Show|Pool|200");

        Map<Integer, String> next = new HashMap<Integer, String>();
        next.put(1, "BandA|Day1|Show|Pool|100");
        next.put(3, "BandC|Day1|Show|Pool|300");

        Map<Integer, String> stale = LocalAlertAlarmIds.staleAlarms(previous, next);
        assertEquals(1, stale.size());
        assertTrue(stale.containsKey(2));
        assertFalse(stale.containsKey(1));
    }
}
