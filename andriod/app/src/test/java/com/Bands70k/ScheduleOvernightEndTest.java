package com.Bands70k;

import org.junit.Test;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

/**
 * Overnight CSV rows store end on the same date as start. Effective end must roll
 * to the next day so the event does not expire before it starts.
 */
public class ScheduleOvernightEndTest {

    @Test
    public void overnightEndRollsToNextDay() {
        scheduleHandler event = new scheduleHandler();
        event.setStartTime("1/30/2027", "23:00");
        event.setEndTime("1/30/2027", "02:00");

        assertTrue(event.getEpochStart() > event.getEpochEnd());
        assertEquals(event.getEpochEnd() + 86400000L, event.getEffectiveEpochEnd());
        assertTrue(event.getEffectiveEpochEnd() > event.getEpochStart());
        assertEquals(3 * 3600L, event.getEffectiveDurationSeconds());
    }

    @Test
    public void sameDayEndDoesNotRoll() {
        scheduleHandler event = new scheduleHandler();
        event.setStartTime("1/30/2027", "15:00");
        event.setEndTime("1/30/2027", "16:00");

        assertEquals(event.getEpochEnd().longValue(), event.getEffectiveEpochEnd());
        assertEquals(3600L, event.getEffectiveDurationSeconds());
    }
}
