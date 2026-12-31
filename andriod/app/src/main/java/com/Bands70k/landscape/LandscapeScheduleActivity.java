package com.Bands70k.landscape;

import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.res.Configuration;
import android.graphics.Color;
import android.os.Bundle;
import android.util.Log;
import android.view.GestureDetector;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;

import androidx.core.view.ViewCompat;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.localbroadcastmanager.content.LocalBroadcastManager;
import android.widget.LinearLayout;
import android.widget.TextView;
import com.Bands70k.R;
import com.Bands70k.showBandDetails;
import com.Bands70k.DeviceSizeManager;

/**
 * Activity that displays the landscape schedule view
 * All implementation in Java using traditional Android Views
 */
public class LandscapeScheduleActivity extends Activity {
    
    private static final String TAG = "LandscapeSchedule";
    public static final String EXTRA_INITIAL_DAY = "initial_day";
    public static final String EXTRA_HIDE_EXPIRED_EVENTS = "hide_expired_events";
    public static final String EXTRA_IS_SPLIT_VIEW_CAPABLE = "is_split_view_capable";
    /** Result extra: calendar day being viewed when activity finished (e.g. "Day 3") so list can scroll to it. */
    public static final String EXTRA_RESULT_CURRENT_DAY = "result_current_day";
    public static final int REQUEST_CODE_BAND_DETAILS = 1001;
    
    private static final String ACTION_REFRESH_LANDSCAPE_SCHEDULE = "RefreshLandscapeSchedule";

    private LandscapeScheduleView scheduleView;
    private String currentViewingDay;
    private boolean initialIsSplitViewCapable; // Store initial value for reference
    private GestureDetector swipeGestureDetector;
    private BroadcastReceiver refreshScheduleReceiver;
    /** Set when opening band details; cleared after onResume refreshes icons. */
    private boolean awaitingReturnFromBandDetails = false;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        
        // Receive window insets so we can apply Theme A vs Theme B only when needed
        // Note: For Play Console "edge-to-edge deprecated" warning, upgrade to AGP 8.9.1+ and compileSdk 36, then use WindowCompat.enableEdgeToEdge(getWindow()) with androidx.core:core:1.17.0
        WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        getWindow().getDecorView().setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        );

        // Prefer activity + max-window metrics so embedding half-width does not look like a phone.
        DeviceSizeManager.getInstance(this).updateFromActivity(this);
        
        // Get parameters from intent
        String initialDay = getIntent().getStringExtra(EXTRA_INITIAL_DAY);
        boolean hideExpiredEvents = getIntent().getBooleanExtra(EXTRA_HIDE_EXPIRED_EVENTS, false);
        // Manual calendar mode on tablets / open foldables (icon, not orientation).
        boolean isSplitViewCapable =
                DeviceSizeManager.getInstance(this).shouldOfferManualScheduleCalendarToggle(this);
        initialIsSplitViewCapable = isSplitViewCapable; // Store for reference
        
        Log.d(TAG, "Creating LandscapeScheduleActivity - initialDay: " + initialDay + 
              ", hideExpiredEvents: " + hideExpiredEvents + 
              ", isSplitViewCapable: " + isSplitViewCapable + " (dynamic)");
        
        currentViewingDay = initialDay;
        
        // Create the schedule view
        scheduleView = new LandscapeScheduleView(this, initialDay, hideExpiredEvents, isSplitViewCapable);
        scheduleView.setBandTappedListener(new LandscapeScheduleView.OnBandTappedListener() {
            @Override
            public void onBandTapped(String bandName, String currentDay) {
                Log.d(TAG, "Band tapped: " + bandName + " on day: " + currentDay);
                
                // Save the current day for when we return
                if (currentDay != null) {
                    currentViewingDay = currentDay;
                    Log.d(TAG, "Saved current viewing day: " + currentDay);
                }
                
                // CRITICAL: Set the selected band before launching - showBandDetails uses BandInfo.getSelectedBand()
                com.Bands70k.BandInfo.setSelectedBand(bandName);
                Log.d(TAG, "Set selected band to: " + bandName);
                
                // Launch detail activity.
                // Use dynamic device size check (handles foldable devices)
                boolean currentIsSplitViewCapable = DeviceSizeManager.getInstance(LandscapeScheduleActivity.this)
                        .shouldOfferManualScheduleCalendarToggle(LandscapeScheduleActivity.this);
                Intent intent = new Intent(LandscapeScheduleActivity.this, showBandDetails.class);
                intent.putExtra("BandName", bandName);
                intent.putExtra("showCustomBackButton", true);
                intent.putExtra("showAllDetailsInDetails", currentIsSplitViewCapable);
                awaitingReturnFromBandDetails = true;
                startActivityForResult(intent, REQUEST_CODE_BAND_DETAILS);
            }
        });
        
        // Set dismiss listener for tablets (return to list view) - use dynamic check
        setupDismissListener(isSplitViewCapable);
        
        setContentView(scheduleView);
        initializeSwipeGestureDetector();
        refreshScheduleReceiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                if (scheduleView != null && com.Bands70k.scheduleInfo.ACTION_SCHEDULE_DATA_CHANGED.equals(intent.getAction())) {
                    if (isFinishing() || isDestroyed()) {
                        return;
                    }
                    Log.d(TAG, "ScheduleDataChanged received - reloading calendar events");
                    scheduleView.reloadAfterScheduleDownload();
                } else if (scheduleView != null && ACTION_REFRESH_LANDSCAPE_SCHEDULE.equals(intent.getAction())) {
                    Log.d(TAG, "RefreshLandscapeSchedule received - refreshing priority/attendance");
                    // Prefer icon refresh (keeps day); full reload only when membership may change.
                    scheduleView.refreshPriorityAndAttendanceIcons();
                }
            }
        };
        IntentFilter refreshFilter = new IntentFilter(ACTION_REFRESH_LANDSCAPE_SCHEDULE);
        refreshFilter.addAction(com.Bands70k.scheduleInfo.ACTION_SCHEDULE_DATA_CHANGED);
        LocalBroadcastManager.getInstance(this).registerReceiver(refreshScheduleReceiver, refreshFilter);
        // Theme A (full display): no insets → no padding, full screen.
        // Theme B (nav/status bar present): insets > 0 → translucent bar + padding so content doesn't sit under bar.
        ViewCompat.setOnApplyWindowInsetsListener(scheduleView, (v, windowInsets) -> {
            var insets = windowInsets.getInsets(WindowInsetsCompat.Type.systemBars());
            boolean hasSystemBars = insets.top > 0 || insets.bottom > 0 || insets.left > 0 || insets.right > 0;
            if (hasSystemBars) {
                // Theme B: navigation elements present – make nav bar translucent and inset content
                getWindow().setNavigationBarColor(Color.TRANSPARENT);
                getWindow().setStatusBarColor(Color.TRANSPARENT);
                v.setPadding(insets.left, insets.top, insets.right, insets.bottom);
                Log.d(TAG, "Theme B: system bars present, applied insets padding and translucent bars");
                // Rebuild grid with padded width so content does not draw under the bar
                scheduleView.post(() -> scheduleView.refreshCurrentDayContent());
            } else {
                // Theme A: full display – no padding, use full screen
                getWindow().setNavigationBarColor(Color.BLACK);
                getWindow().setStatusBarColor(Color.BLACK);
                v.setPadding(0, 0, 0, 0);
                Log.d(TAG, "Theme A: full display, no insets padding");
                scheduleView.post(() -> scheduleView.refreshCurrentDayContent());
            }
            return windowInsets;
        });
        ViewCompat.requestApplyInsets(scheduleView);
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        if (refreshScheduleReceiver != null) {
            try {
                LocalBroadcastManager.getInstance(this).unregisterReceiver(refreshScheduleReceiver);
            } catch (Exception ignored) { }
            refreshScheduleReceiver = null;
        }
    }
    
    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        
        if (requestCode == REQUEST_CODE_BAND_DETAILS) {
            // Always refresh icons after details — do not require bandName extra
            // (system back / up nav may return without extras on some devices).
            String bandName = data != null ? data.getStringExtra("bandName") : null;
            Log.d(TAG, "Returned from detail screen for band: " + bandName
                    + " resultCode=" + resultCode);
            if (scheduleView != null) {
                scheduleView.refreshPriorityAndAttendanceIcons();
            }
            awaitingReturnFromBandDetails = false;
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        // Safety net: if details closed without a reliable onActivityResult payload,
        // still refresh Must/Might/Wont + attendance icons when we become visible again.
        if (awaitingReturnFromBandDetails && scheduleView != null) {
            Log.d(TAG, "onResume after band details — refreshing priority/attendance icons");
            scheduleView.refreshPriorityAndAttendanceIcons();
            awaitingReturnFromBandDetails = false;
        }
    }
    
    @Override
    public void onConfigurationChanged(Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        // Close any open menus at the start of orientation transition
        com.Bands70k.FilterButtonHandler.dismissFilterPopupIfShowing();
        Log.d(TAG, "Configuration changed - orientation: " + newConfig.orientation + 
              " (ORIENTATION_PORTRAIT=" + Configuration.ORIENTATION_PORTRAIT + 
              ", ORIENTATION_LANDSCAPE=" + Configuration.ORIENTATION_LANDSCAPE + ")");
        
        DeviceSizeManager.getInstance(this).updateFromActivity(this);
        boolean isSplitViewCapable =
                DeviceSizeManager.getInstance(this).shouldOfferManualScheduleCalendarToggle(this);
        
        Log.d(TAG, "Device size after config change - isSplitViewCapable: " + isSplitViewCapable + 
              " (was: " + initialIsSplitViewCapable + ")");
        
        // Update the view's behavior if device size changed
        if (scheduleView != null) {
            scheduleView.updateSplitViewCapable(isSplitViewCapable);
            // Update dismiss listener if needed
            setupDismissListener(isSplitViewCapable);
        }
        
        // For tablets/master-detail view: don't auto-close on portrait rotation
        // Landscape view is controlled by button, not rotation
        if (isSplitViewCapable) {
            Log.d(TAG, "Tablet mode - ignoring portrait rotation (button-controlled)");
            return;
        }
        
        // CRITICAL FIX: Use multiple methods to detect portrait orientation
        // On Pixel Fold front display, display metrics may be stale - use window dimensions instead
        android.util.DisplayMetrics displayMetrics = getResources().getDisplayMetrics();
        int displayWidth = displayMetrics.widthPixels;
        int displayHeight = displayMetrics.heightPixels;
        
        // Get actual window dimensions (more reliable on foldable devices)
        android.view.View decorView = getWindow().getDecorView();
        int windowWidth = decorView.getWidth();
        int windowHeight = decorView.getHeight();
        
        // Use window dimensions if available, otherwise fall back to display metrics
        int width = (windowWidth > 0) ? windowWidth : displayWidth;
        int height = (windowHeight > 0) ? windowHeight : displayHeight;
        
        boolean isPortraitBySize = height > width;
        boolean isPortrait = (newConfig.orientation == Configuration.ORIENTATION_PORTRAIT) || isPortraitBySize;
        
        Log.d(TAG, "Orientation check - config: " + newConfig.orientation + 
              ", display metrics: " + displayWidth + "x" + displayHeight +
              ", window size: " + windowWidth + "x" + windowHeight +
              ", using: " + width + "x" + height +
              ", size-based portrait: " + isPortraitBySize + ", isPortrait: " + isPortrait);
        
        // Phone mode: If rotated back to portrait, close this activity immediately (pass current day so list can scroll to it)
        if (isPortrait) {
            Log.d(TAG, "🚫 Rotated to portrait - closing landscape schedule activity (portrait never shows calendar on phone)");
            finishWithResult(scheduleView != null ? scheduleView.getCurrentDay() : null);
        }
    }
    
    /**
     * Setup dismiss listener based on current device size (handles foldable devices)
     */
    private void setupDismissListener(boolean isSplitViewCapable) {
        if (scheduleView == null) return;
        
        if (isSplitViewCapable) {
            // Set or update dismiss listener for tablets
            scheduleView.setDismissRequestedListener(new LandscapeScheduleView.OnDismissRequestedListener() {
                @Override
                public void onDismissRequested(String currentDay) {
                    Log.d(TAG, "📱 [TABLET_TOGGLE] Dismiss requested - returning to list view, day: " + currentDay);
                    finishWithResult(currentDay);
                }
            });
        } else {
            // Remove dismiss listener for phones
            scheduleView.setDismissRequestedListener(null);
        }
    }

    /** Set result with current calendar day so list can scroll to it, then finish. */
    private void finishWithResult(String currentDay) {
        // Close any open menus before switching back to List
        com.Bands70k.FilterButtonHandler.dismissFilterPopupIfShowing();
        Log.d(TAG, "finishWithResult() called with currentDay: '" + currentDay + "'");
        Intent data = new Intent();
        if (currentDay != null) {
            data.putExtra(EXTRA_RESULT_CURRENT_DAY, currentDay);
            Log.d(TAG, "Setting EXTRA_RESULT_CURRENT_DAY to: '" + currentDay + "'");
            // Store in SharedPreferences as backup in case onActivityResult isn't called reliably
            android.content.SharedPreferences prefs = getSharedPreferences("landscape_schedule", MODE_PRIVATE);
            prefs.edit().putString("pending_day_result", currentDay).apply();
            Log.d(TAG, "✅ Stored day '" + currentDay + "' in SharedPreferences as backup");
        } else {
            Log.w(TAG, "finishWithResult() called with null currentDay - no day will be passed to list");
        }
        setResult(RESULT_OK, data);
        finish();
    }
    
    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        
        // CRITICAL FIX: Also check orientation when window gains focus
        // This catches cases where onConfigurationChanged might not fire
        if (hasFocus) {
            DeviceSizeManager.getInstance(this).updateFromActivity(this);
            boolean isSplitViewCapable =
                    DeviceSizeManager.getInstance(this).shouldOfferManualScheduleCalendarToggle(this);
            
            if (!isSplitViewCapable) {
                // Check orientation using window dimensions (more reliable on foldable devices)
                android.util.DisplayMetrics displayMetrics = getResources().getDisplayMetrics();
                int displayWidth = displayMetrics.widthPixels;
                int displayHeight = displayMetrics.heightPixels;
                
                // Get actual window dimensions
                android.view.View decorView = getWindow().getDecorView();
                int windowWidth = decorView.getWidth();
                int windowHeight = decorView.getHeight();
                
                // Use window dimensions if available, otherwise fall back to display metrics
                int width = (windowWidth > 0) ? windowWidth : displayWidth;
                int height = (windowHeight > 0) ? windowHeight : displayHeight;
                boolean isPortrait = height > width;
                
                Log.d(TAG, "Window focus check - display: " + displayWidth + "x" + displayHeight +
                      ", window: " + windowWidth + "x" + windowHeight +
                      ", using: " + width + "x" + height + ", isPortrait: " + isPortrait);
                
                if (isPortrait) {
                    Log.d(TAG, "🚫 Window focus gained in portrait - closing landscape schedule activity");
                    finishWithResult(scheduleView != null ? scheduleView.getCurrentDay() : null);
                }
            }
        }
    }
    
    @Override
    public void onBackPressed() {
        Log.d(TAG, "Back button pressed — previous day (same as swipe back), or list only if view missing");
        provideSwipeFeedback();
        navigateToPreviousDayLikeSwipe();
    }

    /**
     * Previous-day navigation and messaging; matches swipe-right (back) in {@link #initializeSwipeGestureDetector()}.
     * Caller may invoke {@link #provideSwipeFeedback()} first for parity with fling.
     */
    private void navigateToPreviousDayLikeSwipe() {
        if (scheduleView == null) {
            finishWithResult(null);
            return;
        }
        if (scheduleView.performSwipeToPreviousDay()) {
            String day = scheduleView.getCurrentDay();
            if (day != null) {
                com.Bands70k.HelpMessageHandler.showMessage(
                    getString(com.Bands70k.R.string.viewing_day_format, day), scheduleView);
            }
        } else {
            com.Bands70k.HelpMessageHandler.showMessage(
                getString(com.Bands70k.R.string.no_previous_days), scheduleView);
            scheduleView.performRubberBand(false);
        }
    }

    private void initializeSwipeGestureDetector() {
        swipeGestureDetector = new GestureDetector(this, new GestureDetector.SimpleOnGestureListener() {
            private static final int SWIPE_MIN_DISTANCE = 100;
            private static final int SWIPE_MAX_OFF_PATH = 300;
            private static final int SWIPE_THRESHOLD_VELOCITY = 150;

            @Override
            public boolean onFling(MotionEvent e1, MotionEvent e2, float velocityX, float velocityY) {
                if (e1 == null || e2 == null || scheduleView == null) return false;
                float deltaX = e2.getX() - e1.getX();
                float deltaY = e2.getY() - e1.getY();
                if (Math.abs(deltaX) > Math.abs(deltaY) &&
                    Math.abs(deltaY) < SWIPE_MAX_OFF_PATH &&
                    Math.abs(deltaX) > SWIPE_MIN_DISTANCE &&
                    Math.abs(velocityX) > SWIPE_THRESHOLD_VELOCITY) {
                    provideSwipeFeedback();
                    if (deltaX > 0) {
                        navigateToPreviousDayLikeSwipe();
                    } else {
                        if (scheduleView.performSwipeToNextDay()) {
                            String day = scheduleView.getCurrentDay();
                            if (day != null) {
                                com.Bands70k.HelpMessageHandler.showMessage(
                                    getString(com.Bands70k.R.string.viewing_day_format, day), scheduleView);
                            }
                        } else {
                            com.Bands70k.HelpMessageHandler.showMessage(
                                getString(com.Bands70k.R.string.no_more_days), scheduleView);
                            scheduleView.performRubberBand(true);
                        }
                    }
                    return true;
                }
                return false;
            }
        });
    }

    private void provideSwipeFeedback() {
        try {
            android.os.Vibrator vibrator = (android.os.Vibrator) getSystemService(android.content.Context.VIBRATOR_SERVICE);
            if (vibrator != null && vibrator.hasVibrator()) {
                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                    vibrator.vibrate(android.os.VibrationEffect.createOneShot(50, android.os.VibrationEffect.DEFAULT_AMPLITUDE));
                } else {
                    vibrator.vibrate(50);
                }
            }
        } catch (Exception e) {
            Log.w(TAG, "Could not provide haptic feedback", e);
        }
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        if (swipeGestureDetector != null && swipeGestureDetector.onTouchEvent(event)) {
            return true;
        }
        return super.dispatchTouchEvent(event);
    }
}
