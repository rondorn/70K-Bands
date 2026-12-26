package com.Bands70k;

import android.content.Context;
import android.graphics.Color;
import android.util.Log;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import androidx.appcompat.content.res.AppCompatResources;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Common filter menu builder for both portrait and calendar views.
 * Creates a consistent filter menu UI that can be customized for different view types.
 */
public class CommonFilterMenuBuilder {
    
    private static final String TAG = "CommonFilterMenuBuilder";
    
    public enum MenuType {
        PORTRAIT,  // Portrait view: includes Show Expired Events and Sort By Time
        CALENDAR   // Calendar view: no Show Expired Events, no Sort By Time
    }
    
    /**
     * Interface for handling filter menu callbacks
     */
    public interface FilterMenuCallbacks {
        void onFilterChanged();
        void onClearAllFilters();
        void onDismiss();
    }
    
    /**
     * Builds a filter menu dialog for the specified menu type.
     * 
     * @param context The context
     * @param menuType PORTRAIT or CALENDAR
     * @param callbacks Callbacks for filter actions
     * @return A Dialog containing the filter menu
     */
    public static android.app.Dialog buildFilterMenu(Context context, MenuType menuType, FilterMenuCallbacks callbacks) {
        return buildFilterMenu(context, menuType, null, callbacks);
    }

    /**
     * @param locationFilterVenueNames When non-null (calendar view), location filters list only these venues.
     *                                 When null (portrait), uses all venues in the schedule.
     */
    public static android.app.Dialog buildFilterMenu(Context context, MenuType menuType,
                                                     List<String> locationFilterVenueNames,
                                                     FilterMenuCallbacks callbacks) {
        int screenWidth = context.getResources().getDisplayMetrics().widthPixels;
        int screenHeight = context.getResources().getDisplayMetrics().heightPixels;
        
        android.app.Dialog dialog = new android.app.Dialog(context, android.R.style.Theme_DeviceDefault_Dialog);
        dialog.setCancelable(true);
        dialog.setCanceledOnTouchOutside(true);
        dialog.requestWindowFeature(android.view.Window.FEATURE_NO_TITLE);
        
        LinearLayout root = new LinearLayout(context);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.parseColor("#FF1C1C1E"));
        root.setPadding(0, 0, dpToPx(context, 24), 0);
        
        // Track switches for disabling when Show Flagged Events Only is enabled
        final List<Switch> allFilterSwitches = new ArrayList<>();
        final Switch[] flaggedSwitchRef = new Switch[1];
        final Switch[] expiredSwitchRef = new Switch[1]; // Excluded from Clear All (preference, not filter)
        final TextView[] clearAllButtonRef = new TextView[1];
        
        // Location filters: full schedule (portrait) or current calendar day only
        final List<String> allVenueNames = locationFilterVenueNames != null
                ? new ArrayList<>(locationFilterVenueNames)
                : staticVariables.getVenueNamesInUseForList();
        
        // Check if Show Flagged Events Only is enabled
        boolean isFlaggedFilterEnabled = staticVariables.preferences.getShowWillAttend();
        
        // Create a wrapper callback that updates clearAll button state
        FilterMenuCallbacks wrapperCallbacks = new FilterMenuCallbacks() {
            @Override
            public void onFilterChanged() {
                if (clearAllButtonRef[0] != null) {
                    updateClearAllButtonState(clearAllButtonRef[0], allVenueNames, allFilterSwitches, flaggedSwitchRef[0], expiredSwitchRef[0]);
                }
                callbacks.onFilterChanged();
            }
            
            @Override
            public void onClearAllFilters() {
                callbacks.onClearAllFilters();
            }
            
            @Override
            public void onDismiss() {
                callbacks.onDismiss();
            }
        };
        
        // Toolbar: [Clear All Filters] [Filters] [Done]
        int toolbarHeight = dpToPx(context, 56);
        int horizontalPadding = dpToPx(context, 16);
        LinearLayout toolbarRow = createToolbar(context, horizontalPadding, toolbarHeight, wrapperCallbacks, clearAllButtonRef);
        root.addView(toolbarRow);
        
        // ScrollView for filter sections
        ScrollView scroll = new ScrollView(context);
        scroll.setPadding(horizontalPadding, 0, horizontalPadding, 0);
        LinearLayout filterList = new LinearLayout(context);
        filterList.setOrientation(LinearLayout.VERTICAL);
        filterList.setBackgroundColor(Color.parseColor("#FF2C2C2E"));
        filterList.setPadding(0, dpToPx(context, 4), 0, dpToPx(context, 4));
        
        // Build menu sections based on menu type
        // When Hide Expired Events is ON and no unexpired events: hide event-related sections (Locations, Event Type, Sort By, Show Flagged)
        // Event sections containers are refreshed when Hide Expired toggle changes
        final View[] eventSectionsContainerRef = new View[2];
        final View[] unofficialOnlySectionRef = new View[1];
        final boolean onlyUnofficialSchedule = BandInfo.scheduleHasOnlyUnofficialEventTypes();
        boolean showEventSections = shouldShowEventRelatedSections(context);
        boolean showRichEventSections = showEventSections && !onlyUnofficialSchedule;
        boolean showUnofficialOnlyEventSection = showEventSections && onlyUnofficialSchedule;
        if (menuType == MenuType.PORTRAIT) {
            // Portrait order: Hide Expired -> Sort By Name -> Show Flagged -> Band Rankings -> Days -> Event Types -> Locations
            // When every event is Cruiser Organized / Unofficial: only Hide Expired (if any past), band rankings, and unofficial toggle.
            buildShowExpiredEventsSection(context, filterList, allFilterSwitches, expiredSwitchRef, isFlaggedFilterEnabled, wrapperCallbacks, eventSectionsContainerRef, unofficialOnlySectionRef, onlyUnofficialSchedule);
            LinearLayout eventSectionsContainer = new LinearLayout(context);
            eventSectionsContainer.setOrientation(LinearLayout.VERTICAL);
            eventSectionsContainer.setVisibility(showRichEventSections ? View.VISIBLE : View.GONE);
            buildSortByTimeSection(context, eventSectionsContainer, wrapperCallbacks);
            buildShowFlaggedEventsSection(context, eventSectionsContainer, flaggedSwitchRef, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            filterList.addView(eventSectionsContainer);
            eventSectionsContainerRef[0] = eventSectionsContainer;
            buildBandRankingSection(context, filterList, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            buildDaysFilterSection(context, filterList, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            LinearLayout eventSectionsContainer2 = new LinearLayout(context);
            eventSectionsContainer2.setOrientation(LinearLayout.VERTICAL);
            eventSectionsContainer2.setVisibility(showRichEventSections ? View.VISIBLE : View.GONE);
            buildEventTypeSection(context, eventSectionsContainer2, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            buildLocationSection(context, eventSectionsContainer2, allVenueNames, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            filterList.addView(eventSectionsContainer2);
            eventSectionsContainerRef[1] = eventSectionsContainer2;
            LinearLayout unofficialOnlyWrap = new LinearLayout(context);
            unofficialOnlyWrap.setOrientation(LinearLayout.VERTICAL);
            if (staticVariables.preferences.getUnofficalEventsEnabled() && BandInfo.hasUnofficialEventsInSchedule()) {
                buildUnofficialOnlyScheduleSection(context, unofficialOnlyWrap, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            }
            boolean portraitShowUnofficialBlock = showUnofficialOnlyEventSection && unofficialOnlyWrap.getChildCount() > 0;
            unofficialOnlyWrap.setVisibility(portraitShowUnofficialBlock ? View.VISIBLE : View.GONE);
            filterList.addView(unofficialOnlyWrap);
            unofficialOnlySectionRef[0] = unofficialOnlyWrap;
        } else {
            // Calendar: no Hide Expired row. When only unofficial events: flagged, full event-type, and venue sections are hidden.
            if (showRichEventSections) {
                buildShowFlaggedEventsSection(context, filterList, flaggedSwitchRef, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            }
            if (hasRankedBands(context)) {
                buildBandRankingSection(context, filterList, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            }
            buildDaysFilterSection(context, filterList, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            if (showRichEventSections) {
                buildEventTypeSection(context, filterList, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
                buildLocationSection(context, filterList, allVenueNames, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            }
            if (showUnofficialOnlyEventSection
                    && staticVariables.preferences.getUnofficalEventsEnabled()
                    && BandInfo.hasUnofficialEventsInSchedule()) {
                buildUnofficialOnlyScheduleSection(context, filterList, allFilterSwitches, isFlaggedFilterEnabled, wrapperCallbacks);
            }
        }
        
        scroll.addView(filterList, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT));
        scroll.setVerticalScrollBarEnabled(true);
        scroll.setFillViewport(false);
        LinearLayout.LayoutParams scrollParams = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f);
        root.addView(scroll, scrollParams);
        
        // Set initial state of Clear All button
        if (clearAllButtonRef[0] != null) {
            updateClearAllButtonState(clearAllButtonRef[0], allVenueNames, allFilterSwitches, flaggedSwitchRef[0], expiredSwitchRef[0]);
        }
        
        dialog.setContentView(root);
        if (dialog.getWindow() != null) {
            android.view.WindowManager.LayoutParams wlp = dialog.getWindow().getAttributes();
            wlp.width = (int) (screenWidth * 0.92);
            wlp.height = (int) (screenHeight * 0.88);
            dialog.getWindow().setAttributes(wlp);
        }
        
        return dialog;
    }
    
    private static LinearLayout createToolbar(Context context, int horizontalPadding, int toolbarHeight, FilterMenuCallbacks callbacks, TextView[] clearAllButtonRef) {
        LinearLayout toolbarRow = new LinearLayout(context);
        toolbarRow.setOrientation(LinearLayout.HORIZONTAL);
        toolbarRow.setGravity(Gravity.CENTER_VERTICAL);
        toolbarRow.setLayoutParams(new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, toolbarHeight));
        toolbarRow.setPadding(horizontalPadding, 0, horizontalPadding, 0);
        toolbarRow.setBackgroundColor(Color.parseColor("#FF1C1C1E"));
        
        final TextView clearAll = new TextView(context);
        clearAll.setText(context.getString(R.string.clear_all_filters));
        clearAll.setTextSize(17);
        clearAll.setTextColor(Color.WHITE);
        clearAll.setPadding(0, dpToPx(context, 8), 0, dpToPx(context, 8));
        clearAll.setClickable(true);
        clearAll.setFocusable(true);
        clearAll.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                if (clearAll.getAlpha() < 0.5f) return; // disabled
                callbacks.onClearAllFilters();
            }
        });
        clearAllButtonRef[0] = clearAll;
        toolbarRow.addView(clearAll, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT));
        
        // Spacer to push Done button to the right (no "Filters" title in menu)
        View spacer = new View(context);
        toolbarRow.addView(spacer, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        
        TextView done = new TextView(context);
        done.setText(context.getString(R.string.venue_filter_done));
        done.setTextSize(17);
        done.setTypeface(null, android.graphics.Typeface.BOLD);
        done.setTextColor(Color.WHITE);
        done.setPadding(dpToPx(context, 8), dpToPx(context, 8), 0, dpToPx(context, 8));
        done.setClickable(true);
        done.setFocusable(true);
        done.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                callbacks.onDismiss();
            }
        });
        toolbarRow.addView(done, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT));
        
        return toolbarRow;
    }
    
    private static void buildShowExpiredEventsSection(Context context, LinearLayout parent, List<Switch> allSwitches,
                                                     Switch[] expiredSwitchRef, boolean isFlaggedEnabled, FilterMenuCallbacks callbacks,
                                                     View[] eventSectionsContainerRef, View[] unofficialOnlySectionRef,
                                                     boolean onlyUnofficialSchedule) {
        // Check if we have expired events
        if (!hasExpiredEvents(context)) {
            return;
        }
        
        int horizontalPadding = dpToPx(context, 16);
        
        TextView header = new TextView(context);
        header.setText(context.getString(R.string.expired_events));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);
        
        LinearLayout row = new LinearLayout(context);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dpToPx(context, 16), dpToPx(context, 12), dpToPx(context, 16), dpToPx(context, 12));
        row.setBackgroundColor(Color.TRANSPARENT);
        
        ImageView icon = new ImageView(context);
        icon.setImageDrawable(AppCompatResources.getDrawable(context, R.drawable.icon_sort_time));
        LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dpToPx(context, 24), dpToPx(context, 24));
        iconParams.setMargins(0, 0, dpToPx(context, 12), 0);
        icon.setLayoutParams(iconParams);
        
        TextView text = new TextView(context);
        boolean hideExpired = staticVariables.preferences.getHideExpiredEvents();
        text.setText(context.getString(R.string.hide_expired_events)); // Always same text; checkbox indicates status
        text.setTextSize(17);
        text.setTextColor(Color.WHITE);
        text.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        
        Switch sw = new Switch(context);
        sw.setChecked(hideExpired); // Switch ON = Hide Expired Events ON = expired events are hidden
        sw.setEnabled(!isFlaggedEnabled);
        allSwitches.add(sw);
        if (expiredSwitchRef != null) {
            expiredSwitchRef[0] = sw;
        }
        sw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton buttonView, boolean isChecked) {
                staticVariables.preferences.setHideExpiredEvents(isChecked);
                staticVariables.preferences.saveData();
                // Refresh menu to show/hide event-related sections (rich vs unofficial-only layout)
                boolean base = shouldShowEventRelatedSections(context);
                boolean rich = base && !onlyUnofficialSchedule;
                boolean showUnofficialBlock = base && onlyUnofficialSchedule;
                if (eventSectionsContainerRef != null) {
                    if (eventSectionsContainerRef.length > 0 && eventSectionsContainerRef[0] != null) {
                        eventSectionsContainerRef[0].setVisibility(rich ? View.VISIBLE : View.GONE);
                    }
                    if (eventSectionsContainerRef.length > 1 && eventSectionsContainerRef[1] != null) {
                        eventSectionsContainerRef[1].setVisibility(rich ? View.VISIBLE : View.GONE);
                    }
                }
                if (unofficialOnlySectionRef != null && unofficialOnlySectionRef.length > 0 && unofficialOnlySectionRef[0] != null) {
                    View uo = unofficialOnlySectionRef[0];
                    boolean hasUnofficialRows = (uo instanceof ViewGroup) && ((ViewGroup) uo).getChildCount() > 0;
                    uo.setVisibility(showUnofficialBlock && hasUnofficialRows ? View.VISIBLE : View.GONE);
                }
                callbacks.onFilterChanged();
            }
        });
        
        row.addView(icon);
        row.addView(text);
        row.addView(sw);
        parent.addView(row);
    }
    
    private static void buildShowFlaggedEventsSection(Context context, LinearLayout parent, Switch[] flaggedSwitchRef,
                                                     List<Switch> allSwitches, boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        if (!hasFlaggedEvents(context)) {
            return;
        }
        
        int horizontalPadding = dpToPx(context, 16);
        
        TextView header = new TextView(context);
        header.setText(context.getString(R.string.show_only_flagged_as_attended));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);
        
        LinearLayout row = new LinearLayout(context);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dpToPx(context, 16), dpToPx(context, 12), dpToPx(context, 16), dpToPx(context, 12));
        row.setBackgroundColor(Color.TRANSPARENT);
        
        ImageView icon = new ImageView(context);
        icon.setImageDrawable(AppCompatResources.getDrawable(context, 
            isFlaggedEnabled ? R.drawable.icon_seen : R.drawable.icon_seen_alt));
        LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dpToPx(context, 24), dpToPx(context, 24));
        iconParams.setMargins(0, 0, dpToPx(context, 12), 0);
        icon.setLayoutParams(iconParams);
        
        TextView text = new TextView(context);
        // Same fixed label as legacy filter menu row; switch ON = Show Flagged Events Only (getShowWillAttend true).
        text.setText(context.getString(R.string.show_flaged_events_only));
        text.setTextSize(17);
        text.setTextColor(Color.WHITE);
        text.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        
        Switch sw = new Switch(context);
        sw.setChecked(isFlaggedEnabled);
        flaggedSwitchRef[0] = sw;
        sw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton buttonView, boolean isChecked) {
                staticVariables.preferences.setShowWillAttend(isChecked);
                staticVariables.preferences.saveData();
                icon.setImageDrawable(AppCompatResources.getDrawable(context, 
                    isChecked ? R.drawable.icon_seen : R.drawable.icon_seen_alt));
                // Enable/disable other filters
                boolean shouldDisable = isChecked;
                for (Switch s : allSwitches) {
                    s.setEnabled(!shouldDisable);
                }
                callbacks.onFilterChanged();
            }
        });
        
        row.addView(icon);
        row.addView(text);
        row.addView(sw);
        parent.addView(row);
    }
    
    private static void buildSortByTimeSection(Context context, LinearLayout parent, FilterMenuCallbacks callbacks) {
        int horizontalPadding = dpToPx(context, 16);
        
        TextView header = new TextView(context);
        header.setText(context.getString(R.string.sort_by_name));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);
        
        LinearLayout row = new LinearLayout(context);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dpToPx(context, 16), dpToPx(context, 12), dpToPx(context, 16), dpToPx(context, 12));
        row.setBackgroundColor(Color.TRANSPARENT);
        
        ImageView icon = new ImageView(context);
        boolean sortByTime = staticVariables.preferences.getSortByTime();
        icon.setImageDrawable(AppCompatResources.getDrawable(context, 
            sortByTime ? R.drawable.icon_sort_time : R.drawable.icon_sort_az));
        LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dpToPx(context, 24), dpToPx(context, 24));
        iconParams.setMargins(0, 0, dpToPx(context, 12), 0);
        icon.setLayoutParams(iconParams);
        
        TextView text = new TextView(context);
        text.setText(sortByTime ? context.getString(R.string.sort_by_name) : context.getString(R.string.sort_by_time));
        text.setTextSize(17);
        text.setTextColor(Color.WHITE);
        text.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        
        row.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                boolean newValue = !staticVariables.preferences.getSortByTime();
                staticVariables.preferences.setSortByTime(newValue);
                staticVariables.preferences.saveData();
                icon.setImageDrawable(AppCompatResources.getDrawable(context, 
                    newValue ? R.drawable.icon_sort_time : R.drawable.icon_sort_az));
                text.setText(newValue ? context.getString(R.string.sort_by_name) : context.getString(R.string.sort_by_time));
                callbacks.onFilterChanged();
            }
        });
        
        row.addView(icon);
        row.addView(text);
        parent.addView(row);
    }
    
    private static void buildBandRankingSection(Context context, LinearLayout parent, List<Switch> allSwitches,
                                                boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        // List view: always shown (mandatory). Calendar view: only when hasRankedBands (caller checks)
        int horizontalPadding = dpToPx(context, 16);
        
        TextView header = new TextView(context);
        header.setText(context.getString(R.string.band_ranking_filters));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);
        
        // Must See
        createFilterRow(context, parent,
            staticVariables.graphicMustSee != null ? staticVariables.graphicMustSee : R.drawable.icon_going_yes,
            staticVariables.graphicMustSeeAlt != null ? staticVariables.graphicMustSeeAlt : R.drawable.icon_going_yes_alt,
            R.string.hide_must_see_items, R.string.show_must_see_items,
            staticVariables.preferences.getShowMust(),
            new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    boolean newValue = !staticVariables.preferences.getShowMust();
                    staticVariables.preferences.setshowMust(newValue);
                    staticVariables.preferences.saveData();
                    callbacks.onFilterChanged();
                }
            },
            allSwitches, isFlaggedEnabled);
        
        // Might See
        createFilterRow(context, parent,
            staticVariables.graphicMightSee != null ? staticVariables.graphicMightSee : R.drawable.icon_going_maybe,
            staticVariables.graphicMightSeeAlt != null ? staticVariables.graphicMightSeeAlt : R.drawable.icon_going_maybe_alt,
            R.string.hide_might_see_items, R.string.show_might_see_items,
            staticVariables.preferences.getShowMight(),
            new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    boolean newValue = !staticVariables.preferences.getShowMight();
                    staticVariables.preferences.setshowMight(newValue);
                    staticVariables.preferences.saveData();
                    callbacks.onFilterChanged();
                }
            },
            allSwitches, isFlaggedEnabled);
        
        // Wont See
        createFilterRow(context, parent,
            staticVariables.graphicWontSee != null ? staticVariables.graphicWontSee : R.drawable.icon_going_no,
            staticVariables.graphicWontSeeAlt != null ? staticVariables.graphicWontSeeAlt : R.drawable.icon_going_no_alt,
            R.string.hide_wont_see_items, R.string.show_wont_see_items,
            staticVariables.preferences.getShowWont(),
            new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    boolean newValue = !staticVariables.preferences.getShowWont();
                    staticVariables.preferences.setshowWont(newValue);
                    staticVariables.preferences.saveData();
                    callbacks.onFilterChanged();
                }
            },
            allSwitches, isFlaggedEnabled);
        
        // Unknown
        createFilterRow(context, parent,
            staticVariables.graphicUnknownSee != null ? staticVariables.graphicUnknownSee : R.drawable.icon_unknown,
            staticVariables.graphicUnknownSeeAlt != null ? staticVariables.graphicUnknownSeeAlt : R.drawable.icon_unknown_alt,
            R.string.hide_unknown_items, R.string.show_unknown_items,
            staticVariables.preferences.getShowUnknown(),
            new View.OnClickListener() {
                @Override
                public void onClick(View v) {
                    boolean newValue = !staticVariables.preferences.getShowUnknown();
                    staticVariables.preferences.setshowUnknown(newValue);
                    staticVariables.preferences.saveData();
                    callbacks.onFilterChanged();
                }
            },
            allSwitches, isFlaggedEnabled);
    }
    
    private static void buildEventTypeSection(Context context, LinearLayout parent, List<Switch> allSwitches,
                                             boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        if (!hasFilterableEventTypes(context)) {
            return;
        }
        
        int horizontalPadding = dpToPx(context, 16);
        
        TextView header = new TextView(context);
        header.setText(context.getString(R.string.event_type_filters));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);
        
        Set<String> inSchedule = EventTypeConfig.getEventTypesInScheduleExcludingShow();
        for (String canonicalEventType : inSchedule) {
            createEventTypeFilterRow(context, parent, canonicalEventType, allSwitches, isFlaggedEnabled, callbacks);
        }
    }

    /**
     * Section header + unofficial toggle for schedules that contain only Cruiser Organized / Unofficial events.
     */
    private static void buildUnofficialOnlyScheduleSection(Context context, LinearLayout parent, List<Switch> allSwitches,
                                                           boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        if (!BandInfo.hasUnofficialEventsInSchedule()) {
            return;
        }
        int horizontalPadding = dpToPx(context, 16);
        TextView header = new TextView(context);
        header.setText(context.getString(R.string.event_type_filters));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);
        buildUnofficialEventsToggleRow(context, parent, allSwitches, isFlaggedEnabled, callbacks);
    }

    private static void buildUnofficialEventsToggleRow(Context context, LinearLayout parent, List<Switch> allSwitches,
                                                       boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        createEventTypeFilterRow(context, parent, EventTypeConfig.UNOFFICIAL_EVENT, allSwitches, isFlaggedEnabled, callbacks);
    }

    private static void createEventTypeFilterRow(Context context, LinearLayout parent, String canonicalEventType,
                                                 List<Switch> allSwitches, boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        int iconOn = EventTypeConfig.getIconEnabledRes(canonicalEventType, "");
        int iconOff = EventTypeConfig.getIconDisabledRes(canonicalEventType, "");
        boolean isEnabled = EventTypeConfig.isEventTypeVisibleByPreference(canonicalEventType);

        LinearLayout row = new LinearLayout(context);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dpToPx(context, 16), dpToPx(context, 12), dpToPx(context, 16), dpToPx(context, 12));
        row.setBackgroundColor(Color.TRANSPARENT);

        ImageView icon = new ImageView(context);
        if (iconOn != 0) {
            icon.setImageDrawable(AppCompatResources.getDrawable(context, isEnabled ? iconOn : iconOff));
        }
        LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dpToPx(context, 24), dpToPx(context, 24));
        iconParams.setMargins(0, 0, dpToPx(context, 12), 0);
        icon.setLayoutParams(iconParams);

        TextView text = new TextView(context);
        text.setText(EventTypeConfig.getFilterRowText(canonicalEventType));
        text.setTextSize(17);
        text.setTextColor(Color.WHITE);
        text.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

        Switch sw = new Switch(context);
        sw.setChecked(isEnabled);
        sw.setEnabled(!isFlaggedEnabled);
        allSwitches.add(sw);
        sw.setOnCheckedChangeListener((buttonView, checked) -> {
            EventTypeConfig.setEventTypeVisibleByPreference(canonicalEventType, checked);
            staticVariables.preferences.saveData();
            if (iconOn != 0) {
                icon.setImageDrawable(AppCompatResources.getDrawable(context, checked ? iconOn : iconOff));
            }
            callbacks.onFilterChanged();
        });

        row.addView(icon);
        row.addView(text);
        row.addView(sw);
        parent.addView(row);
    }
    
    private static void buildDaysFilterSection(Context context, LinearLayout parent, List<Switch> allSwitches,
                                               boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        final List<String> dayNames = DayFilterHelper.getDayNamesInUseForList();
        if (dayNames == null || dayNames.isEmpty()) {
            return;
        }
        int horizontalPadding = dpToPx(context, 16);

        TextView header = new TextView(context);
        header.setText(context.getString(R.string.days_filters));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);

        for (final String dayName : dayNames) {
            boolean isDayEnabled = staticVariables.preferences.getShowDayEvents(dayName);
            LinearLayout row = new LinearLayout(context);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dpToPx(context, 16), dpToPx(context, 12), dpToPx(context, 16), dpToPx(context, 12));
            row.setBackgroundColor(Color.TRANSPARENT);

            ImageView dayIcon = new ImageView(context);
            dayIcon.setImageDrawable(AppCompatResources.getDrawable(context, R.drawable.icon_sort_time));
            LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dpToPx(context, 24), dpToPx(context, 24));
            iconParams.setMargins(0, 0, dpToPx(context, 12), 0);
            dayIcon.setLayoutParams(iconParams);

            TextView nameText = new TextView(context);
            String displayName = DayFilterHelper.isUnknownLabel(dayName)
                    ? context.getString(R.string.unknown)
                    : dayName;
            nameText.setText(displayName);
            nameText.setTextSize(17);
            nameText.setTextColor(Color.WHITE);
            nameText.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));

            Switch sw = new Switch(context);
            sw.setChecked(isDayEnabled);
            sw.setEnabled(!isFlaggedEnabled);
            allSwitches.add(sw);
            sw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
                @Override
                public void onCheckedChanged(android.widget.CompoundButton buttonView, boolean isChecked) {
                    staticVariables.preferences.setShowDayEvents(dayName, isChecked);
                    staticVariables.preferences.saveData();
                    callbacks.onFilterChanged();
                }
            });

            row.addView(dayIcon);
            row.addView(nameText);
            row.addView(sw);
            parent.addView(row);
        }
    }

    private static void buildLocationSection(Context context, LinearLayout parent, List<String> venueNames,
                                           List<Switch> allSwitches, boolean isFlaggedEnabled, FilterMenuCallbacks callbacks) {
        if (venueNames == null || venueNames.isEmpty()) {
            return;
        }
        int horizontalPadding = dpToPx(context, 16);
        
        TextView header = new TextView(context);
        header.setText(context.getString(R.string.venue_filters));
        header.setTextSize(13);
        header.setTypeface(null, android.graphics.Typeface.BOLD);
        header.setTextColor(Color.parseColor("#FF8E8E93"));
        header.setPadding(horizontalPadding, dpToPx(context, 16), horizontalPadding, dpToPx(context, 8));
        parent.addView(header);
        
        for (final String venueName : venueNames) {
            boolean isVenueEnabled = staticVariables.preferences.getShowVenueEvents(venueName);
            LinearLayout row = new LinearLayout(context);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dpToPx(context, 16), dpToPx(context, 12), dpToPx(context, 16), dpToPx(context, 12));
            row.setBackgroundColor(Color.TRANSPARENT);
            
            ImageView venueIcon = new ImageView(context);
            venueIcon.setImageDrawable(VenueIconHelper.getFilterMenuVenueIcon(context, venueName, isVenueEnabled));
            LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dpToPx(context, 24), dpToPx(context, 24));
            iconParams.setMargins(0, 0, dpToPx(context, 12), 0);
            venueIcon.setLayoutParams(iconParams);
            
            TextView nameText = new TextView(context);
            nameText.setText(venueName != null ? staticVariables.venueDisplayName(venueName) : "");
            nameText.setTextSize(17);
            nameText.setTextColor(Color.WHITE);
            nameText.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
            
            Switch sw = new Switch(context);
            sw.setChecked(isVenueEnabled);
            sw.setEnabled(!isFlaggedEnabled);
            allSwitches.add(sw);
            sw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
                @Override
                public void onCheckedChanged(android.widget.CompoundButton buttonView, boolean isChecked) {
                    if (!isChecked && FilterButtonHandler.blockTurningAllFiltersOn()) {
                        sw.setChecked(true);
                        android.widget.Toast.makeText(context, context.getString(R.string.can_not_hide_all_venues), android.widget.Toast.LENGTH_SHORT).show();
                        return;
                    }
                    staticVariables.preferences.setShowVenueEvents(venueName, isChecked);
                    staticVariables.preferences.saveData();
                    venueIcon.setImageDrawable(VenueIconHelper.getFilterMenuVenueIcon(context, venueName, isChecked));
                    callbacks.onFilterChanged();
                }
            });
            
            row.addView(venueIcon);
            row.addView(nameText);
            row.addView(sw);
            parent.addView(row);
        }
    }
    
    private static LinearLayout createFilterRow(Context context, LinearLayout parent,
                                               int iconResId, int iconAltResId,
                                               int textOnResId, int textOffResId,
                                               boolean isChecked,
                                               View.OnClickListener clickListener,
                                               List<Switch> allSwitches,
                                               boolean disabled) {
        LinearLayout row = new LinearLayout(context);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dpToPx(context, 16), dpToPx(context, 12), dpToPx(context, 16), dpToPx(context, 12));
        row.setBackgroundColor(Color.TRANSPARENT);
        
        ImageView icon = new ImageView(context);
        icon.setImageDrawable(AppCompatResources.getDrawable(context, isChecked ? iconResId : iconAltResId));
        LinearLayout.LayoutParams iconParams = new LinearLayout.LayoutParams(dpToPx(context, 24), dpToPx(context, 24));
        iconParams.setMargins(0, 0, dpToPx(context, 12), 0);
        icon.setLayoutParams(iconParams);
        
        TextView text = new TextView(context);
        text.setText(context.getString(textOffResId));
        text.setTextSize(17);
        text.setTextColor(Color.WHITE);
        text.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f));
        
        Switch sw = new Switch(context);
        sw.setChecked(isChecked);
        sw.setEnabled(!disabled);
        allSwitches.add(sw);
        sw.setOnCheckedChangeListener(new android.widget.CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(android.widget.CompoundButton buttonView, boolean checked) {
                icon.setImageDrawable(AppCompatResources.getDrawable(context, checked ? iconResId : iconAltResId));
                text.setText(context.getString(textOffResId));
                clickListener.onClick(row);
            }
        });
        
        row.addView(icon);
        row.addView(text);
        row.addView(sw);
        parent.addView(row);
        return row;
    }
    
    private static void updateClearAllButtonState(TextView clearAllButton, List<String> venueNames,
                                                 List<Switch> allSwitches, Switch flaggedSwitch, Switch expiredSwitch) {
        boolean anyHidden = false;
        
        if (flaggedSwitch != null && flaggedSwitch.isChecked()) {
            anyHidden = true;
        }
        
        for (Switch sw : allSwitches) {
            if (sw == expiredSwitch) continue; // Hide Expired Events is a preference, not a filter
            if (!sw.isChecked()) {
                anyHidden = true;
                break;
            }
        }
        
        clearAllButton.setClickable(anyHidden);
        clearAllButton.setAlpha(anyHidden ? 1f : 0.4f);
    }
    
    // Helper methods to check if sections should be shown
    private static boolean hasExpiredEvents(Context context) {
        if (BandInfo.scheduleRecords == null || BandInfo.scheduleRecords.isEmpty()) {
            return false;
        }
        long currentTime = System.currentTimeMillis();
        for (String bandName : BandInfo.scheduleRecords.keySet()) {
            scheduleTimeTracker tracker = BandInfo.scheduleRecords.get(bandName);
            if (tracker != null && tracker.scheduleByTime != null) {
                for (Long timeIndex : tracker.scheduleByTime.keySet()) {
                    scheduleHandler event = tracker.scheduleByTime.get(timeIndex);
                    if (event != null && event.getEpochEnd() != null) {
                        if (event.getEffectiveEpochEnd() < currentTime) {
                            return true;
                        }
                    }
                }
            }
        }
        return false;
    }
    
    /**
     * True when parsed schedule has at least one timed row (not bands-only / empty schedule).
     */
    private static boolean hasScheduledEvents(Context context) {
        if (BandInfo.scheduleRecords == null || BandInfo.scheduleRecords.isEmpty()) {
            return false;
        }
        for (scheduleTimeTracker tracker : BandInfo.scheduleRecords.values()) {
            if (tracker != null && tracker.scheduleByTime != null && !tracker.scheduleByTime.isEmpty()) {
                return true;
            }
        }
        return false;
    }

    /**
     * When there is no schedule data, hide Sort / Show Flagged / event-type / venue sections (bands-only mode).
     * When Hide Expired Events is ON, those sections only apply if there is at least one unexpired event.
     */
    private static boolean shouldShowEventRelatedSections(Context context) {
        if (!hasScheduledEvents(context)) {
            return false;
        }
        if (!staticVariables.preferences.getHideExpiredEvents()) {
            return true;
        }
        return hasUnexpiredEvents(context);
    }
    
    private static boolean hasUnexpiredEvents(Context context) {
        if (BandInfo.scheduleRecords == null || BandInfo.scheduleRecords.isEmpty()) {
            return false;
        }
        long currentTime = System.currentTimeMillis();
        for (String bandName : BandInfo.scheduleRecords.keySet()) {
            scheduleTimeTracker tracker = BandInfo.scheduleRecords.get(bandName);
            if (tracker != null && tracker.scheduleByTime != null) {
                for (Long timeIndex : tracker.scheduleByTime.keySet()) {
                    scheduleHandler event = tracker.scheduleByTime.get(timeIndex);
                    if (event != null && event.getEpochEnd() != null && event.getEffectiveEpochEnd() >= currentTime) {
                        return true;
                    }
                }
            }
        }
        return false;
    }
    
    private static boolean hasFlaggedEvents(Context context) {
        return staticVariables.showsIwillAttend > 0;
    }
    
    /**
     * Returns true if the user has ranked any bands (Must/Might/Wont/Unknown).
     * Uses rankStore so it works even when schedule is not present.
     */
    private static boolean hasRankedBands(Context context) {
        Map<String, String> rankings = rankStore.getBandRankings();
        if (rankings == null || rankings.isEmpty()) return false;
        for (String rankValue : rankings.values()) {
            if (rankValue == null || rankValue.isEmpty()) continue;
            if (rankValue.equals(staticVariables.mustSeeIcon) ||
                rankValue.equals(staticVariables.mightSeeIcon) ||
                rankValue.equals(staticVariables.wontSeeIcon) ||
                rankValue.equals(staticVariables.unknownIcon)) {
                return true;
            }
            String icon = staticVariables.getRankIcon(rankValue);
            if (icon != null && !icon.isEmpty()) return true;
        }
        return false;
    }
    
    private static boolean hasFilterableEventTypes(Context context) {
        if (BandInfo.scheduleRecords == null) return false;
        for (scheduleTimeTracker tracker : BandInfo.scheduleRecords.values()) {
            if (tracker == null || tracker.scheduleByTime == null) continue;
            for (scheduleHandler scheduleHandle : tracker.scheduleByTime.values()) {
                if (scheduleHandle == null) continue;
                String eventType = scheduleHandle.getShowType();
                if (EventTypeConfig.isFilterableNonShow(eventType)) {
                    return true;
                }
            }
        }
        return false;
    }
    
    private static int dpToPx(Context context, int dp) {
        return (int) (dp * context.getResources().getDisplayMetrics().density);
    }
}
