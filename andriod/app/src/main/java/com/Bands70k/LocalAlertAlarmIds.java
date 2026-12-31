package com.Bands70k;

import java.util.HashMap;
import java.util.Map;

/**
 * Stable AlarmManager request codes for local show alerts.
 * IDs must survive process death so a relaunch updates the same alarms
 * instead of scheduling a new set and then cancelling it.
 */
final class LocalAlertAlarmIds {

    private LocalAlertAlarmIds() {
    }

    static Map<String, Integer> invert(Map<Integer, String> idToKey) {
        Map<String, Integer> keyToId = new HashMap<String, Integer>();
        if (idToKey == null) {
            return keyToId;
        }
        for (Map.Entry<Integer, String> entry : idToKey.entrySet()) {
            if (entry.getKey() != null && entry.getValue() != null) {
                keyToId.put(entry.getValue(), entry.getKey());
            }
        }
        return keyToId;
    }

    static int nextId(Map<Integer, String> previous) {
        int max = 0;
        if (previous != null) {
            for (Integer id : previous.keySet()) {
                if (id != null && id > max) {
                    max = id;
                }
            }
        }
        return max + 1;
    }

    static int allocate(String alertKey, Map<String, Integer> keyToId, int[] nextId) {
        Integer existing = keyToId.get(alertKey);
        if (existing != null) {
            return existing;
        }
        int id = nextId[0];
        nextId[0] = id + 1;
        keyToId.put(alertKey, id);
        return id;
    }

    static Map<Integer, String> staleAlarms(Map<Integer, String> previous, Map<Integer, String> next) {
        Map<Integer, String> stale = new HashMap<Integer, String>();
        if (previous == null) {
            return stale;
        }
        for (Map.Entry<Integer, String> entry : previous.entrySet()) {
            if (next == null || !next.containsKey(entry.getKey())) {
                stale.put(entry.getKey(), entry.getValue());
            }
        }
        return stale;
    }
}
