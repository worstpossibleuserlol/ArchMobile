package com.worstpossibleuserlol.archmobile;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.lang.ref.WeakReference;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Launches the Linux runtime from a loading screen and hands off to Termux. */
public final class MainActivity extends Activity {
    static final String APP = "com.worstpossibleuserlol.archmobile";
    static final String STATUS_ACTION = APP + ".RUNTIME_STATUS";
    static final String RESULT_ACTION = APP + ".RUNTIME_RESULT";
    static final String PREFS = "archmobile_runtime";
    static final String TOKEN_KEY = "runtime_token";
    private static final String TERMUX = "com.termux";
    private static final String TERMUX_SERVICE = "com.termux.app.RunCommandService";
    private static final String TERMUX_BASH = "/data/data/com.termux/files/usr/bin/bash";
    private static final String RUN_ACTION = "com.termux.RUN_COMMAND";
    private static final String RUN_PERMISSION = "com.termux.permission.RUN_COMMAND";
    private static final int PERMISSION_REQUEST = 4102;

    private static final String PATH = "com.termux.RUN_COMMAND_PATH";
    private static final String ARGUMENTS = "com.termux.RUN_COMMAND_ARGUMENTS";
    private static final String BACKGROUND = "com.termux.RUN_COMMAND_BACKGROUND";
    private static final String PENDING_INTENT = "com.termux.RUN_COMMAND_PENDING_INTENT";
    private static final String SESSION_ACTION = "com.termux.RUN_COMMAND_SESSION_ACTION";
    private static final String COMMAND_LABEL = "com.termux.RUN_COMMAND_COMMAND_LABEL";
    private static final String COMMAND_DESCRIPTION = "com.termux.RUN_COMMAND_COMMAND_DESCRIPTION";
    private static volatile WeakReference<MainActivity> current = new WeakReference<>(null);

    private TextView headline;
    private TextView detail;
    private ProgressBar spinner;
    private Button retry;
    private Button openTermux;
    private Button stopSession;
    private Button diagnostics;
    private String token;
    private boolean sessionRequested;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        current = new WeakReference<>(this);
        getWindow().setStatusBarColor(Color.rgb(16, 24, 32));
        getWindow().setNavigationBarColor(Color.rgb(16, 24, 32));
        getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        makeLoadingScreen();
        beginLaunch();
    }

    @Override protected void onDestroy() {
        if (current.get() == this) current.clear();
        getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        super.onDestroy();
    }

    private void makeLoadingScreen() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setGravity(Gravity.CENTER);
        root.setPadding(dp(26), dp(30), dp(26), dp(30));
        root.setBackgroundColor(Color.rgb(16, 24, 32));

        TextView brand = new TextView(this);
        brand.setText("ArchMobile");
        brand.setTextSize(32);
        brand.setTextColor(Color.WHITE);
        brand.setTypeface(null, android.graphics.Typeface.BOLD);
        brand.setGravity(Gravity.CENTER);
        root.addView(brand, new LinearLayout.LayoutParams(-1, -2));

        TextView subtitle = new TextView(this);
        subtitle.setText("Arch Linux ARM64 on Android");
        subtitle.setTextSize(14);
        subtitle.setTextColor(Color.rgb(176, 190, 197));
        subtitle.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams subtitleParams = new LinearLayout.LayoutParams(-1, -2);
        subtitleParams.topMargin = dp(8);
        root.addView(subtitle, subtitleParams);

        spinner = new ProgressBar(this);
        spinner.setIndeterminate(true);
        LinearLayout.LayoutParams spinParams = new LinearLayout.LayoutParams(dp(48), dp(48));
        spinParams.gravity = Gravity.CENTER_HORIZONTAL;
        spinParams.topMargin = dp(44);
        spinParams.bottomMargin = dp(24);
        root.addView(spinner, spinParams);

        headline = new TextView(this);
        headline.setText("Checking Android and Termux…");
        headline.setTextSize(17);
        headline.setTextColor(Color.rgb(128, 203, 196));
        headline.setTypeface(null, android.graphics.Typeface.BOLD);
        headline.setGravity(Gravity.CENTER);
        root.addView(headline, new LinearLayout.LayoutParams(-1, -2));

        detail = new TextView(this);
        detail.setText("Preparing your Linux environment. The first launch downloads the Arch Linux ARM64 filesystem.");
        detail.setTextSize(13);
        detail.setTextColor(Color.rgb(176, 190, 197));
        detail.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams detailParams = new LinearLayout.LayoutParams(-1, -2);
        detailParams.topMargin = dp(12);
        root.addView(detail, detailParams);

        retry = makeButton("Retry launch");
        retry.setVisibility(View.GONE);
        retry.setOnClickListener(v -> beginLaunch());
        addButton(root, retry);

        openTermux = makeButton("Open Termux");
        openTermux.setVisibility(View.GONE);
        openTermux.setOnClickListener(v -> openTermux());
        addButton(root, openTermux);

        stopSession = makeButton("Stop Arch Linux session");
        stopSession.setVisibility(View.GONE);
        stopSession.setOnClickListener(v -> stopLinux());
        addButton(root, stopSession);

        diagnostics = makeButton("Run runtime diagnostics");
        diagnostics.setVisibility(View.GONE);
        diagnostics.setOnClickListener(v -> runDiagnostics());
        addButton(root, diagnostics);

        TextView footer = new TextView(this);
        footer.setText("Android remains the host system · Termux + PRoot-Distro run Linux");
        footer.setTextSize(11);
        footer.setTextColor(Color.rgb(120, 144, 156));
        footer.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams footerParams = new LinearLayout.LayoutParams(-1, -2);
        footerParams.topMargin = dp(40);
        root.addView(footer, footerParams);
        setContentView(root);
    }

    private void addButton(LinearLayout root, Button button) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-1, -2);
        params.topMargin = dp(10);
        root.addView(button, params);
    }

    private Button makeButton(String label) {
        Button button = new Button(this);
        button.setText(label);
        button.setAllCaps(false);
        button.setTextColor(Color.WHITE);
        button.setBackgroundTintList(android.content.res.ColorStateList.valueOf(Color.rgb(38, 73, 82)));
        return button;
    }

    private void beginLaunch() {
        hideActions();
        sessionRequested = false;
        setLoading(true);
        setStatus("Checking Android and Termux…",
                "Verifying the Termux command bridge and Arch Linux runtime.");
        if (!installed(TERMUX)) {
            showFailure("Termux is required",
                    "Install the official Termux app, open it once, then return to ArchMobile. Termux supplies the Linux host runtime; Android is not replaced.");
            return;
        }
        if (!supportsResultCallbacks()) {
            showFailure("Update Termux",
                    "ArchMobile needs Termux 0.109 or newer for command-result callbacks. Update Termux and retry.");
            return;
        }
        if (Build.VERSION.SDK_INT >= 23 && checkSelfPermission(RUN_PERMISSION) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{RUN_PERMISSION}, PERMISSION_REQUEST);
            return;
        }
        token = UUID.randomUUID().toString().replace("-", "");
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(TOKEN_KEY, token).commit();
        dispatchScript("79-prepare-archmobile.sh", "prepare", true);
    }

    private boolean supportsResultCallbacks() {
        try {
            PackageInfo info = getPackageManager().getPackageInfo(TERMUX, 0);
            String version = info.versionName == null ? "" : info.versionName;
            Matcher matcher = Pattern.compile("^(\\d+)\\.(\\d+)").matcher(version);
            if (!matcher.find()) return true;
            int major = Integer.parseInt(matcher.group(1));
            int minor = Integer.parseInt(matcher.group(2));
            return major > 0 || minor >= 109;
        } catch (Exception error) {
            return false;
        }
    }

    @Override public void onRequestPermissionsResult(int request, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(request, permissions, results);
        if (request != PERMISSION_REQUEST) return;
        if (results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
            beginLaunch();
        } else {
            showFailure("Termux permission is required",
                    "Allow “Run commands in Termux environment” in Android Settings → Apps → ArchMobile → Permissions, then tap Retry.");
        }
    }

    private void dispatchScript(String asset, String task, boolean background) {
        try {
            String encoded = android.util.Base64.encodeToString(readAsset(asset), android.util.Base64.NO_WRAP);
            String command = "ARCHMOBILE_STATUS_TOKEN='" + token + "'; export ARCHMOBILE_STATUS_TOKEN; "
                    + "printf '%s' '" + encoded + "' | base64 -d | bash";
            Intent commandIntent = new Intent(RUN_ACTION);
            commandIntent.setClassName(TERMUX, TERMUX_SERVICE);
            commandIntent.putExtra(PATH, TERMUX_BASH);
            commandIntent.putExtra(ARGUMENTS, new String[]{"-lc", command});
            commandIntent.putExtra(BACKGROUND, background);
            commandIntent.putExtra(SESSION_ACTION, "0");
            commandIntent.putExtra(COMMAND_LABEL, "ArchMobile · " + task);
            commandIntent.putExtra(COMMAND_DESCRIPTION,
                    background ? "Checks and prepares the Arch Linux userspace." : "Starts the Arch Linux session.");

            int requestCode = (int) (System.nanoTime() & 0x7fffffff);
            Intent resultIntent = new Intent(this, RuntimeResultReceiver.class);
            resultIntent.setAction(RESULT_ACTION);
            resultIntent.setData(Uri.parse("archmobile://result/" + task + "/" + requestCode));
            resultIntent.putExtra("archmobile_token", token);
            resultIntent.putExtra("archmobile_task", task);
            int flags = PendingIntent.FLAG_ONE_SHOT;
            if (Build.VERSION.SDK_INT >= 31) flags |= PendingIntent.FLAG_MUTABLE;
            PendingIntent callback = PendingIntent.getBroadcast(this, requestCode, resultIntent, flags);
            commandIntent.putExtra(PENDING_INTENT, callback);
            startService(commandIntent);
        } catch (IOException | SecurityException | IllegalStateException error) {
            showFailure("Could not start Termux",
                    message(error) + "\n\nSet allow-external-apps=true in Termux's ~/.termux/termux.properties file, then retry.");
        }
    }

    private void startLinuxSession() {
        if (sessionRequested) return;
        sessionRequested = true;
        setLoading(true);
        setStatus("Launching Arch Linux…",
                "Runtime checks passed. Opening the Arch Linux terminal or installed XFCE desktop.");
        dispatchScript("80-start-archmobile.sh", "session", false);
    }

    private void stopLinux() {
        setLoading(true);
        setStatus("Stopping Arch Linux…", "Verifying the recorded session before requesting a safe shutdown.");
        dispatchScript("89-stop-archmobile.sh", "stop", true);
    }

    private void runDiagnostics() {
        setLoading(true);
        setStatus("Collecting diagnostics…", "Checking Termux, storage, root filesystem, and active sessions.");
        dispatchScript("90-runtime-diagnostics.sh", "diagnostics", true);
    }

    private byte[] readAsset(String name) throws IOException {
        try (InputStream input = getAssets().open("scripts/" + name);
             ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192];
            int count;
            while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
            return output.toByteArray();
        }
    }

    private boolean installed(String packageName) {
        try {
            getPackageManager().getPackageInfo(packageName, 0);
            return true;
        } catch (PackageManager.NameNotFoundException error) {
            return false;
        }
    }

    private void openTermux() {
        Intent launch = getPackageManager().getLaunchIntentForPackage(TERMUX);
        if (launch != null) startActivity(launch);
        else openUrl("https://github.com/termux/termux-app");
    }

    private void openUrl(String url) {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Exception error) {
            Toast.makeText(this, "No browser app is available.", Toast.LENGTH_SHORT).show();
        }
    }

    private void setLoading(boolean loading) {
        spinner.setVisibility(loading ? View.VISIBLE : View.GONE);
        if (loading) headline.setTextColor(Color.rgb(128, 203, 196));
        retry.setVisibility(View.GONE);
    }

    private void setStatus(String title, String description) {
        headline.setText(title);
        detail.setText(description);
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString("last_message", title).apply();
    }

    private void hideActions() {
        retry.setVisibility(View.GONE);
        openTermux.setVisibility(View.GONE);
        stopSession.setVisibility(View.GONE);
        diagnostics.setVisibility(View.GONE);
    }

    private void showFailure(String title, String description) {
        setLoading(false);
        headline.setText(title);
        headline.setTextColor(Color.rgb(255, 183, 77));
        detail.setText(description);
        retry.setVisibility(View.VISIBLE);
        openTermux.setVisibility(View.VISIBLE);
        diagnostics.setVisibility(View.VISIBLE);
        stopSession.setVisibility(View.GONE);
    }

    private void showRunning() {
        setLoading(false);
        headline.setTextColor(Color.rgb(128, 203, 196));
        setStatus("Arch Linux is running", "Your Linux session is open in Termux. Switch to Termux to use your terminal or desktop.");
        openTermux.setVisibility(View.VISIBLE);
        stopSession.setVisibility(View.VISIBLE);
        diagnostics.setVisibility(View.VISIBLE);
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private static String message(Exception error) {
        return error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage();
    }

    static void acceptStatus(android.content.Context context, Intent intent) {
        String supplied = intent.getStringExtra("token");
        String stored = context.getSharedPreferences(PREFS, MODE_PRIVATE).getString(TOKEN_KEY, null);
        if (supplied == null || !supplied.equals(stored)) return;
        String stage = intent.getStringExtra("stage");
        String message = intent.getStringExtra("message");
        if (stage == null || message == null) return;
        context.getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString("last_message", message).apply();
        MainActivity activity = current.get();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            if ("error".equals(stage)) {
                activity.showFailure("ArchMobile runtime check failed", message);
            } else if ("already-running".equals(stage)) {
                activity.setLoading(false);
                activity.setStatus("An Arch Linux session is already active", message);
                activity.openTermux.setVisibility(View.VISIBLE);
                activity.diagnostics.setVisibility(View.VISIBLE);
            } else if ("session-active".equals(stage)) {
                activity.showRunning();
            } else if ("stopped".equals(stage)) {
                activity.setLoading(false);
                activity.setStatus("Arch Linux session stopped", message);
                activity.retry.setVisibility(View.VISIBLE);
                activity.diagnostics.setVisibility(View.VISIBLE);
            } else {
                activity.setLoading(true);
                activity.setStatus(message, "ArchMobile is preparing the Linux userspace.");
            }
        });
    }

    static void acceptResult(android.content.Context context, Intent intent) {
        String supplied = intent.getStringExtra("archmobile_token");
        String stored = context.getSharedPreferences(PREFS, MODE_PRIVATE).getString(TOKEN_KEY, null);
        if (supplied == null || !supplied.equals(stored)) return;
        MainActivity activity = current.get();
        if (activity == null) return;
        String task = intent.getStringExtra("archmobile_task");
        Bundle result = intent.getBundleExtra("result");
        activity.runOnUiThread(() -> activity.handleResult(task, result));
    }

    private void handleResult(String task, Bundle result) {
        if (result == null) {
            showFailure("Termux did not return a result",
                    "Update Termux to 0.109 or newer, then check its RUN_COMMAND permission and allow-external-apps setting.");
            return;
        }
        int internalError = result.getInt("err", -1);
        int exitCode = result.getInt("exitCode", -1);
        String stdout = result.getString("stdout", "");
        String stderr = result.getString("stderr", "");
        String internalMessage = result.getString("errmsg", "");
        if (internalError != -1) {
            showFailure("Termux could not run the command",
                    internalMessage + "\n\nCheck allow-external-apps=true in Termux and the Android permission. Termux may need its Draw Over Apps permission to open the terminal automatically.");
            return;
        }
        if ("prepare".equals(task)) {
            if (exitCode == 0) {
                startLinuxSession();
            } else if (exitCode == 23) {
                setLoading(false);
                setStatus("ArchMobile is already preparing", "Another launch is checking the runtime. Retry after it finishes.");
                retry.setVisibility(View.VISIBLE);
                openTermux.setVisibility(View.VISIBLE);
            } else if (exitCode == 24) {
                setLoading(false);
                setStatus("An Arch Linux session is already active", "Duplicate launch blocked. Open Termux to return to your running Linux environment.");
                openTermux.setVisibility(View.VISIBLE);
                diagnostics.setVisibility(View.VISIBLE);
            } else {
                showFailure("Arch Linux preparation failed",
                        nonEmpty(stderr, stdout, "The runtime exited with code " + exitCode + ". Run diagnostics."));
            }
        } else if ("session".equals(task)) {
            if (exitCode == 0) {
                setLoading(false);
                setStatus("Arch Linux session ended", "The terminal or desktop was closed. Tap Retry to launch Arch Linux again.");
                retry.setVisibility(View.VISIBLE);
                diagnostics.setVisibility(View.VISIBLE);
            } else if (exitCode == 23 || exitCode == 24) {
                setLoading(false);
                setStatus("An Arch Linux session is already active", "A duplicate launch was blocked. Open Termux to use the existing session.");
                openTermux.setVisibility(View.VISIBLE);
                diagnostics.setVisibility(View.VISIBLE);
            } else {
                showFailure("Arch Linux session stopped unexpectedly",
                        nonEmpty(stderr, stdout, "The session exited with code " + exitCode + "."));
            }
        } else if ("stop".equals(task)) {
            setLoading(false);
            setStatus(exitCode == 0 ? "Arch Linux session stopped" : "Could not stop the session",
                    nonEmpty(stdout, stderr, "Stop command exit code: " + exitCode));
            retry.setVisibility(View.VISIBLE);
            diagnostics.setVisibility(View.VISIBLE);
        } else if ("diagnostics".equals(task)) {
            setLoading(false);
            headline.setText("Runtime diagnostics completed");
            detail.setText("Diagnostic output is shown below.");
            new AlertDialog.Builder(this).setTitle("ArchMobile diagnostics")
                    .setMessage(nonEmpty(stdout, stderr, "No diagnostic output was returned."))
                    .setPositiveButton("Close", null).show();
            retry.setVisibility(View.VISIBLE);
        }
    }

    private static String nonEmpty(String first, String second, String fallback) {
        if (first != null && !first.trim().isEmpty()) return first;
        if (second != null && !second.trim().isEmpty()) return second;
        return fallback;
    }
}
