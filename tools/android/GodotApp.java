package com.godot.game;

import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Binder;
import android.os.Build;
import android.os.Bundle;
import android.os.IBinder;
import android.os.RemoteException;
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
import java.lang.ref.WeakReference;
import java.util.UUID;

/** Application host for the 4.3 Android library, based on GodotActivity. */
public class GodotApp extends FragmentActivity implements GodotHost {
    // Activity creation runs on the main thread. A cold Android process gets a fresh flag.
    private static boolean engineClaimed;
    private static boolean restartRequested;
    private static final Binder processLifetime = new Binder();
    private static final String LIFETIME = "arrowflow.old_process";
    private static final String LAUNCH = "arrowflow.launch";
    private static final String GENERATION = "arrowflow.handoff";
    private static WeakReference<GodotApp> owner = new WeakReference<>(null);
    private String awaiting;
    private final Runnable recoverOrphan = () -> {
        // Force-stop can cancel the private relay after its generation was committed.
        // A late relay only resumes the task, so this fallback cannot clear a live game.
        if (awaiting != null && hasWindowFocus() && !isFinishing() && !isDestroyed()) claimDeferred();
    };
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
            GodotApp active = owner.get();
            if (active != null && !active.isFinishing() && !active.isDestroyed()) {
                Log.i("ArrowFlowHost", "Closing duplicate Activity while engine owner is live");
                finish();
                return;
            }
            restartGame(getIntent());
            return;
        }
        awaiting = handoff().getString(GENERATION, null);
        if (awaiting != null && !awaiting.equals(getIntent().getStringExtra(GENERATION))) {
            // Framework can restore the old Activity record before the tagged relaunch.
            // In particular, never restore a native GodotFragment into this placeholder.
            super.onCreate(null);
            Log.i("ArrowFlowHost", "Waiting for handoff " + awaiting);
            return;
        }
        engineClaimed = true;
        owner = new WeakReference<>(this);
        if (awaiting != null) consumeGeneration();
        super.onCreate(state);
        attachEngine();
    }

    private SharedPreferences handoff() {
        return getSharedPreferences("android_engine_handoff", MODE_PRIVATE);
    }

    private void consumeGeneration() {
        awaiting = null;
        handoff().edit().remove(GENERATION).apply();
        getWindow().getDecorView().removeCallbacks(recoverOrphan);
    }

    private void claimDeferred() {
        if (engineClaimed) {
            finish();
            return;
        }
        engineClaimed = true;
        owner = new WeakReference<>(this);
        consumeGeneration();
        attachEngine();
    }

    private void attachEngine() {
        Log.i("ArrowFlowHost", "Claiming native engine");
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
            restartGame(intent);
        } else if (awaiting != null && awaiting.equals(intent.getStringExtra(GENERATION))) {
            claimDeferred();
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
        if (awaiting != null) {
            View decor = getWindow().getDecorView();
            decor.removeCallbacks(recoverOrphan);
            if (focused) decor.postDelayed(recoverOrphan, 2500);
        }
        if (focused && fragment != null) getWindow().getDecorView().post(this::applyFullscreen);
    }

    @Override protected void onDestroy() {
        View decor = getWindow().getDecorView();
        decor.removeCallbacks(recoverOrphan);
        decor.removeCallbacks(restoreFullscreen);
        decor.getViewTreeObserver().removeOnGlobalLayoutListener(fullscreenListener);
        super.onDestroy();
    }

    @Override public void onGodotForceQuit(Godot instance) {
        runOnUiThread(() -> { if (getGodot() == instance) ProcessPhoenix.forceQuit(this); });
    }

    @Override public void onGodotRestartRequested(Godot instance) {
        runOnUiThread(() -> { if (getGodot() == instance) restartGame(getIntent()); });
    }

    private void restartGame(Intent incoming) {
        if (restartRequested) return;
        restartRequested = true;
        String generation = UUID.randomUUID().toString();
        if (!handoff().edit().putString(GENERATION, generation).commit()) {
            Log.w("ArrowFlowHost", "Could not persist handoff; using isolated relay task");
        }
        Intent launch = new Intent(incoming).setComponent(getComponentName())
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(GENERATION, generation)
                .putExtra("new_launch_requested", false);
        Bundle handoff = new Bundle();
        handoff.putBinder(LIFETIME, processLifetime);
        handoff.putParcelable(LAUNCH, launch);
        Log.i("ArrowFlowHost", "Replacing retired Godot process");
        // Phoenix adds CLEAR_TASK to its destination. Only its private relay task
        // may be cleared. Android may already have restored the game's task.
        ProcessPhoenix.triggerRebirth(this, new Intent(this, RestartRelay.class).putExtras(handoff));
    }

    /** Runs outside the engine process. Binder death covers either order of framework/Phoenix recovery. */
    public static final class RestartRelay extends Activity implements IBinder.DeathRecipient {
        private IBinder retired;
        private boolean resumed;
        private boolean delivered;

        @Override protected void onCreate(Bundle state) {
            super.onCreate(state);
            Bundle extras = getIntent().getExtras();
            retired = extras == null ? null : extras.getBinder(LIFETIME);
            if (retired != null) {
                try {
                    retired.linkToDeath(this, 0);
                } catch (RemoteException alreadyDead) {
                    retired = null;
                }
            }
        }

        @Override public void binderDied() {
            runOnUiThread(() -> {
                retired = null;
                deliverIfReady();
            });
        }

        @Override protected void onResume() {
            super.onResume();
            resumed = true;
            deliverIfReady();
        }

        @Override protected void onPause() {
            resumed = false;
            super.onPause();
        }

        private void deliverIfReady() {
            if (!resumed || delivered || isFinishing() || isDestroyed()) return;
            if (retired != null && retired.isBinderAlive()) return;
            delivered = true;
            Intent launch = getIntent().getParcelableExtra(LAUNCH);
            if (launch == null) launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
            launch.setClass(this, GodotApp.class)
                    .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
            Log.i("ArrowFlowHost", "Returning to game after retired process exit");
            startActivity(launch);
            finish();
        }

        @Override protected void onDestroy() {
            if (retired != null) retired.unlinkToDeath(this, 0);
            super.onDestroy();
        }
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
