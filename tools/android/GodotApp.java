package com.godot.game;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.util.Log;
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

    @Override public void onGodotForceQuit(Godot instance) {
        runOnUiThread(() -> { if (getGodot() == instance) ProcessPhoenix.forceQuit(this); });
    }

    @Override public void onGodotRestartRequested(Godot instance) {
        runOnUiThread(() -> { if (getGodot() == instance) ProcessPhoenix.triggerRebirth(this); });
    }

    @Override public void onBackPressed() {
        if (fragment != null) fragment.onBackPressed();
        else super.onBackPressed();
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
