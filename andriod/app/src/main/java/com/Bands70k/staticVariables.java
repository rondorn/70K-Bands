package com.Bands70k;

import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.graphics.Paint;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.Parcelable;
import android.provider.Settings;
import androidx.core.app.ActivityCompat;
import android.util.Log;


import java.io.BufferedReader;
import java.io.File;
import java.io.InputStreamReader;
import java.net.URL;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.Locale;
import java.net.HttpURLConnection;

/**
 * Holds global static variables and utility methods for the 70K Bands app.
 * Created by rdorn on 8/1/15.
 */
public class staticVariables {

    private static File eventYearFile;

    // Support/diagnostics toggle (production-safe). Set to false now that issue is resolved.
    // When false, startup watchdog + breadcrumb sharing are disabled everywhere.
    public static boolean sendDebug = false;



    public final static String mustSeeIcon = "\uD83C\uDF7A";
    public final static String mightSeeIcon = "\u2714"; //2705 //2611 //2714
    public final static String wontSeeIcon = "\uD83D\uDEAB";
    public final static String unknownIcon = "\u2753";
    public final static String oldMightSeeIcon = "\u2705";
    public static String userCountry = "";

    public final static String showTypeIcon = "";
    public final static String specialEventTypeIcon = "🌟";
    public final static String mAndmEventTypeIcon = "\uD83D\uDCF7";
    public final static String listeningEventTypeIcon = "💽";
    public final static String clinicEventTypeIcon = "🎸";
    public final static String unofficalEventTypeIcon = "\uD83D\uDC79";

    public final static String poolVenueIcon = "🏊";
    public final static String theaterVenueIcon = "🎭";
    public final static String loungeVenueIcon = "🎤";
    public static String rinkVenueIcon = "\uD83D\uDD03";

    public static Boolean inUnitTests = false;

    public static Integer eventYear = 0;
    public static Integer eventYearRaw = 0;
    public static Integer staticBandCount = 0;
    public static Integer unfilteredBandCount = 0;

    public static String userID = "";
    //firebase channels - now using FestivalConfig
    public static String getMainAlertChannel() {
        return FestivalConfig.getInstance().subscriptionTopic;
    }
    public static String getTestAlertChannel() {
        return FestivalConfig.getInstance().subscriptionTopicTest;
    }
    public static String getUnofficialAlertChannel() {
        return FestivalConfig.getInstance().subscriptionUnofficalTopic;
    }

    //shows attended
    public static String sawAllIcon = "\uD83C\uDFC3\u200D";
    public static String sawSomeIcon = "\uD83D\uDEB6\u200D";
    public final static String sawNoneIcon = "";
    public static String attendedShowIcon = "\uD83C\uDFC3\u200D";

    public static Map<String, String> showNotesMap = new HashMap<String, String>();
    public static Map<String, String> imageUrlMap = new HashMap<String, String>();
    public static Map<String, String> imageDateMap = new HashMap<String, String>(); // ImageDate for cache invalidation (schedule images only)
    public static Map<String, String> descriptionMapModData = new HashMap<String, String>();
    /** MDF production pointer: Current::enableSharedComments::YES */
    public static boolean enableSharedComments = false;
    /** Last {@code Current::eventYear} applied from the production pointer (detects year advance). */
    private static int lastAppliedPointerCurrentYear = 0;
    public static List<String> eventYearArray = new ArrayList<String>();
    
    // Cache for pointer data
    public static Map<String, String> storePointerData = new HashMap<String, String>();

    private static final Object POINTER_NETWORK_LOCK = new Object();
    private static volatile long lastPointerNetworkSuccessMs = 0L;
    /** Collapse duplicate launch/foreground pointer fetches that start within this window. */
    private static final long POINTER_NETWORK_DEDUP_MS = 10_000L;
    
    // Flag to track if background URL lookup is in progress (prevents duplicate calls)
    private static volatile boolean backgroundLookupInProgress = false;

    public final static String sawNoneColor = "#C0C0C0";
    public final static String sawAllStatus = "sawAll";
    public final static String sawSomeStatus = "sawSome";
    public final static String sawNoneStatus = "sawNone";

    // Notification channel settings - now using FestivalConfig
    public static String getNotificationChannelID() {
        return FestivalConfig.getInstance().notificationChannelId;
    }
    public static CharSequence getNotificationChannelName() {
        return FestivalConfig.getInstance().notificationChannelName;
    }
    public static String getNotificationChannelDescription() {
        return FestivalConfig.getInstance().notificationChannelDescription;
    }
    public final static Uri alarmSound = Uri.parse("android.resource://com.Bands70k/" + R.raw.onmywaytodeath);

    public final static String poolVenueText = "Pool";
    public final static String theaterVenueText = "Theater";
    public final static String loungeVenueText = "Lounge";
    public final static String rinkVenueText = "Rink";

    public final static String show = "Show";
    public final static String meetAndGreet = "Meet and Greet";
    public final static String clinic = "Clinic";
    public final static String specialEvent = "Special Event";
    public final static String listeningEvent = "Listening Party";
    public final static String unofficalEvent = "Cruiser Organized";
    public final static String unofficalEventOld = "Unofficial Event";
    public final static String karaoekeEvent = "Karaoke";

    public static String eventYearIndex = "Current";
    //schedule file header rows
    public final static String schedBandRow = "Band";
    public final static String schedLocationRow = "Location";
    public final static String schedDateRow = "Date";
    public final static String schedDayRow = "Day";
    public final static String schedStartTimeRow = "Start Time";
    public final static String schedEndTimeRow = "End Time";
    public final static String schedTypeRow = "Type";
    public final static String schedDescriptionURLRow = "Description URL";
    public final static String schedNotesRow = "Notes";
    public final static String schedImageURLRow = "ImageURL";
    public final static String schedImageDateRow = "ImageDate";


    public final static String mustSeeKey = "mustSee";
    public final static String mightSeeKey = "mightSee";
    public final static String wontSeeKey = "wontSee";
    public final static String unknownKey = "unknown";

    // Default URLs - now using FestivalConfig
    public static String getDefaultUrls() {
        return FestivalConfig.getInstance().defaultStorageUrl;
    }
    public static String getDefaultUrlTest() {
        return FestivalConfig.getInstance().defaultStorageUrlTest;
    }

    public static String artistURL;
    public static String scheduleURL;

    public static String descriptionMap;
    public static String internetCheckCache = "false";
    public static Long internetCheckCacheDate = 0L;

    public static String userDataForCompareAndWriteBlock;

    public static String webHelpMessage = "";

    public static Boolean schedulePresent = false;
    public static Boolean notesLoaded = false;

    public static Boolean fileDownloaded = false;

    //public static Boolean sortBySchedule = true;
    public static Parcelable listState;

    public static String SENT_TOKEN_TO_SERVER = "sentTokenToServer";
    public static String REGISTRATION_COMPLETE = "registrationComplete";

    public static Integer showsIwillAttend = 0;

    /**
     * Set true after a year change finishes downloading the new year's CSVs.
     * Consumed by {@link showBands} to rebuild the main list from disk (no extra download).
     */
    public static volatile Boolean refreshActivated = false;

    public static Boolean prefsLoaded = false;

    public static Integer listPosition = 0;
    
    // SWIPE MENU FIX: Variables to track scroll position during refreshes
    public static Integer savedScrollPosition = -1;
    public static Integer savedScrollOffset = 0;

    public static preferencesHandler preferences;
    public static showsAttended attendedHandler;

    public static Context context;

    public static Boolean loadingBands = false;
    public static Boolean loadingNotes = false;

    /** True on app process start; set false after first schedule download. Used to force schedule reload on initial launch (bypass hash check). */
    public static volatile boolean justLaunched = true;
    public static Boolean schedulingAlert = false;

    public static Boolean showEventButtons = true;
    public static Boolean showUnofficalEventButtons = true;
    public static Boolean filteringInPlace = false;

    // Priority graphics: resolved from FestivalConfig (same abstraction as Swift) when initGraphicResources(Context) is called.
    public static Integer graphicMustSeeAlt = R.drawable.icon_going_yes_alt;
    public static Integer graphicMustSee = R.drawable.icon_going_yes;
    public static Integer graphicMustSeeSmall = R.drawable.icon_going_yes_small;
    public static Integer graphicMightSeeAlt = R.drawable.icon_going_maybe_alt;
    public static Integer graphicMightSee = R.drawable.icon_going_maybe;
    public static Integer graphicMightSeeSmall = R.drawable.icon_going_maybe_small;
    public static Integer graphicWontSeeAlt = R.drawable.icon_going_no_alt;
    public static Integer graphicWontSee = R.drawable.icon_going_no;
    public static Integer graphicWontSeeSmall = R.drawable.icon_going_no_small;
    public static Integer graphicUnknownSeeAlt = R.drawable.icon_unknown_alt;
    public static Integer graphicUnknownSee = R.drawable.icon_unknown;
    public static Integer graphicUnknownSeeSmall = R.drawable.icon_unknown_small;

    /**
     * Initializes priority/toolbar graphic resource IDs from FestivalConfig (same as Swift).
     * Call once when app context is available (e.g. from Bands70k.onCreate).
     */
    public static void initGraphicResources(Context ctx) {
        if (ctx == null) return;
        FestivalConfig config = FestivalConfig.getInstance();
        int id;
        if ((id = config.getMustSeeIconResId(ctx)) != 0) graphicMustSee = id;
        if ((id = config.getMustSeeIconAltResId(ctx)) != 0) graphicMustSeeAlt = id;
        if ((id = config.getMustSeeIconSmallResId(ctx)) != 0) graphicMustSeeSmall = id;
        if ((id = config.getMightSeeIconResId(ctx)) != 0) graphicMightSee = id;
        if ((id = config.getMightSeeIconAltResId(ctx)) != 0) graphicMightSeeAlt = id;
        if ((id = config.getMightSeeIconSmallResId(ctx)) != 0) graphicMightSeeSmall = id;
        if ((id = config.getWontSeeIconResId(ctx)) != 0) graphicWontSee = id;
        if ((id = config.getWontSeeIconAltResId(ctx)) != 0) graphicWontSeeAlt = id;
        if ((id = config.getWontSeeIconSmallResId(ctx)) != 0) graphicWontSeeSmall = id;
        if ((id = config.getUnknownIconResId(ctx)) != 0) graphicUnknownSee = id;
        if ((id = config.getUnknownIconAltResId(ctx)) != 0) graphicUnknownSeeAlt = id;
        if ((id = config.getUnknownIconSmallResId(ctx)) != 0) graphicUnknownSeeSmall = id;
    }
    public static Integer graphicAttended = R.drawable.icon_seen;
    public static Integer graphicAttendedSmall = R.drawable.icon_seen_small;
    public static Integer graphicPartiallyAttended = R.drawable.icon_partially_seen;
    public static Integer graphicSpecialEvent = R.drawable.icon_all_star_jam;
    public static Integer graphicClinicEvent = R.drawable.icon_clinic;
    public static Integer graphicMeetAndGreetEvent = R.drawable.icon_meet_and_greet;
    public static Integer graphicKaraokeEvent = R.drawable.icon_karaoke;
    public static Integer graphicUnofficalEvent = R.drawable.icon_unspecified_event;
    public static Integer graphicGeneralEvent = R.drawable.icon_ship_event;

    public static Integer lastRefreshEpicTime = 0;
    public static Integer  lastRefreshCount = 0;

    public static Integer currentListPosition = 0;
    public static List<String> currentListForDetails = new ArrayList<String>();

    public static Map<String, String> venueLocation = new HashMap<String, String>();

    public static Integer alertTracker = 0;

    public static Set<String> alertMessages = new HashSet<String>();

    public static Boolean isTestingEnv = false;

    /**
     * Keep Firebase test-env gating aligned with the pointer spinner.
     * Emulator hardware "golfdish" always stays in the testing environment.
     */
    public static void syncTestingEnvFromPreferences() {
        if (Build.HARDWARE.contains("golfdish")) {
            isTestingEnv = true;
            return;
        }
        isTestingEnv = preferences != null && "Testing".equalsIgnoreCase(preferences.getPointerUrl());
    }

    public static String searchCriteria = "";

    /**
     * Venues that appear in the list (have at least one event this year). Includes configured venues in use
     * (prefix match) plus discovered venues (event locations that don't match any configured venue).
     * Used for Location Filters menu and Clear All Filters.
     */
    public static List<String> getVenueNamesInUseForList() {
        Set<String> allLocations = new HashSet<>();
        if (BandInfo.scheduleRecords != null) {
            for (String band : BandInfo.scheduleRecords.keySet()) {
                scheduleTimeTracker t = BandInfo.scheduleRecords.get(band);
                if (t != null && t.scheduleByTime != null) {
                    for (Long time : t.scheduleByTime.keySet()) {
                        scheduleHandler h = t.scheduleByTime.get(time);
                        if (h != null) {
                            String loc = h.getShowLocation();
                            if (loc != null && !loc.isEmpty()) allLocations.add(loc);
                        }
                    }
                }
            }
        }
        List<String> configured = FestivalConfig.getInstance().getAllVenueNames();
        List<String> configuredInUse = new ArrayList<>();
        for (String v : configured) {
            for (String loc : allLocations) {
                if (loc.toLowerCase(Locale.ROOT).startsWith(v.toLowerCase(Locale.ROOT))) {
                    configuredInUse.add(v);
                    break;
                }
            }
        }
        Set<String> discovered = new HashSet<>();
        for (String loc : allLocations) {
            boolean matches = false;
            for (String v : configured) {
                if (loc.toLowerCase(Locale.ROOT).startsWith(v.toLowerCase(Locale.ROOT))) {
                    matches = true;
                    break;
                }
            }
            if (!matches) discovered.add(loc);
        }
        List<String> discoveredSorted = new ArrayList<>(discovered);
        Collections.sort(discoveredSorted);
        List<String> result = new ArrayList<>(configuredInUse);
        result.addAll(discoveredSorted);
        return result;
    }

    /**
     * Returns venue name with any parenthesized part removed, for menu display only. Filtering still uses full location name.
     */
    public static String venueDisplayName(String venueName) {
        if (venueName == null) return "";
        int idx = venueName.indexOf(" (");
        if (idx >= 0) return venueName.substring(0, idx).trim();
        return venueName.trim();
    }

    /**
     * Initializes static variables and preferences if not already loaded.
     */
    public static void staticVariablesInitialize() {

        preferences.loadData();
        
        // Reset custom pointer URL error flag on app launch
        if (context != null) {
            android.content.SharedPreferences prefs = context.getSharedPreferences("PointerUrlErrors", android.content.Context.MODE_PRIVATE);
            prefs.edit().putBoolean("CustomPointerUrlErrorShown", false).apply();
        }

        syncTestingEnvFromPreferences();
        /*
        if (staticVariables.filterToogle.get(staticVariables.mustSeeIcon) == null) {
            staticVariables.filterToogle.put(staticVariables.mustSeeIcon, staticVariables.preferences.getShowMust());
        }
        if (staticVariables.filterToogle.get(staticVariables.mightSeeIcon) == null) {
            staticVariables.filterToogle.put(staticVariables.mightSeeIcon, staticVariables.preferences.getShowMight());
        }
        if (staticVariables.filterToogle.get(staticVariables.wontSeeIcon) == null) {
            staticVariables.filterToogle.put(staticVariables.wontSeeIcon, staticVariables.preferences.getShowWont());
        }
        if (staticVariables.filterToogle.get(staticVariables.unknownIcon) == null) {
            staticVariables.filterToogle.put(staticVariables.unknownIcon, staticVariables.preferences.getShowUnknown());
        }
        */
        if (Build.VERSION.SDK_INT > Build.VERSION_CODES.LOLLIPOP) {
            rinkVenueIcon = "\u26F8";
        }

        //use more update to date icons, but only if present
        if (canShowFlagEmoji("\uD83E\uDD18") == true) {
            sawAllIcon = "\uD83E\uDD18";
            sawSomeIcon = "\uD83D\uDC4D";
        }
        if (canShowFlagEmoji("\uD83C\uDF9F") == true) {
            attendedShowIcon = "\uD83C\uDF9F";
        }

        if (artistURL == null) {
            lookupUrls();
        }
        SharedCommentsSettings.loadEnableSharedComments();

        if (context == null) {
            context = Bands70k.getAppContext();
        }

        if (eventYear == 0) {
            getEventYear();
        }
        
        // Final safety check - ensure eventYear is never 0 after initialization
        if (eventYear == 0) {
            Log.w("staticVariablesInitialize", "⚠️ eventYear is still 0 after getEventYear(), attempting resolution...");
            eventYear = ensureEventYearIsSet();
        }

        if (userID.isEmpty() == true) {
            userID = Settings.Secure.getString(staticVariables.context.getContentResolver(),
                    Settings.Secure.ANDROID_ID);
        }

        setupVenueLocations();
        
        // No pre-caching needed - data will be loaded when first requested
        Log.d("staticVariablesInitialize", "Initialization complete - data will be loaded on first request");
    }

    /**
     * Checks if the given emoji can be displayed as a flag.
     * @param emoji The emoji string.
     * @return True if the emoji can be displayed, false otherwise.
     */
    private static boolean canShowFlagEmoji(String emoji) {
        Paint paint = new Paint();

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                return paint.hasGlyph(emoji);
            } else {
                return false;
            }

        } catch (NoSuchMethodError e) {
            // Compare display width of single-codepoint emoji to width of flag emoji to determine
            // whether flag is rendered as single glyph or two adjacent regional indicator symbols.
            float flagWidth = paint.measureText(emoji);
            float standardWidth = paint.measureText("\uD83D\uDC27"); //  U+1F427 Penguin
            return flagWidth < standardWidth * 1.25;
            // This assumes that a valid glyph for the flag emoji must be less than 1.25 times
            // the width of the penguin.
        }
    }

    /**
     * Sets up the venue locations mapping.
     */
    public static void setupVenueLocations() {

        // Clear any existing venue locations
        venueLocation.clear();
        
        // Populate from FestivalConfig
        FestivalConfig config = FestivalConfig.getInstance();
        for (Venue venue : config.venues) {
            venueLocation.put(venue.name, venue.location);
        }
        
        // Legacy compatibility - also add by the old text constants
        venueLocation.put(poolVenueText, config.getVenueLocation("Pool"));
        venueLocation.put(rinkVenueText, config.getVenueLocation("Rink"));
        venueLocation.put(loungeVenueText, config.getVenueLocation("Lounge"));
        venueLocation.put(theaterVenueText, config.getVenueLocation("Theater"));
    }


    /**
     * Gets the icon for a given event type.
     * @param eventType The event type string.
     * @return The icon string for the event type.
     */
    public static String getEventTypeIcon (String eventType){

        String icon;

        if (EventTypeConfig.isShow(eventType)) {
            icon = showTypeIcon;

        } else if (EventTypeConfig.isMeetAndGreet(eventType)) {
            icon = mAndmEventTypeIcon;

        } else if (EventTypeConfig.isSpecial(eventType)) {
            icon = specialEventTypeIcon;

        } else if (EventTypeConfig.isClinic(eventType)) {
            icon = clinicEventTypeIcon;

        } else if (eventType.equals(staticVariables.listeningEvent)) {
            icon = listeningEventTypeIcon;

        } else if (EventTypeConfig.isUnofficial(eventType)) {
            icon = unofficalEventTypeIcon;

        } else {
            icon = unknownIcon;
        }

        Log.d ("eventType", "Event Received is " + eventType + " returned " + icon);

        return icon;
    }

    /**
     * Gets the icon for a given venue.
     * @param venue The venue string.
     * @return The icon string for the venue.
     */
    public static String getVenuIcon(String venue) {

        String icon = "";

        if (venue.equals(poolVenueText)){
            icon = poolVenueIcon;

        } else if (venue.equals(theaterVenueText)){
            icon = theaterVenueIcon;

        } else if (venue.equals(rinkVenueText)){
            icon = rinkVenueIcon;

        } else if (venue.equals(loungeVenueText)){
            icon = loungeVenueIcon;
        }

        return icon;
    }

    /**
     * Gets the color for a given venue using FestivalConfig.
     * @param venue The venue string.
     * @return The color string for the venue with # prefix.
     */
    public static String getVenueColor(String venue){
        String color = FestivalConfig.getInstance().getVenueColor(venue);
        // Ensure color has # prefix for Android color parsing
        if (!color.startsWith("#")) {
            color = "#" + color;
        }
        return color;
    }

    /**
     * Gets the icon for a given rank name.
     * @param rankName The rank name string.
     * @return The icon string for the rank.
     */
    public static String getRankIcon (String rankName){

        String icon = "";

        if (rankName.equals(staticVariables.mustSeeKey) || rankName.equals(staticVariables.mustSeeIcon)) {
            icon = mustSeeIcon;

        } else if (rankName.equals(staticVariables.mightSeeKey) || rankName.equals(staticVariables.mightSeeIcon)
                || rankName.equals(staticVariables.oldMightSeeIcon)) {

            icon = mightSeeIcon;

        } else if (rankName.equals(staticVariables.wontSeeKey) || rankName.equals(staticVariables.wontSeeIcon)) {
            icon = wontSeeIcon;

        }

        Log.d("Ranking", "Returning ranking image of " + icon);
        return icon;
    }

    /**
     * Loads the event year from file and updates static variables.
     */
    public static void getEventYear(){

        // Prefer production pointer (Current::eventYear or explicit user year preference).
        lookupUrls();
        int pointerYear = resolveStorageEventYear();
        if (pointerYear > 0) {
            Log.d("EventYear", "Resolved from pointer: " + pointerYear);
            return;
        }

        // Offline fallback: try cached year files (highest year wins).
        if (eventYearRaw == 0) {
            int bestCachedYear = 0;
            for (int year = 2024; year <= 2030; year++) {
                File cachedYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + year + ".txt");
                if (cachedYearFile.exists()) {
                    try {
                        String cachedYear = FileHandler70k.loadData(cachedYearFile).trim();
                        if (!cachedYear.isEmpty()) {
                            int parsed = Integer.valueOf(cachedYear);
                            if (parsed > bestCachedYear) {
                                bestCachedYear = parsed;
                            }
                        }
                    } catch (Exception e) {
                        Log.w("EventYear", "Error reading cached year file " + year + ".txt: " + e.getMessage());
                    }
                }
            }
            if (bestCachedYear > 0) {
                eventYearRaw = bestCachedYear;
                eventYear = bestCachedYear;
                Log.d("EventYear", "Read event year from cached file (best): " + eventYear);
                return;
            }
            
            // If no cached file found, try to extract from showsAttended data
            try {
                showsAttended attendedHandler = new showsAttended();
                Map<String, String> showsAttendedData = attendedHandler.getShowsAttended();
                if (showsAttendedData != null && !showsAttendedData.isEmpty()) {
                    // Extract year from first entry (format: "band:location:startTime:eventType:year")
                    String firstIndex = showsAttendedData.keySet().iterator().next();
                    String[] indexParts = firstIndex.split(":");
                    if (indexParts.length >= 6) {
                        String extractedYear = indexParts[5];
                        eventYearRaw = Integer.valueOf(extractedYear);
                        eventYear = eventYearRaw;
                        Log.d("EventYear", "Extracted event year from showsAttended data: " + eventYear);
                        // Save it for future use
                        eventYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + eventYear + ".txt");
                        writeEventYearFile();
                        return;
                    }
                }
            } catch (Exception e) {
                Log.w("EventYear", "Error extracting year from showsAttended data: " + e.getMessage());
            }
        }
        
        eventYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + eventYear + ".txt");

        if (eventYearRaw == 0){
            eventYear = readEventYearFile();
            // After reading, verify it's not still 0
            if (eventYear == 0) {
                eventYear = ensureEventYearIsSet();
            }
        } else {
            eventYear = eventYearRaw;
            writeEventYearFile();
        }
        
        // Final safety check - ensure eventYear is never 0
        if (eventYear == 0) {
            eventYear = ensureEventYearIsSet();
        }

    }
    
    // Guard flag to prevent infinite recursion
    private static boolean isResolvingEventYear = false;
    
    /**
     * Ensures eventYear is set to a valid value using multiple fallback strategies.
     * This method tries multiple sources in order:
     * 1. Cached event year files
     * 2. showsAttended data extraction (direct file read to avoid recursion)
     * 3. Online lookup (if online)
     * 4. Default fallback year
     * 
     * @return A valid event year (never 0)
     */
    public static Integer ensureEventYearIsSet() {
        // Prevent infinite recursion
        if (isResolvingEventYear) {
            Log.w("EventYear", "⚠️ Recursion detected in ensureEventYearIsSet()");
            return eventYear != null && eventYear > 0 ? eventYear : 0;
        }
        
        isResolvingEventYear = true;
        try {
            Log.w("EventYear", "⚠️ eventYear is 0! Attempting to resolve...");

            int pointerYear = resolveStorageEventYearFromPointerOnly();
            if (pointerYear > 0) {
                eventYearRaw = pointerYear;
                eventYear = pointerYear;
                eventYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + eventYear + ".txt");
                writeEventYearFile();
                Log.d("EventYear", "✅ Resolved from pointer: " + eventYear);
                return eventYear;
            }
            
            // Strategy 1: Try to read from cached event year files (highest year wins)
            int bestCachedYear = 0;
            File bestCachedYearFile = null;
            for (int year = 2024; year <= 2030; year++) {
                File cachedYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + year + ".txt");
                if (cachedYearFile.exists()) {
                    try {
                        String cachedYear = FileHandler70k.loadData(cachedYearFile).trim();
                        if (!cachedYear.isEmpty()) {
                            Integer resolvedYear = Integer.valueOf(cachedYear);
                            if (resolvedYear > bestCachedYear) {
                                bestCachedYear = resolvedYear;
                                bestCachedYearFile = cachedYearFile;
                            }
                        }
                    } catch (Exception e) {
                        Log.w("EventYear", "Error reading cached year file " + year + ".txt: " + e.getMessage());
                    }
                }
            }
            if (bestCachedYear > 0) {
                eventYearRaw = bestCachedYear;
                eventYear = bestCachedYear;
                eventYearFile = bestCachedYearFile;
                Log.d("EventYear", "✅ Resolved from cached file (best): " + eventYear);
                return eventYear;
            }
            
            // Strategy 2: Extract from showsAttended data file directly (avoid creating object to prevent recursion)
            try {
                File showsAttendedFile = FileHandler70k.showsAttendedFile;
                if (showsAttendedFile.exists()) {
                    Map<String, String> showsAttendedData = FileHandler70k.readObject(showsAttendedFile);
                    if (showsAttendedData != null && !showsAttendedData.isEmpty()) {
                        // Try all entries to find a valid year
                        for (String index : showsAttendedData.keySet()) {
                            String[] indexParts = index.split(":");
                            if (indexParts.length >= 6) {
                                try {
                                    String extractedYear = indexParts[5];
                                    Integer resolvedYear = Integer.valueOf(extractedYear);
                                    if (resolvedYear >= 2020 && resolvedYear <= 2030) { // Sanity check
                                        eventYearRaw = resolvedYear;
                                        eventYear = resolvedYear;
                                        eventYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + eventYear + ".txt");
                                        writeEventYearFile();
                                        Log.d("EventYear", "✅ Resolved from showsAttended data file: " + eventYear);
                                        return eventYear;
                                    }
                                } catch (NumberFormatException e) {
                                    // Skip invalid year format
                                    continue;
                                }
                            }
                        }
                    }
                }
            } catch (Exception e) {
                Log.w("EventYear", "Error extracting year from showsAttended file: " + e.getMessage());
            }
            
            // Strategy 3: Try online lookup if available
            // Never do a synchronous network lookup from the UI thread (would block launch).
            boolean isMainThread = Looper.myLooper() == Looper.getMainLooper();
            if (!isMainThread && OnlineStatus.isOnline()) {
                try {
                    Log.d("EventYear", "Attempting online lookup...");
                    lookupUrls();
                    if (eventYearRaw != 0) {
                        eventYear = eventYearRaw;
                        eventYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + eventYear + ".txt");
                        writeEventYearFile();
                        Log.d("EventYear", "✅ Resolved from online lookup: " + eventYear);
                        return eventYear;
                    }
                } catch (Exception e) {
                    Log.w("EventYear", "Error during online lookup: " + e.getMessage());
                }
            } else if (isMainThread) {
                Log.d("EventYear", "Skipping online lookup on UI thread; will use default year and refresh later");
            }
            
            Log.e("EventYear", "⚠️ All resolution strategies failed — no pointer eventYear available");
            return 0;
        } finally {
            isResolvingEventYear = false;
        }
    }

    /**
     * Reads the event year from the event year file.
     * @return The event year as an integer.
     */
    private static Integer readEventYearFile(){

        String eventYearString = "";
        try {

            // Do not force a pointer lookup here. On bad networks that can block app launch if
            // this is reached on the UI thread. If eventYearRaw is already populated (from
            // cached pointer data in-memory or a background refresh), use it; otherwise fall
            // back to a safe default and let the background refresh correct it later.
            if (eventYearRaw != 0) {
                eventYearString = String.valueOf(eventYearRaw);
                Log.d("EventYear", "Event year already resolved (cached/in-memory): " + eventYearString);
            } else {
                int pointerYear = resolveStorageEventYearFromPointerOnly();
                if (pointerYear > 0) {
                    eventYearString = String.valueOf(pointerYear);
                    Log.d("EventYear", "Event year from pointer: " + eventYearString);
                } else {
                    Log.w("EventYear", "Event year not available from pointer");
                    return 0;
                }
            }

        } catch (Exception error) {
            Log.e("readEventYearFile", "readEventYearFile error " + error.getMessage());
            return 0;
        }

        return Integer.valueOf(eventYearString);
    }

    /**
     * Writes the current event year to the event year file.
     */
    private static void writeEventYearFile(){
        if (eventYear == null || eventYear <= 0 || eventYearFile == null) {
            return;
        }
        FileHandler70k.saveData(String.valueOf(eventYear), eventYearFile);
    }

    /**
     * Checks if cached pointer data is available and complete.
     * @return True if cache has all required URL data, false otherwise.
     */
    private static boolean hasCachedPointerData() {
        if (storePointerData == null || storePointerData.isEmpty()) {
            return false;
        }
        
        // Check if we have all required keys
        return storePointerData.containsKey("artistUrl") &&
               storePointerData.containsKey("scheduleUrl") &&
               storePointerData.containsKey("descriptionMap") &&
               storePointerData.containsKey("eventYear") &&
               storePointerData.get("artistUrl") != null &&
               !storePointerData.get("artistUrl").isEmpty() &&
               storePointerData.get("scheduleUrl") != null &&
               !storePointerData.get("scheduleUrl").isEmpty();
    }
    
    /**
     * Loads URLs from cache into main variables.
     * Should only be called if hasCachedPointerData() returns true.
     */
    private static void loadFromCache() {
        if (storePointerData == null || storePointerData.isEmpty()) {
            Log.w("lookupUrls", "Attempted to load from empty cache");
            return;
        }
        
        artistURL = storePointerData.get("artistUrl");
        scheduleURL = storePointerData.get("scheduleUrl");
        descriptionMap = storePointerData.get("descriptionMap");
        String eventYearStr = storePointerData.get("eventYear");
        if (eventYearStr != null && !eventYearStr.isEmpty()) {
            applyYearAfterPointerUpdate(eventYearStr, "loadFromCache");
        }
        
        Log.d("lookupUrls", "Loaded from cache - artistURL: " + artistURL);
        Log.d("lookupUrls", "Loaded from cache - scheduleURL: " + scheduleURL);
        Log.d("lookupUrls", "Loaded from cache - descriptionMap: " + descriptionMap);
        Log.d("lookupUrls", "Loaded from cache - eventYearRaw: " + eventYearRaw);
    }
    
    /**
     * Fetches pointer data from network and returns parsed URLs.
     * @return Map of URL keys to values, or null if fetch failed.
     */
    private static Map<String, String> fetchFromNetwork() {
        String pointerUrl = null;
        String customPointerUrl = preferences.getCustomPointerUrl();
        boolean usingCustomUrl = customPointerUrl != null && !customPointerUrl.trim().isEmpty();
        
        if (usingCustomUrl) {
            pointerUrl = customPointerUrl.trim();
            Log.d("lookupUrls", "Using custom pointer URL: " + pointerUrl);
        } else {
            // Use hardcoded URLs based on preference
            pointerUrl = getDefaultUrls();
            if (preferences.getPointerUrl().equals("Testing")){
                pointerUrl = getDefaultUrlTest();
            }
            Log.d("lookupUrls", "Using default pointer URL: " + pointerUrl);
        }

        Log.d("lookupUrls", "Fetching from network: " + pointerUrl);

        if (!OnlineStatus.isOnline()) {
            Log.d("lookupUrls", "Not online, cannot fetch from network");
            return null;
        }
        
        try {
            // Normalize eventYearIndex
            if (preferences.getEventYearToLoad() == null || preferences.getEventYearToLoad().isEmpty() == false){
                eventYearIndex = preferences.getEventYearToLoad();
            }

            if (eventYearIndex.equals("true") || eventYearIndex.equals("false")){
                eventYearIndex = "Current";
                preferences.setEventYearToLoad("Current");
            }
            
            Log.d("70K_NOTE_DEBUG", "User selected eventYearIndex: " + eventYearIndex);
            Log.d("70K_NOTE_DEBUG", "Available years in pointer file: " + eventYearArray.toString());

            String data = "";
            String line;

            URL url = new URL(HttpConnectionHelper.cacheBustUrl(pointerUrl));
            
            // Handle HTTP redirects properly for Dropbox URLs
            HttpURLConnection connection = (HttpURLConnection) url.openConnection();
            connection.setInstanceFollowRedirects(true);
            HttpConnectionHelper.applyTimeouts(connection);
            HttpConnectionHelper.applyNoCache(connection);
            
            BufferedReader in = new BufferedReader(new InputStreamReader(connection.getInputStream()));
            while ((line = in.readLine()) != null) {
                data += line + "\n";
            }
            in.close();

            // Persist the pointer contents so year changes can re-parse without re-downloading.
            try {
                FileHandler70k.saveData(data.trim(), FileHandler70k.pointerCacheFile);
                Log.d("lookupUrls", "Saved pointer cache to " + FileHandler70k.pointerCacheFile.getAbsolutePath());
                SharedCommentsSettings.loadEnableSharedComments();
            } catch (Exception e) {
                Log.w("lookupUrls", "Failed to save pointer cache: " + e.getMessage());
            }

            String[] records = data.split("\\n");
            // Do not log the full pointer file contents (can be large/noisy).
            Log.d("lookupUrls", "Pointer downloaded: " + records.length + " lines (eventYearIndex=" + eventYearIndex + ")");
            Map<String, String> downloadUrls = readPointData(records, eventYearIndex);
            Log.d("lookupUrls", "Pointer parsed keys: " + (downloadUrls != null ? downloadUrls.keySet() : "null"));
            
            return downloadUrls;
        } catch (Exception error) {
            Log.e("lookupUrls", "Network fetch error: " + error.getMessage(), error);
            Log.d("pointerUrl Error", String.valueOf(error.getCause()));
            Log.d("pointerUrl Error", String.valueOf(error.getStackTrace()));
            
            // If using custom pointer URL and it fails, show error message once per launch
            if (usingCustomUrl) {
                String errorKey = "CustomPointerUrlErrorShown";
                android.content.SharedPreferences prefs = context.getSharedPreferences("PointerUrlErrors", android.content.Context.MODE_PRIVATE);
                boolean alreadyShown = prefs.getBoolean(errorKey, false);
                
                if (!alreadyShown) {
                    prefs.edit().putBoolean(errorKey, true).apply();
                    // Show error message on main thread
                    if (context != null) {
                        new android.os.Handler(android.os.Looper.getMainLooper()).post(new Runnable() {
                            @Override
                            public void run() {
                                HelpMessageHandler.showMessage(context.getString(R.string.custom_pointer_load_failed));
                            }
                        });
                    }
                }
            }
            
            return null;
        }
    }

    /**
     * Refreshes the on-disk pointer cache from the network.
     *
     * IMPORTANT:
     * - This should ONLY be called from the prescribed times (startup, pull-to-refresh, app background->foreground).
     * - All other code should read from the cached file via {@link #loadUrlsFromCachedPointerFile(String)}.
     * - Must be called from a background thread.
     */
    public static boolean refreshPointerCacheFromNetwork() {
        boolean isMainThread = Looper.myLooper() == Looper.getMainLooper();
        if (isMainThread) {
            Log.w("lookupUrls", "refreshPointerCacheFromNetwork called on UI thread - refusing to block");
            return false;
        }

        Log.d("lookupUrls", "Refreshing pointer cache from network (prescribed refresh)");
        synchronized (POINTER_NETWORK_LOCK) {
            long elapsed = System.currentTimeMillis() - lastPointerNetworkSuccessMs;
            if (hasPointerOnDisk() && lastPointerNetworkSuccessMs > 0 && elapsed < POINTER_NETWORK_DEDUP_MS) {
                Log.d("lookupUrls", "Skipping pointer network fetch — already refreshed " + elapsed + "ms ago");
                return true;
            }
            Map<String, String> downloadUrls = fetchFromNetwork();
            boolean ok = downloadUrls != null && !downloadUrls.isEmpty();
            if (ok) {
                lastPointerNetworkSuccessMs = System.currentTimeMillis();
            }
            return ok;
        }
    }

    /**
     * Loads URLs for a specific year index by parsing the cached pointer file on disk.
     *
     * This is used during year changes to avoid re-downloading the pointer file.
     *
     * @param yearIndex The year index ("Current", "2025", etc.)
     * @return True if cache existed and variables were updated, false otherwise.
     */
    public static boolean loadUrlsFromCachedPointerFile(String yearIndex) {
        try {
            if (!FileHandler70k.pointerCacheFile.exists()) {
                Log.w("lookupUrls", "Pointer cache file missing: " + FileHandler70k.pointerCacheFile.getAbsolutePath());
                return false;
            }

            String cached = FileHandler70k.loadData(FileHandler70k.pointerCacheFile);
            if (cached == null || cached.trim().isEmpty()) {
                Log.w("lookupUrls", "Pointer cache file empty");
                return false;
            }

            String[] records = cached.split("\\n");
            Map<String, String> downloadUrls = readPointData(records, yearIndex);
            if (downloadUrls == null || downloadUrls.isEmpty()) {
                Log.w("lookupUrls", "Pointer cache parse returned no URLs for yearIndex=" + yearIndex);
                return false;
            }

            updateCacheAndVariables(downloadUrls);
            SharedCommentsSettings.loadEnableSharedComments();
            Log.d("lookupUrls", "Loaded URLs from cached pointer file for yearIndex=" + yearIndex);
            return true;
        } catch (Exception e) {
            Log.e("lookupUrls", "Failed to load URLs from cached pointer file: " + e.getMessage(), e);
            return false;
        }
    }
    
    /**
     * Updates cache with new URLs and sets main variables.
     * @param downloadUrls The new URLs to cache.
     */
    private static void updateCacheAndVariables(Map<String, String> downloadUrls) {
        if (downloadUrls == null || downloadUrls.isEmpty()) {
            return;
        }
        
        // Cache all the data for immediate access
        storePointerData.clear(); // Clear old cache
        for (Map.Entry<String, String> entry : downloadUrls.entrySet()) {
            storePointerData.put(entry.getKey(), entry.getValue());
            Log.d("lookupUrls", "Cached: " + entry.getKey() + " = " + entry.getValue());
        }
        
        // Set the main variables
        artistURL = downloadUrls.get("artistUrl");
        scheduleURL = downloadUrls.get("scheduleUrl");
        descriptionMap = downloadUrls.get("descriptionMap");
        String eventYearStr = downloadUrls.get("eventYear");
        if (eventYearStr != null && !eventYearStr.isEmpty()) {
            applyYearAfterPointerUpdate(eventYearStr, "updateCacheAndVariables");
        }

        Log.d("pointerUrl", "artistURL = " + artistURL);
        Log.d("pointerUrl", "scheduleURL = " + scheduleURL);
        Log.d("pointerUrl", "descriptionMap = " + descriptionMap);
        Log.d("pointerUrl", "eventYearRaw = " + eventYearRaw);
        
        // Additional 70K_NOTE_DEBUG logging
        Log.d("70K_NOTE_DEBUG", "Final URLs set - artistURL: " + artistURL);
        Log.d("70K_NOTE_DEBUG", "Final URLs set - descriptionMap: " + descriptionMap);
        Log.d("70K_NOTE_DEBUG", "Final URLs set - eventYearRaw: " + eventYearRaw);
    }
    
    /**
     * Background version of lookupUrls that updates cache and triggers refresh if data changed.
     * This should only be called from a background thread.
     */
    // NOTE: Automatic background pointer refresh has been removed.
    // Pointer downloads must only happen at prescribed times; all other usage is cache-file-only.

    /**
     * Looks up and sets URLs for artist and schedule data.
     * This method checks cache first, uses cached data if available, and triggers
     * background update to ensure cache stays fresh. If no cache exists, fetches
     * from network synchronously (should only be called from background threads).
     * 
     * CRITICAL: This method should NOT be called from the main/UI thread if it
     * needs to make a network call. Pointer downloads are restricted to prescribed refresh times;
     * this method is cache-only and should not be used to trigger downloads.
     */
    public static void lookupUrls(){
        // Cache-only pointer usage: read from the cached pointer file and set artistURL/scheduleURL/descriptionMap.
        String yearIndex = preferences != null ? preferences.getEventYearToLoad() : "Current";
        if (yearIndex == null || yearIndex.isEmpty() || yearIndex.equals("true") || yearIndex.equals("false")) {
            yearIndex = "Current";
        }

        if (!loadUrlsFromCachedPointerFile(yearIndex)) {
            // Fall back to in-memory cache if already populated, but NEVER download here.
            if (hasCachedPointerData()) {
                Log.d("lookupUrls", "Pointer cache file missing; using in-memory pointer data");
                loadFromCache();
            } else {
                Log.w("lookupUrls", "No pointer cache available (file or memory). Not downloading here.");
            }
        }
    }

    /**
     * Forces a pointer refresh from network, even if cached pointer data exists.
     *
     * This is intended for the "core data refresh" path (background -> foreground),
     * where we explicitly want to re-download the pointer file as 1 of the 4 expected callouts.
     *
     * IMPORTANT:
     * - Must be called from a background thread (network I/O).
     * - Does NOT automatically trigger a UI refresh; callers should decide if/when to update UI.
     *
     * @return True if a network fetch succeeded and cache/variables were updated, false otherwise.
     */
    public static boolean forceLookupUrlsFromNetwork() {
        boolean isMainThread = Looper.myLooper() == Looper.getMainLooper();
        if (isMainThread) {
            Log.w("lookupUrls", "forceLookupUrlsFromNetwork called on UI thread - refusing to block");
            return false;
        }

        Log.d("lookupUrls", "FORCING pointer fetch from network (prescribed refresh)");
        if (!refreshPointerCacheFromNetwork()) {
            Log.w("lookupUrls", "FORCED pointer fetch failed");
            return false;
        }

        // Always re-load from the cached pointer file to set variables (cache-only usage).
        String yearIndex = preferences != null ? preferences.getEventYearToLoad() : "Current";
        if (yearIndex == null || yearIndex.isEmpty() || yearIndex.equals("true") || yearIndex.equals("false")) {
            yearIndex = "Current";
        }
        return loadUrlsFromCachedPointerFile(yearIndex);
    }

    /**
     * Reads pointer data from records for a given event year index.
     * @param records The pointer data records.
     * @param eventYearIndex The event year index.
     * @return A map of pointer data.
     */
    private static Map<String, String> readPointData(String[] records, String eventYearIndex){

        Map<String, String> downloadUrls = new HashMap<String, String>();
        for (String record : records) {
            String[] recordData = record.split("::");
            if (recordData.length >= 3) {
                String recordIndex = recordData[0];
                String keyName = recordData[1];
                String vaueData = recordData[2];

                if (recordIndex.equals("Default") == false && recordIndex.equals("lastYear") == false){
                    if (eventYearArray.contains(recordIndex) == false){
                        eventYearArray.add(recordIndex);
                    }
                }

                if (eventYearIndex.equals(recordIndex)) {
                    downloadUrls.put(keyName, vaueData);
                }
            }
        }
        List<String> orderedYears = EventYearOrder.newestFirst(eventYearArray);
        eventYearArray.clear();
        eventYearArray.addAll(orderedYears);
        return downloadUrls;
    }

    /**
     * Retrieves pointer URL data for a given key, using cache if available, otherwise fetching and parsing remote data.
     * Handles special logic for the "reportUrl" key with language-specific URL logic.
     * @param keyValue The key for which to retrieve pointer data.
     * @return The pointer data as a string, or an empty string if not found.
     */
    public static String getPointerUrlData(String keyValue) {
        String dataString = "";
        
        // Apply language-specific key logic for reportUrl
        String actualKeyValue = keyValue;
        if (keyValue.equals("reportUrl")) {
            actualKeyValue = getLanguageSpecificKey(keyValue);
            Log.d("getPointerUrlData", "Using language-specific key: " + actualKeyValue + " for original key: " + keyValue);
        }
        
        syncTestingEnvFromPreferences();
        
        // Get pointer index (equivalent to getScheduleUrl() in iOS)
        String pointerIndex = preferences.getEventYearToLoad();
        if (pointerIndex == null || pointerIndex.isEmpty() || pointerIndex.equals("true") || pointerIndex.equals("false")) {
            pointerIndex = "Current";
        }
        
        Log.d("getPointerUrlData", "Getting pointer data for key: " + actualKeyValue + " with index: " + pointerIndex);
        
        // Try to get data from cache first - this should be the primary path
        if (storePointerData != null && storePointerData.get(actualKeyValue) != null && !storePointerData.get(actualKeyValue).isEmpty()) {
            dataString = storePointerData.get(actualKeyValue);
            Log.d("getPointerUrlData", "Got cached URL data: " + dataString + " for " + actualKeyValue);
            return dataString; // Return immediately if cached
        }

        // Cache-file-only fallback: try to load from cached pointer file for the current yearIndex.
        // This does NOT download the pointer file; it only parses the saved pointerCache.txt.
        if (loadUrlsFromCachedPointerFile(pointerIndex)) {
            if (storePointerData != null && storePointerData.get(actualKeyValue) != null) {
                dataString = storePointerData.get(actualKeyValue);
            }
        }

        if (dataString == null) {
            dataString = "";
        }
        Log.d("getPointerUrlData", "Final value for " + actualKeyValue + ": " + dataString);
        return dataString;
    }

    /**
     * Gets the cached pointer data for a key without making network calls.
     * @param keyValue The key to retrieve.
     * @return The cached data or empty string if not cached.
     */
    public static String getCachedPointerData(String keyValue) {
        if (storePointerData != null && storePointerData.get(keyValue) != null) {
            return storePointerData.get(keyValue);
        }
        return "";
    }

    /**
     * Gets the language-specific key for reportUrl based on user's language preference.
     * @param keyValue The original key value (should be "reportUrl").
     * @return The language-specific key (e.g., "reportUrl-en", "reportUrl-es").
     */
    /**
     * Pointer key for the stats report in the device language, such as {@code reportUrl-en}.
     */
    public static String reportUrlPointerKey() {
        return getLanguageSpecificKey("reportUrl");
    }

    private static String getLanguageSpecificKey(String keyValue) {
        // Get the user's preferred language
        String userLanguage = Locale.getDefault().getLanguage();
        
        // Define supported languages
        String[] supportedLanguages = {"da", "de", "en", "es", "fi", "fr", "pt"};
        
        // Determine the language to use (default to "en" if not supported)
        String languageToUse = "en"; // default
        for (String lang : supportedLanguages) {
            if (lang.equals(userLanguage)) {
                languageToUse = userLanguage;
                break;
            }
        }
        
        // Create the language-specific key
        String languageSpecificKey = keyValue + "-" + languageToUse;
        
        Log.d("getLanguageSpecificKey", "Original key: " + keyValue);
        Log.d("getLanguageSpecificKey", "User language: " + userLanguage);
        Log.d("getLanguageSpecificKey", "Language to use: " + languageToUse);
        Log.d("getLanguageSpecificKey", "Language-specific key: " + languageSpecificKey);
        
        return languageSpecificKey;
    }

    // MARK: - Pointer-backed storage year (Firebase paths, attendance keys, etc.)

    /**
     * User's year index from preferences: {@code Current} or an explicit year like {@code 2025}.
     */
    public static String getYearPreferenceIndex() {
        if (preferences == null) {
            return "Current";
        }
        String yearIndex = preferences.getEventYearToLoad();
        if (yearIndex == null || yearIndex.isEmpty()
                || yearIndex.equals("true") || yearIndex.equals("false")) {
            return "Current";
        }
        return yearIndex;
    }

    private static boolean isExplicitYearString(String value) {
        if (value == null || value.isEmpty()) {
            return false;
        }
        try {
            int year = Integer.parseInt(value.trim());
            return year > 2000 && year < 2100;
        } catch (NumberFormatException e) {
            return false;
        }
    }

    /**
     * Reads event year from cached pointer data only (never uses calendar defaults).
     * When the user selected an explicit past year, that year is used.
     * When on {@code Current}, uses {@code Current::eventYear} from the pointer file.
     */
    public static int resolveStorageEventYearFromPointerOnly() {
        String yearPreference = getYearPreferenceIndex();

        if (isExplicitYearString(yearPreference)) {
            try {
                int explicitYear = Integer.parseInt(yearPreference.trim());
                Log.d("EventYear", "Storage year from explicit preference: " + explicitYear);
                return explicitYear;
            } catch (NumberFormatException ignored) {
                // fall through
            }
        }

        String yearStr = getPointerUrlData("eventYear");
        if (yearStr != null && !yearStr.trim().isEmpty()) {
            try {
                int year = Integer.parseInt(yearStr.trim());
                if (year > 2000) {
                    Log.d("EventYear", "Storage year from pointer eventYear: " + year);
                    return year;
                }
            } catch (NumberFormatException e) {
                Log.w("EventYear", "Invalid pointer eventYear: " + yearStr);
            }
        }

        if (storePointerData != null) {
            String cached = storePointerData.get("eventYear");
            if (cached != null && !cached.trim().isEmpty()) {
                try {
                    int year = Integer.parseInt(cached.trim());
                    if (year > 2000) {
                        return year;
                    }
                } catch (NumberFormatException ignored) {
                    // fall through
                }
            }
        }

        return 0;
    }

    /**
     * Resolves the active festival year for storage/Firebase and syncs {@link #eventYear}.
     */
    public static int resolveStorageEventYear() {
        int year = resolveStorageEventYearFromPointerOnly();
        if (year > 0 && (eventYear == null || eventYear == 0 || eventYear != year)) {
            eventYear = year;
            eventYearRaw = year;
            eventYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + year + ".txt");
            writeEventYearFile();
        }
        return year;
    }

    /**
     * Applies festival year after pointer cache load (mirrors iOS YearManagementService).
     */
    public static void applyYearAfterPointerUpdate(String pointerEventYear, String reason) {
        if (pointerEventYear == null || pointerEventYear.trim().isEmpty()) {
            Log.w("EventYear", "applyYearAfterPointerUpdate(" + reason + "): empty pointer year");
            return;
        }

        int pointerYearInt;
        try {
            pointerYearInt = Integer.parseInt(pointerEventYear.trim());
        } catch (NumberFormatException e) {
            Log.w("EventYear", "applyYearAfterPointerUpdate(" + reason + "): invalid '" + pointerEventYear + "'");
            return;
        }
        if (pointerYearInt <= 2000) {
            Log.w("EventYear", "applyYearAfterPointerUpdate(" + reason + "): out of range '" + pointerEventYear + "'");
            return;
        }

        String yearPreference = getYearPreferenceIndex();
        int targetYear;
        if (isExplicitYearString(yearPreference)) {
            targetYear = Integer.parseInt(yearPreference.trim());
        } else {
            targetYear = pointerYearInt;
        }

        int oldGlobalYear = eventYear != null ? eventYear : 0;
        boolean onCurrent = !isExplicitYearString(yearPreference);
        boolean pointerYearAdvanced = onCurrent
                && lastAppliedPointerCurrentYear > 0
                && pointerYearInt > lastAppliedPointerCurrentYear;
        boolean globalYearChanged = oldGlobalYear > 0 && targetYear > 0 && oldGlobalYear != targetYear;

        if (pointerYearAdvanced || globalYearChanged) {
            Log.d("EventYear", "Year change detected (" + reason + "): pointer "
                    + lastAppliedPointerCurrentYear + "→" + pointerYearInt
                    + ", global " + oldGlobalYear + "→" + targetYear + " — clearing stale cache");
            clearYearDependentCacheFiles();
        }

        if (onCurrent) {
            lastAppliedPointerCurrentYear = pointerYearInt;
        }

        eventYear = targetYear;
        eventYearRaw = targetYear;
        eventYearFile = new File(showBands.newRootDir + FileHandler70k.directoryName + targetYear + ".txt");
        writeEventYearFile();

        SynchronizationManager.signalEventYearResolutionComplete();
        Log.d("EventYear", "applyYearAfterPointerUpdate(" + reason + "): eventYear=" + targetYear
                + " (pointer Current=" + pointerYearInt + ", preference=" + yearPreference + ")");
    }

    /**
     * Deletes year-specific CSV caches and in-memory data so a pointer year advance can re-download.
     * Mirrors the manual year-change path in {@link preferenceLayout}.
     */
    public static void clearYearDependentCacheFiles() {
        try {
            if (FileHandler70k.bandInfo.exists()) {
                FileHandler70k.bandInfo.delete();
                Log.d("EventYear", "Deleted stale bandInfo cache");
            }
        } catch (Exception e) {
            Log.w("EventYear", "Failed deleting bandInfo: " + e.getMessage());
        }
        try {
            if (FileHandler70k.schedule.exists()) {
                FileHandler70k.schedule.delete();
                Log.d("EventYear", "Deleted stale schedule cache");
            }
        } catch (Exception e) {
            Log.w("EventYear", "Failed deleting schedule: " + e.getMessage());
        }
        try {
            if (FileHandler70k.descriptionMapFile.exists()) {
                FileHandler70k.descriptionMapFile.delete();
                Log.d("EventYear", "Deleted stale descriptionMap cache");
            }
        } catch (Exception e) {
            Log.w("EventYear", "Failed deleting descriptionMap: " + e.getMessage());
        }

        CacheHashManager cacheManager = CacheHashManager.getInstance();
        cacheManager.clearHash("bandInfo");
        cacheManager.clearHash("scheduleInfo");
        cacheManager.clearHash("descriptionMap");

        try {
            staticVariables.showNotesMap.clear();
            staticVariables.imageUrlMap.clear();
            staticVariables.imageDateMap.clear();
        } catch (Exception ignored) {}
        staticVariables.schedulePresent = false;
        BandInfo.scheduleRecords = null;

        try {
            staticVariables.descriptionMapModData.clear();
        } catch (Exception ignored) {}

        try {
            CombinedImageListHandler.getInstance().clearCache();
        } catch (Exception e) {
            Log.w("EventYear", "Failed clearing combined image cache: " + e.getMessage());
        }

        Log.d("EventYear", "Deferring alert rebuild until the new year's schedule is ready");
    }

    /**
     * True when the production pointer file exists on disk with non-empty content.
     */
    public static boolean hasPointerOnDisk() {
        File file = FileHandler70k.pointerCacheFile;
        if (file == null || !file.exists() || file.length() <= 0) {
            return false;
        }
        try {
            String content = FileHandler70k.loadData(file);
            return content != null && !content.trim().isEmpty();
        } catch (Exception e) {
            Log.w("POINTER_POLICY", "hasPointerOnDisk: " + e.getMessage());
            return false;
        }
    }

    private static void applyPointerYearAfterDownload(String reason) {
        String yearIndex = getYearPreferenceIndex();
        loadUrlsFromCachedPointerFile(yearIndex);
        String yearStr = getCachedPointerData("eventYear");
        if (yearStr != null && !yearStr.trim().isEmpty()) {
            applyYearAfterPointerUpdate(yearStr, reason);
        } else {
            resolveStorageEventYear();
        }
        SharedCommentsSettings.loadEnableSharedComments();
    }

    /**
     * Ensures a production pointer file is available before other downloads proceed.
     * Must be called from a background thread when a network refresh may be needed.
     *
     * @return {@code true} if pointer data is ready (downloaded or cached), {@code false} if unavailable
     */
    public static boolean ensurePointerFileAvailable() {
        boolean isMainThread = Looper.myLooper() == Looper.getMainLooper();
        if (isMainThread) {
            Log.w("POINTER_POLICY", "ensurePointerFileAvailable on UI thread — using cache only");
            if (hasPointerOnDisk()) {
                lookupUrls();
                resolveStorageEventYear();
                SharedCommentsSettings.loadEnableSharedComments();
                return true;
            }
            return false;
        }

        boolean hadCachedPointer = hasPointerOnDisk();
        if (!hadCachedPointer) {
            final int maxAttempts = 45;
            final long retryDelayMs = 2000L;
            Log.d("POINTER_POLICY", "No pointer on disk — blocking until download succeeds (max "
                    + maxAttempts + " attempts)");
            for (int attempt = 1; attempt <= maxAttempts; attempt++) {
                Log.d("POINTER_POLICY", "Required pointer download attempt " + attempt);
                // Cold start: DNS/connectivity may not be ready yet; don't trust a stale offline cache.
                OnlineStatus.invalidateConnectivityCache();
                if (forceLookupUrlsFromNetwork()) {
                    applyPointerYearAfterDownload("ensurePointerFileAvailable-required");
                    return true;
                }
                if (attempt >= maxAttempts) {
                    break;
                }
                Log.w("POINTER_POLICY", "Pointer download attempt " + attempt
                        + " failed — retrying in " + retryDelayMs + "ms");
                try {
                    Thread.sleep(retryDelayMs);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    Log.w("POINTER_POLICY", "Pointer download wait interrupted");
                    return false;
                }
            }
            Log.e("POINTER_POLICY", "Pointer unavailable after " + maxAttempts + " attempts");
            return false;
        }

        final int maxCachedRefreshAttempts = 3;
        final long cachedRetryDelayMs = 2000L;
        Log.d("POINTER_POLICY", "Pointer on disk — best-effort network refresh (max "
                + maxCachedRefreshAttempts + " attempts)");
        for (int attempt = 1; attempt <= maxCachedRefreshAttempts; attempt++) {
            Log.d("POINTER_POLICY", "Cached pointer refresh attempt " + attempt);
            if (forceLookupUrlsFromNetwork()) {
                applyPointerYearAfterDownload("ensurePointerFileAvailable-refresh");
                return true;
            }
            if (attempt >= maxCachedRefreshAttempts) {
                break;
            }
            Log.w("POINTER_POLICY", "Cached pointer refresh attempt " + attempt
                    + " failed — retrying in " + cachedRetryDelayMs + "ms");
            try {
                Thread.sleep(cachedRetryDelayMs);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                Log.w("POINTER_POLICY", "Cached pointer refresh wait interrupted");
                break;
            }
        }

        Log.w("POINTER_POLICY", "Best-effort refresh failed after " + maxCachedRefreshAttempts
                + " attempts — continuing with cached pointer");
        lookupUrls();
        resolveStorageEventYear();
        SharedCommentsSettings.loadEnableSharedComments();
        return hasPointerOnDisk();
    }

    /**
     * Downloads core CSV files in parallel: bandInfo, schedule, descriptionMap.
     * Caller must have already ensured the pointer file is available.
     * Must be called from a background thread.
     *
     * Uses dedicated threads (not ThreadManager) so waiting here cannot deadlock
     * the shared network/general executor pools.
     *
     * The downloaded schedule replaces {@link BandInfo#scheduleRecords} before this returns,
     * so callers can redraw from memory.
     *
     * @return true when the in-memory schedule events changed
     */
    public static boolean downloadCoreCsvFiles() {
        boolean isMainThread = Looper.myLooper() == Looper.getMainLooper();
        if (isMainThread) {
            Log.w("CORE_CSV", "downloadCoreCsvFiles called on UI thread — skipping network downloads");
            return false;
        }

        Log.d("CORE_CSV", "Starting parallel core CSV download pipeline");
        lookupUrls();

        // Resolve schedule URL before launching parallel work (pointer already loaded).
        String scheduleUrl = scheduleURL;
        if (scheduleUrl == null || scheduleUrl.trim().isEmpty()) {
            BandInfo bandInfo = new BandInfo();
            bandInfo.getDownloadtUrls();
            scheduleUrl = scheduleURL;
        }
        final String resolvedScheduleUrl = scheduleUrl;

        final java.util.concurrent.CountDownLatch latch = new java.util.concurrent.CountDownLatch(3);
        final java.util.concurrent.atomic.AtomicReference<Map<String, scheduleTimeTracker>> downloadedSchedule =
                new java.util.concurrent.atomic.AtomicReference<>();

        new Thread(() -> {
            try {
                Log.d("CORE_CSV", "Parallel thread: downloading bandInfo");
                new BandInfo().DownloadBandFile();
                Log.d("CORE_CSV", "Parallel thread: bandInfo complete");
            } catch (Exception e) {
                Log.e("CORE_CSV", "bandInfo download failed: " + e.getMessage(), e);
            } finally {
                latch.countDown();
            }
        }, "CoreCSV-Band").start();

        new Thread(() -> {
            try {
                if (resolvedScheduleUrl != null && !resolvedScheduleUrl.trim().isEmpty()) {
                    Log.d("CORE_CSV", "Parallel thread: downloading schedule");
                    downloadedSchedule.set(new scheduleInfo().DownloadScheduleFile(resolvedScheduleUrl));
                    Log.d("CORE_CSV", "Parallel thread: schedule complete");
                } else {
                    Log.w("CORE_CSV", "Schedule URL empty — skipping schedule download");
                }
            } catch (Exception e) {
                Log.e("CORE_CSV", "schedule download failed: " + e.getMessage(), e);
            } finally {
                latch.countDown();
            }
        }, "CoreCSV-Schedule").start();

        new Thread(() -> {
            try {
                Log.d("CORE_CSV", "Parallel thread: downloading descriptionMap");
                CustomerDescriptionHandler descHandler = CustomerDescriptionHandler.getInstance();
                descHandler.getDescriptionMapFile();
                descHandler.getDescriptionMap();
                Log.d("CORE_CSV", "Parallel thread: descriptionMap complete");
            } catch (Exception e) {
                Log.e("CORE_CSV", "descriptionMap download failed: " + e.getMessage(), e);
            } finally {
                latch.countDown();
            }
        }, "CoreCSV-DescriptionMap").start();

        try {
            latch.await();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            Log.w("CORE_CSV", "Interrupted while waiting for parallel CSV downloads");
        }

        Log.d("CORE_CSV", "Parallel core CSV download pipeline complete");

        boolean scheduleChanged = false;
        Map<String, scheduleTimeTracker> schedule = downloadedSchedule.get();
        if (schedule != null) {
            scheduleChanged = scheduleInfo.applyDownloadedSchedule(schedule, FileHandler70k.schedule);
        }

        try {
            CombinedImageListHandler.getInstance().forceRebuildFromBandData(new BandInfo());
        } catch (Exception e) {
            Log.w("CORE_CSV", "Combined image list rebuild after CSV download failed: " + e.getMessage());
        }

        if (scheduleChanged) {
            // Reaches an open calendar even while band details cover it.
            try {
                Context appContext = Bands70k.getAppContext();
                if (appContext != null) {
                    androidx.localbroadcastmanager.content.LocalBroadcastManager.getInstance(appContext)
                            .sendBroadcast(new android.content.Intent(scheduleInfo.ACTION_SCHEDULE_DATA_CHANGED));
                }
            } catch (Exception e) {
                Log.w("CORE_CSV", "Schedule change broadcast failed: " + e.getMessage());
            }
        }
        return scheduleChanged;
    }
}
