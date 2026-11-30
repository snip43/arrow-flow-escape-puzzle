package com.godot.game;

import android.app.Activity;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.os.SystemClock;
import android.util.Log;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.ViewTreeObserver;
import androidx.activity.OnBackPressedCallback;
import androidx.core.splashscreen.SplashScreen;
import androidx.fragment.app.FragmentActivity;
import org.godotengine.godot.Godot;
import org.godotengine.godot.GodotFragment;
import org.godotengine.godot.GodotHost;
import org.godotengine.godot.R;
import org.godotengine.godot.utils.ProcessPhoenix;

/** Application host for the 4.3 Android library, based on GodotActivity. */
public class GodotApp extends FragmentActivity implements GodotHost {
    // Activity creation runs on the main thread. A cold Android process gets a fresh flag.
    private static boolean engineClaimed;
    private GodotFragment fragment;
    private final ViewTreeObserver.OnGlobalLayoutListener fullscreenListener = this::onFullscreenLayout;
    private final Runnable restoreFullscreen = this::applyFullscreen;
    private boolean restorePending;
    private long lastBackCommit = -10000;

    @Override public void onCreate(Bundle state) {
        SplashScreen.installSplashScreen(this);
        if (engineClaimed) {
            // Restoring FragmentManager state here would initialize a second native engine.
            super.onCreate(null);
            Log.i("ArrowFlowHost", "Replacing retired Godot process");
            ProcessPhoenix.triggerRebirth(this);
            return;
        }
        engineClaimed = true;
        super.onCreate(state);
        setContentView(R.layout.godot_app_layout);
        if (getIntent().getBooleanExtra("force_quit_requested", false)) {
            ProcessPhoenix.forceQuit(this);
            return;
        }
        fragment = (GodotFragment) getSupportFragmentManager().findFragmentById(R.id.godot_fragment_container);
        if (fragment == null) {
            fragment = new GodotFragment();
            getSupportFragmentManager().beginTransaction().replace(R.id.godot_fragment_container, fragment)
                    .setPrimaryNavigationFragment(fragment).commitNowAllowingStateLoss();
        }
        // AndroidX dispatches the committed button or gesture to the same Godot notification.
        getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
            @Override public void handleOnBackPressed() {
                // The platform can deliver the two commits of a single rapid key
                // sequence in separate animation frames. Coalesce before the GL queue.
                long now = SystemClock.uptimeMillis();
                long interval = now - lastBackCommit;
                boolean repeated = interval < 2L * ViewConfiguration.getDoubleTapTimeout();
                Log.d("ArrowFlowBack", repeated ? "Coalesced Back intervalMs=" + interval : "Committed Back uptimeMs=" + now);
                if (repeated) return;
                lastBackCommit = now;
                fragment.onBackPressed();
            }
        });
    }

    @Override public void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        if (intent.getBooleanExtra("force_quit_requested", false)) {
            ProcessPhoenix.forceQuit(this);
        } else if (intent.getBooleanExtra("new_launch_requested", false)) {
            ProcessPhoenix.triggerRebirth(this, new Intent(intent).putExtra("new_launch_requested", false));
        } else if (fragment != null) {
            fragment.onNewIntent(intent);
        }
    }

    @Override public Activity getActivity() { return this; }
    @Override public Godot getGodot() { return fragment == null ? null : fragment.getGodot(); }

    // Godot hides the bars during initialization. Keep its full-screen layout while
    // allowing SystemUI to deliver an edge Back without first revealing the bars.
    private void applyFullscreen() {
        restorePending = false;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && hasWindowFocus()) {
            WindowInsetsController controller = getWindow().getInsetsController();
            if (controller != null) {
                controller.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_DEFAULT);
                controller.hide(WindowInsets.Type.systemBars());
            }
        }
    }

    private void onFullscreenLayout() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && hasWindowFocus() && !restorePending) {
            View decor = getWindow().getDecorView();
            WindowInsets insets = decor.getRootWindowInsets();
            if (insets != null && (insets.isVisible(WindowInsets.Type.statusBars())
                    || insets.isVisible(WindowInsets.Type.navigationBars()))
                    && !insets.isVisible(WindowInsets.Type.ime())) {
                // SystemUI can reveal both bars during an edge gesture. Give the user
                // time to interact with them, then restore the game's original viewport.
                restorePending = true;
                decor.postDelayed(restoreFullscreen, 2500);
            }
        }
    }

    @Override public void onGodotMainLoopStarted() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) runOnUiThread(() -> {
            getWindow().getDecorView().getViewTreeObserver().addOnGlobalLayoutListener(fullscreenListener);
            applyFullscreen();
        });
    }

    @Override public void onWindowFocusChanged(boolean focused) {
        super.onWindowFocusChanged(focused);
        if (focused && fragment != null) getWindow().getDecorView().post(this::applyFullscreen);
    }

    @Override protected void onDestroy() {
        View decor = getWindow().getDecorView();
        decor.removeCallbacks(restoreFullscreen);
        decor.getViewTreeObserver().removeOnGlobalLayoutListener(fullscreenListener);
        super.onDestroy();
    }

    @Override public void onGodotForceQuit(Godot instance) {
        runOnUiThread(() -> { if (getGodot() == instance) ProcessPhoenix.forceQuit(this); });
    }

    @Override public void onGodotRestartRequested(Godot instance) {
        runOnUiThread(() -> { if (getGodot() == instance) ProcessPhoenix.triggerRebirth(this); });
    }

    @Override public void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (fragment != null) fragment.onActivityResult(request, result, data);
    }

    @Override public void onRequestPermissionsResult(int request, String[] names, int[] results) {
        super.onRequestPermissionsResult(request, names, results);
        if (fragment != null) fragment.onRequestPermissionsResult(request, names, results);
    }
}
