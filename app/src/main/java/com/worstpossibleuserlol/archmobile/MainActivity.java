package com.worstpossibleuserlol.archmobile;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.content.Intent;
import android.content.ContentUris;
import android.content.ContentValues;
import android.database.Cursor;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.MediaStore;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.EditText;
import android.widget.FrameLayout;
import com.airbnb.lottie.LottieAnimationView;
import com.airbnb.lottie.LottieDrawable;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.ByteArrayInputStream;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.lang.ref.WeakReference;
import java.util.ArrayList;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Launches the Linux runtime from a loading screen and hands off to Termux. */
public final class MainActivity extends Activity {
    static final String APP = "com.worstpossibleuserlol.archmobile";
    static final String STATUS_ACTION = APP + ".RUNTIME_STATUS";
    static final String RESULT_ACTION = APP + ".RUNTIME_RESULT";
    static final String PREFS = "archmobile_runtime";
    private static final String PENDING_TOKEN_PREFIX = "pending_runtime_token_";
    private static final long PENDING_TOKEN_TTL_MS = 7L * 24L * 60L * 60L * 1000L;
    private static final Object PENDING_TOKEN_LOCK = new Object();
    private static final String TERMUX = "com.termux";
    private static final String TERMUX_SERVICE = "com.termux.app.RunCommandService";
    private static final String TERMUX_BASH = "/data/data/com.termux/files/usr/bin/bash";
    private static final String RUN_ACTION = "com.termux.RUN_COMMAND";
    private static final String RUN_PERMISSION = "com.termux.permission.RUN_COMMAND";
    private static final int PERMISSION_REQUEST = 4102;
    private static final int ROOTFS_STORAGE_PERMISSION_REQUEST = 4103;
    private static final String ROOTFS_ARCHIVE = "ArchLinuxARM-aarch64-latest.tar.gz";
    private static final String ROOTFS_ASSET = "ArchLinuxARM-aarch64-latest.rootfs";
    private static final String ROOTFS_SIDECAR = ROOTFS_ARCHIVE + ".sha256";
    private static final String ROOTFS_RELATIVE_PATH = Environment.DIRECTORY_DOWNLOADS + "/ArchMobile/";
    private static final String ROOTFS_EXPORT_KEY = "bundled_rootfs_sha256";
    private static final String ROOTFS_IMPORTED_KEY = "bundled_rootfs_imported";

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
    private LottieAnimationView spinner;
    private Button retry;
    private Button openTermux;
    private Button stopSession;
    private Button diagnostics;
    private Button lastDiagnostics;
    private Button runtimeCenter;
    private boolean sessionRequested;
    private boolean isLoading;
    private volatile boolean rootfsWorkCancelled;
    private Button permissionSettings;
    private String pendingScriptAsset;
    private String pendingTask;
    private String pendingAction;
    private String pendingStoreValue;
    private boolean pendingBackground;
    private boolean pendingGuest;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        current = new WeakReference<>(this);
        getWindow().setStatusBarColor(Color.rgb(16, 24, 32));
        getWindow().setNavigationBarColor(Color.rgb(16, 24, 32));
        makeLoadingScreen();
        beginLaunch();
    }

    @Override public void onConfigurationChanged(android.content.res.Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        if (headline == null || detail == null || spinner == null) return;
        spinner.cancelAnimation();
        String savedHeadline = headline.getText().toString();
        String savedDetail = detail.getText().toString();
        int savedHeadlineColor = headline.getCurrentTextColor();
        boolean loadingState = isLoading;
        int spinnerVisibility = spinner.getVisibility();
        int retryVisibility = retry.getVisibility();
        int termuxVisibility = openTermux.getVisibility();
        int stopVisibility = stopSession.getVisibility();
        int diagnosticsVisibility = diagnostics.getVisibility();
        int lastDiagnosticsVisibility = lastDiagnostics.getVisibility();
        int runtimeVisibility = runtimeCenter.getVisibility();
        int permissionVisibility = permissionSettings.getVisibility();
        makeLoadingScreen();
        headline.setText(savedHeadline);
        detail.setText(savedDetail);
        headline.setTextColor(savedHeadlineColor);
        setLoading(loadingState);
        spinner.setVisibility(spinnerVisibility);
        retry.setVisibility(retryVisibility);
        openTermux.setVisibility(termuxVisibility);
        stopSession.setVisibility(stopVisibility);
        diagnostics.setVisibility(diagnosticsVisibility);
        lastDiagnostics.setVisibility(lastDiagnosticsVisibility);
        runtimeCenter.setVisibility(runtimeVisibility);
        permissionSettings.setVisibility(permissionVisibility);
    }

    @Override protected void onDestroy() {
        rootfsWorkCancelled = true;
        if (current.get() == this) current.clear();
        getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (spinner != null) spinner.cancelAnimation();
        super.onDestroy();
    }

    private void makeLoadingScreen() {
        boolean landscape = getResources().getConfiguration().orientation
                == android.content.res.Configuration.ORIENTATION_LANDSCAPE;

        android.widget.ScrollView scroll = new android.widget.ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setClipToPadding(false);
        scroll.setVerticalScrollBarEnabled(false);
        scroll.setBackgroundColor(Color.rgb(8, 13, 24));

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(landscape ? LinearLayout.HORIZONTAL : LinearLayout.VERTICAL);
        root.setGravity(landscape ? Gravity.CENTER_VERTICAL : Gravity.CENTER_HORIZONTAL);
        root.setPadding(dp(18), dp(18), dp(18), dp(22));
        root.setBackgroundColor(Color.rgb(8, 13, 24));

        LinearLayout information = new LinearLayout(this);
        information.setOrientation(LinearLayout.VERTICAL);
        information.setGravity(Gravity.CENTER_HORIZONTAL);
        information.setPadding(dp(18), dp(18), dp(18), dp(18));
        information.setBackground(panelBackground(
                Color.rgb(15, 27, 41), Color.rgb(34, 62, 82), 24));

        LinearLayout actions = new LinearLayout(this);
        actions.setOrientation(LinearLayout.VERTICAL);
        actions.setGravity(Gravity.CENTER_HORIZONTAL);
        actions.setPadding(dp(16), dp(18), dp(16), dp(16));
        actions.setBackground(panelBackground(
                Color.rgb(12, 22, 34), Color.rgb(31, 52, 69), 24));

        if (landscape) {
            LinearLayout.LayoutParams infoParams = new LinearLayout.LayoutParams(0, -2, 1.08f);
            infoParams.rightMargin = dp(10);
            root.addView(information, infoParams);
            LinearLayout.LayoutParams actionParams = new LinearLayout.LayoutParams(0, -2, 0.92f);
            actionParams.leftMargin = dp(10);
            root.addView(actions, actionParams);
        } else {
            root.addView(information, new LinearLayout.LayoutParams(-1, -2));
            LinearLayout.LayoutParams actionParams = new LinearLayout.LayoutParams(-1, -2);
            actionParams.topMargin = dp(14);
            root.addView(actions, actionParams);
        }

        LinearLayout brandCard = new LinearLayout(this);
        brandCard.setOrientation(LinearLayout.HORIZONTAL);
        brandCard.setGravity(Gravity.CENTER_VERTICAL);
        brandCard.setPadding(dp(14), dp(14), dp(14), dp(14));
        brandCard.setBackground(panelBackground(
                Color.rgb(21, 42, 59), Color.rgb(38, 105, 139), 20));

        android.widget.ImageView logo = new android.widget.ImageView(this);
        logo.setImageResource(R.drawable.ic_archmobile_logo);
        logo.setContentDescription("ArchMobile logo");
        LinearLayout.LayoutParams logoParams = new LinearLayout.LayoutParams(dp(58), dp(58));
        logoParams.rightMargin = dp(14);
        brandCard.addView(logo, logoParams);

        LinearLayout brandText = new LinearLayout(this);
        brandText.setOrientation(LinearLayout.VERTICAL);
        brandText.setGravity(Gravity.CENTER_VERTICAL);
        TextView brand = new TextView(this);
        brand.setText("ArchMobile");
        brand.setTextSize(27);
        brand.setTextColor(Color.rgb(242, 249, 255));
        brand.setTypeface(android.graphics.Typeface.create(
                "sans-serif", android.graphics.Typeface.BOLD));
        brandText.addView(brand, new LinearLayout.LayoutParams(-1, -2));

        TextView subtitle = new TextView(this);
        subtitle.setText("Arch Linux ARM64 on Android");
        subtitle.setTextSize(13);
        subtitle.setTextColor(Color.rgb(171, 197, 214));
        LinearLayout.LayoutParams subtitleParams = new LinearLayout.LayoutParams(-1, -2);
        subtitleParams.topMargin = dp(3);
        brandText.addView(subtitle, subtitleParams);

        TextView environmentChip = new TextView(this);
        environmentChip.setText("ROOTLESS  ·  USERSPACE  ·  ARM64");
        environmentChip.setTextSize(9);
        environmentChip.setTextColor(Color.rgb(117, 219, 255));
        environmentChip.setTypeface(android.graphics.Typeface.create(
                "sans-serif-medium", android.graphics.Typeface.NORMAL));
        environmentChip.setLetterSpacing(0.08f);
        LinearLayout.LayoutParams chipParams = new LinearLayout.LayoutParams(-1, -2);
        chipParams.topMargin = dp(7);
        brandText.addView(environmentChip, chipParams);
        brandCard.addView(brandText, new LinearLayout.LayoutParams(0, -2, 1.0f));
        information.addView(brandCard, new LinearLayout.LayoutParams(-1, -2));

        TextView statusLabel = makeSectionLabel("LIVE RUNTIME STATUS");
        LinearLayout.LayoutParams statusLabelParams = new LinearLayout.LayoutParams(-1, -2);
        statusLabelParams.topMargin = dp(22);
        statusLabelParams.bottomMargin = dp(9);
        information.addView(statusLabel, statusLabelParams);

        LinearLayout statusCard = new LinearLayout(this);
        statusCard.setOrientation(LinearLayout.HORIZONTAL);
        statusCard.setGravity(Gravity.CENTER_VERTICAL);
        statusCard.setPadding(dp(14), dp(15), dp(14), dp(15));
        statusCard.setBackground(panelBackground(
                Color.rgb(10, 21, 33), Color.rgb(32, 58, 76), 18));

        FrameLayout spinnerFrame = new FrameLayout(this);
        LinearLayout.LayoutParams spinParams = new LinearLayout.LayoutParams(dp(54), dp(54));
        spinParams.rightMargin = dp(14);
        ProgressBar fallbackSpinner = new ProgressBar(this);
        fallbackSpinner.setIndeterminate(true);
        fallbackSpinner.setVisibility(isLoading ? View.VISIBLE : View.GONE);
        FrameLayout.LayoutParams fallbackParams = new FrameLayout.LayoutParams(
                dp(42), dp(42), Gravity.CENTER);
        spinnerFrame.addView(fallbackSpinner, fallbackParams);
        spinner = new LottieAnimationView(this);
        spinner.setVisibility(View.GONE);
        spinner.setRepeatCount(LottieDrawable.INFINITE);
        spinner.setFailureListener(error -> runOnUiThread(() -> {
            if (isFinishing() || isDestroyed()) return;
            spinner.setVisibility(View.GONE);
            fallbackSpinner.setVisibility(isLoading ? View.VISIBLE : View.GONE);
        }));
        spinner.addLottieOnCompositionLoadedListener(composition -> runOnUiThread(() -> {
            if (isFinishing() || isDestroyed()) return;
            fallbackSpinner.setVisibility(View.GONE);
            if (isLoading) {
                spinner.setVisibility(View.VISIBLE);
                spinner.playAnimation();
            } else {
                spinner.setVisibility(View.GONE);
            }
        }));
        spinner.setAnimation(R.raw.archmobile_loading);
        spinnerFrame.addView(spinner,
                new FrameLayout.LayoutParams(-1, -1, Gravity.CENTER));
        statusCard.addView(spinnerFrame, spinParams);

        LinearLayout statusText = new LinearLayout(this);
        statusText.setOrientation(LinearLayout.VERTICAL);
        statusText.setGravity(Gravity.CENTER_VERTICAL);
        headline = new TextView(this);
        headline.setText("Checking Android and Termux…");
        headline.setTextSize(17);
        headline.setTextColor(Color.rgb(70, 205, 255));
        headline.setTypeface(android.graphics.Typeface.create(
                "sans-serif-medium", android.graphics.Typeface.NORMAL));
        statusText.addView(headline, new LinearLayout.LayoutParams(-1, -2));

        detail = new TextView(this);
        detail.setText("Preparing your bundled Arch Linux ARM64 system. The first launch imports the filesystem included in this APK.");
        detail.setTextSize(13);
        detail.setTextColor(Color.rgb(166, 187, 203));
        detail.setLineSpacing(dp(3), 1.0f);
        LinearLayout.LayoutParams detailParams = new LinearLayout.LayoutParams(-1, -2);
        detailParams.topMargin = dp(7);
        statusText.addView(detail, detailParams);
        statusCard.addView(statusText, new LinearLayout.LayoutParams(0, -2, 1.0f));
        information.addView(statusCard, new LinearLayout.LayoutParams(-1, -2));

        TextView runtimeNote = new TextView(this);
        runtimeNote.setText("Your phone keeps running Android. Arch Linux runs in its own userspace through Termux, so there is no root access or reboot to manage.");
        runtimeNote.setTextSize(12);
        runtimeNote.setTextColor(Color.rgb(143, 166, 183));
        runtimeNote.setLineSpacing(dp(3), 1.0f);
        runtimeNote.setPadding(dp(2), dp(4), dp(2), dp(4));
        LinearLayout.LayoutParams noteParams = new LinearLayout.LayoutParams(-1, -2);
        noteParams.topMargin = dp(15);
        information.addView(runtimeNote, noteParams);

        TextView footer = new TextView(this);
        footer.setText("BUILT FOR ANDROID  ·  POWERED BY ARCH LINUX ARM64");
        footer.setTextSize(9);
        footer.setTextColor(Color.rgb(91, 128, 151));
        footer.setTypeface(android.graphics.Typeface.create(
                "sans-serif-medium", android.graphics.Typeface.NORMAL));
        footer.setLetterSpacing(0.07f);
        footer.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams footerParams = new LinearLayout.LayoutParams(-1, -2);
        footerParams.topMargin = dp(20);
        information.addView(footer, footerParams);

        TextView actionsTitle = new TextView(this);
        actionsTitle.setText("Your Linux workspace");
        actionsTitle.setTextSize(19);
        actionsTitle.setTextColor(Color.rgb(238, 247, 253));
        actionsTitle.setTypeface(android.graphics.Typeface.create(
                "sans-serif", android.graphics.Typeface.BOLD));
        actions.addView(actionsTitle, new LinearLayout.LayoutParams(-1, -2));

        TextView actionsSubtitle = new TextView(this);
        actionsSubtitle.setText("Welcome back. Open your Linux space, find useful tools, or check that everything is working.");
        actionsSubtitle.setTextSize(12);
        actionsSubtitle.setTextColor(Color.rgb(144, 169, 188));
        LinearLayout.LayoutParams actionsSubtitleParams = new LinearLayout.LayoutParams(-1, -2);
        actionsSubtitleParams.topMargin = dp(5);
        actionsSubtitleParams.bottomMargin = dp(10);
        actions.addView(actionsSubtitle, actionsSubtitleParams);

        retry = makeButton("Try again", true);
        retry.setVisibility(View.GONE);
        retry.setOnClickListener(v -> {
            if (pendingScriptAsset != null) dispatchPendingCommand();
            else beginLaunch();
        });
        addButton(actions, retry);

        openTermux = makeButton("Open Linux in Termux");
        openTermux.setVisibility(View.GONE);
        openTermux.setOnClickListener(v -> openTermux());
        addButton(actions, openTermux);

        permissionSettings = makeButton("Permissions & setup");
        permissionSettings.setVisibility(View.GONE);
        permissionSettings.setOnClickListener(v -> showPermissionsMenu());
        addButton(actions, permissionSettings);

        stopSession = makeButton("Close Linux session");
        stopSession.setVisibility(View.GONE);
        stopSession.setOnClickListener(v -> stopLinux());
        addButton(actions, stopSession);

        diagnostics = makeButton("Check that everything is working");
        diagnostics.setVisibility(View.GONE);
        diagnostics.setOnClickListener(v -> runDiagnostics());
        addButton(actions, diagnostics);

        lastDiagnostics = makeButton("View the last health report");
        lastDiagnostics.setVisibility(getSharedPreferences(PREFS, MODE_PRIVATE)
                .contains("last_diagnostics") ? View.VISIBLE : View.GONE);
        lastDiagnostics.setOnClickListener(v -> showSavedDiagnostics());
        addButton(actions, lastDiagnostics);

        runtimeCenter = makeButton("Linux tools & settings", true);
        runtimeCenter.setVisibility(View.GONE);
        runtimeCenter.setOnClickListener(v -> showRuntimeCenter());
        addButton(actions, runtimeCenter);

        TextView actionsFooter = new TextView(this);
        actionsFooter.setText("Explore desktop setup, shared files, app installs, backups, graphics options and workspace tools in Linux tools & settings.");
        actionsFooter.setTextSize(11);
        actionsFooter.setTextColor(Color.rgb(117, 144, 164));
        actionsFooter.setLineSpacing(dp(2), 1.0f);
        LinearLayout.LayoutParams actionsFooterParams = new LinearLayout.LayoutParams(-1, -2);
        actionsFooterParams.topMargin = dp(16);
        actions.addView(actionsFooter, actionsFooterParams);

        scroll.addView(root, new android.widget.ScrollView.LayoutParams(-1, -2));
        setContentView(scroll);
    }

    private TextView makeSectionLabel(String value) {
        TextView label = new TextView(this);
        label.setText(value);
        label.setTextSize(10);
        label.setTextColor(Color.rgb(87, 178, 216));
        label.setTypeface(android.graphics.Typeface.create(
                "sans-serif-medium", android.graphics.Typeface.NORMAL));
        label.setLetterSpacing(0.11f);
        return label;
    }

    private android.graphics.drawable.GradientDrawable panelBackground(
            int fillColor, int strokeColor, int radiusDp) {
        android.graphics.drawable.GradientDrawable surface =
                new android.graphics.drawable.GradientDrawable();
        surface.setColor(fillColor);
        surface.setCornerRadius(dp(radiusDp));
        surface.setStroke(dp(1), strokeColor);
        return surface;
    }

    private void addButton(LinearLayout root, Button button) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-1, -2);
        params.topMargin = dp(9);
        root.addView(button, params);
    }

    private Button makeButton(String label) {
        return makeButton(label, false);
    }

    private Button makeButton(String label, boolean primary) {
        Button button = new Button(this);
        button.setText(label);
        button.setAllCaps(false);
        button.setTextSize(14);
        button.setTypeface(android.graphics.Typeface.create(
                "sans-serif-medium", android.graphics.Typeface.NORMAL));
        button.setLetterSpacing(0.01f);
        button.setGravity(Gravity.CENTER);
        button.setMinHeight(dp(52));
        button.setPadding(dp(18), dp(12), dp(18), dp(12));
        button.setTextColor(primary ? Color.rgb(5, 22, 34) : Color.rgb(226, 240, 249));

        android.graphics.drawable.GradientDrawable surface =
                new android.graphics.drawable.GradientDrawable();
        surface.setColor(primary ? Color.rgb(62, 194, 240) : Color.rgb(25, 47, 64));
        surface.setCornerRadius(dp(14));
        surface.setStroke(dp(1), primary
                ? Color.rgb(110, 221, 255) : Color.rgb(50, 88, 113));
        button.setBackground(new android.graphics.drawable.RippleDrawable(
                android.content.res.ColorStateList.valueOf(Color.argb(56, 255, 255, 255)),
                surface, null));
        button.setElevation(primary ? dp(3) : dp(1));
        return button;
    }

    private void beginLaunch() {
        hideActions();
        sessionRequested = false;
        setLoading(true);
        setStatus("Getting your Linux space ready…",
                "Checking that Termux and the Arch Linux files are ready to go.");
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
        if (checkSelfPermission(RUN_PERMISSION) != PackageManager.PERMISSION_GRANTED) {
            showFailure("Termux permission required",
                    "ArchMobile needs permission to run commands in Termux. Approve the Android permission request, or tap Open ArchMobile permissions and allow “Run commands in Termux environment”, then tap Retry.");
            requestTermuxPermission();
            return;
        }
        if (Build.VERSION.SDK_INT < 29
                && checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{android.Manifest.permission.WRITE_EXTERNAL_STORAGE},
                    ROOTFS_STORAGE_PERMISSION_REQUEST);
            return;
        }
        setStatus("Checking your Linux installation…",
                "ArchMobile checks the actual Termux container first. If its Linux filesystem is missing, the verified copy bundled with this app can be restored.");
        dispatchScript("79-prepare-archmobile.sh", "prepare", true);
    }

    private void prepareBundledRootfs() {
        rootfsWorkCancelled = false;
        setLoading(true);
        setStatus("Preparing bundled Arch Linux…",
                "Checking the included ARM64 filesystem and staging it for Termux.");
        new Thread(() -> {
            try {
                String manifest = new String(readRootfsAsset("manifest.sha256"),
                        java.nio.charset.StandardCharsets.UTF_8).trim();
                Matcher matcher = Pattern.compile("^([0-9a-f]{64})  ([A-Za-z0-9._-]+)$")
                        .matcher(manifest);
                if (!matcher.matches() || !ROOTFS_ASSET.equals(matcher.group(2))) {
                    throw new IOException("The bundled Arch Linux rootfs manifest is invalid.");
                }
                String expectedSha256 = matcher.group(1);
                android.content.SharedPreferences preferences =
                        getSharedPreferences(PREFS, MODE_PRIVATE);
                boolean staged = expectedSha256.equals(
                        preferences.getString(ROOTFS_EXPORT_KEY, ""))
                        && downloadExists(ROOTFS_ARCHIVE)
                        && downloadExists(ROOTFS_SIDECAR)
                        && isStagedArchiveValid(expectedSha256);
                if (!staged) {
                    deleteDownload(ROOTFS_ARCHIVE);
                    deleteDownload(ROOTFS_SIDECAR);
                    try (InputStream input = getAssets().open("rootfs/" + ROOTFS_ASSET)) {
                        String actualSha256 = writeDownload(ROOTFS_ARCHIVE,
                                "application/gzip", input, expectedSha256);
                        if (!expectedSha256.equals(actualSha256)) {
                            deleteDownload(ROOTFS_ARCHIVE);
                            throw new IOException("The bundled Arch Linux archive failed its SHA-256 check.");
                        }
                    }
                    String sidecar = expectedSha256 + "  " + ROOTFS_ARCHIVE + "\n";
                    writeDownload(ROOTFS_SIDECAR, "text/plain",
                            new ByteArrayInputStream(sidecar.getBytes(java.nio.charset.StandardCharsets.UTF_8)),
                            null);
                    preferences.edit().putString(ROOTFS_EXPORT_KEY, expectedSha256).commit();
                }
                if (rootfsWorkCancelled || isFinishing() || isDestroyed()) return;
                runOnUiThread(() -> {
                    if (rootfsWorkCancelled || isFinishing() || isDestroyed()) return;
                    setStatus("Importing bundled Arch Linux…",
                            "The official ARM64 root filesystem is staged. Termux will import it locally.");
                    dispatchScript("79-prepare-archmobile.sh", "prepare", true);
                });
            } catch (Exception error) {
                if (rootfsWorkCancelled || isFinishing() || isDestroyed()) return;
                runOnUiThread(() -> {
                    if (!isFinishing() && !isDestroyed()) {
                        showFailure("Could not stage bundled Arch Linux",
                                message(error) + "\n\nOpen Termux, run termux-setup-storage, grant shared storage access, and retry.");
                    }
                });
            }
        }, "ArchMobile-rootfs-export").start();
    }

    private boolean isStagedArchiveValid(String expectedSha256) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        if (Build.VERSION.SDK_INT >= 29) {
            Uri uri = findDownload(ROOTFS_ARCHIVE);
            if (uri == null) return false;
            try (InputStream input = getContentResolver().openInputStream(uri)) {
                if (input == null) return false;
                byte[] buffer = new byte[1024 * 1024];
                int count;
                while ((count = input.read(buffer)) != -1) {
                    if (rootfsWorkCancelled) throw new IOException("Rootfs verification was cancelled because ArchMobile was closed.");
                    digest.update(buffer, 0, count);
                }
            }
        } else {
            File file = new File(new File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "ArchMobile"), ROOTFS_ARCHIVE);
            if (!file.isFile() || !file.canRead()) return false;
            try (InputStream input = new java.io.FileInputStream(file)) {
                byte[] buffer = new byte[1024 * 1024];
                int count;
                while ((count = input.read(buffer)) != -1) {
                    if (rootfsWorkCancelled) throw new IOException("Rootfs verification was cancelled because ArchMobile was closed.");
                    digest.update(buffer, 0, count);
                }
            }
        }
        return expectedSha256.equals(toHex(digest.digest()));
    }

    private String rootfsDownloadSelection() {
        return MediaStore.MediaColumns.DISPLAY_NAME + "=? AND "
                + MediaStore.MediaColumns.RELATIVE_PATH + "=?";
    }

    private String[] rootfsDownloadSelectionArgs(String displayName) {
        return new String[]{displayName, ROOTFS_RELATIVE_PATH};
    }

    private Uri findDownload(String displayName) {
        if (Build.VERSION.SDK_INT < 29) return null;
        try (Cursor cursor = getContentResolver().query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                new String[]{MediaStore.MediaColumns._ID},
                rootfsDownloadSelection(), rootfsDownloadSelectionArgs(displayName),
                MediaStore.MediaColumns.DATE_MODIFIED + " DESC")) {
            // Ambiguous duplicate rows are never treated as a verified staged file.
            if (cursor == null || cursor.getCount() != 1 || !cursor.moveToFirst()) return null;
            long id = cursor.getLong(0);
            return ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id);
        } catch (Exception ignored) {
            // The caller will attempt a fresh staged export and report any real write error.
        }
        return null;
    }

    private boolean downloadExists(String displayName) {
        if (Build.VERSION.SDK_INT >= 29) return findDownload(displayName) != null;
        File file = new File(new File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "ArchMobile"), displayName);
        return file.isFile() && file.canRead();
    }

    private void deleteDownload(String displayName) {
        if (Build.VERSION.SDK_INT >= 29) {
            try {
                getContentResolver().delete(MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                        rootfsDownloadSelection(), rootfsDownloadSelectionArgs(displayName));
            } catch (Exception error) {
                throw new IllegalStateException(
                        "Could not remove old " + displayName + " entries from Downloads.", error);
            }
            return;
        }
        File file = new File(new File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "ArchMobile"), displayName);
        if (file.exists() && !file.delete()) {
            throw new IllegalStateException("Could not replace " + displayName + " in Downloads.");
        }
    }

    private String writeDownload(String displayName, String mimeType,
                                 InputStream input, String expectedSha256) throws Exception {
        if (Build.VERSION.SDK_INT < 29) {
            File directory = new File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "ArchMobile");
            if (!directory.isDirectory() && !directory.mkdirs()) {
                throw new IOException("Could not create Downloads/ArchMobile.");
            }
            File target = new File(directory, displayName);
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            long copied = 0;
            try (InputStream source = input;
                 OutputStream output = new FileOutputStream(target, false)) {
                byte[] buffer = new byte[1024 * 1024];
                int count;
                while ((count = source.read(buffer)) != -1) {
                    if (rootfsWorkCancelled) throw new IOException("Rootfs staging was cancelled because ArchMobile was closed.");
                    output.write(buffer, 0, count);
                    digest.update(buffer, 0, count);
                    copied += count;
                    updateRootfsProgress(copied);
                }
                output.flush();
            } catch (Exception error) {
                target.delete();
                throw error;
            }
            String actual = toHex(digest.digest());
            if (expectedSha256 != null && !expectedSha256.equals(actual)) {
                target.delete();
                throw new IOException("SHA-256 mismatch while staging " + displayName + ".");
            }
            return actual;
        }

        ContentValues values = new ContentValues();
        values.put(MediaStore.MediaColumns.DISPLAY_NAME, displayName);
        values.put(MediaStore.MediaColumns.MIME_TYPE, mimeType);
        values.put(MediaStore.MediaColumns.RELATIVE_PATH, ROOTFS_RELATIVE_PATH);
        values.put(MediaStore.MediaColumns.IS_PENDING, 1);
        Uri uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values);
        if (uri == null) throw new IOException("Android could not create the bundled rootfs file in Downloads.");
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        long copied = 0;
        try (InputStream source = input;
             OutputStream output = getContentResolver().openOutputStream(uri, "w")) {
            if (output == null) throw new IOException("Android could not open the staged rootfs file.");
            byte[] buffer = new byte[1024 * 1024];
            int count;
            while ((count = source.read(buffer)) != -1) {
                if (rootfsWorkCancelled) throw new IOException("Rootfs staging was cancelled because ArchMobile was closed.");
                output.write(buffer, 0, count);
                digest.update(buffer, 0, count);
                copied += count;
                updateRootfsProgress(copied);
            }
            output.flush();
        } catch (Exception error) {
            getContentResolver().delete(uri, null, null);
            throw error;
        }
        String actual = toHex(digest.digest());
        if (expectedSha256 != null && !expectedSha256.equals(actual)) {
            getContentResolver().delete(uri, null, null);
            throw new IOException("SHA-256 mismatch while staging " + displayName + ".");
        }
        ContentValues ready = new ContentValues();
        ready.put(MediaStore.MediaColumns.IS_PENDING, 0);
        if (getContentResolver().update(uri, ready, null, null) != 1) {
            getContentResolver().delete(uri, null, null);
            throw new IOException("Android could not finish publishing the bundled rootfs file.");
        }
        return actual;
    }

    private void updateRootfsProgress(long copiedBytes) {
        if (rootfsWorkCancelled || isFinishing() || isDestroyed()) return;
        if (copiedBytes == 0 || copiedBytes % (64L * 1024 * 1024) >= 1024 * 1024) return;
        final long megabytes = copiedBytes / (1024 * 1024);
        runOnUiThread(() -> setStatus("Staging bundled Arch Linux…",
                "Copied " + megabytes + " MiB to Downloads/ArchMobile."));
    }

    private static String toHex(byte[] value) {
        StringBuilder result = new StringBuilder(value.length * 2);
        for (byte item : value) result.append(String.format(java.util.Locale.ROOT, "%02x", item & 0xff));
        return result.toString();
    }

    private boolean supportsResultCallbacks() {
        try {
            PackageInfo info = getPackageManager().getPackageInfo(TERMUX, 0);
            String version = info.versionName == null ? "" : info.versionName;
            Matcher matcher = Pattern.compile("^(\\d+)\\.(\\d+)").matcher(version);
            if (!matcher.find()) return false;
            int major = Integer.parseInt(matcher.group(1));
            int minor = Integer.parseInt(matcher.group(2));
            return major > 0 || minor >= 109;
        } catch (Exception error) {
            return false;
        }
    }

    @Override public void onRequestPermissionsResult(int request, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(request, permissions, results);
        if (request == ROOTFS_STORAGE_PERMISSION_REQUEST) {
            if (results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
                beginLaunch();
            } else {
                showFailure("Shared storage permission is required",
                        "ArchMobile must stage its bundled Linux archive in Downloads so Termux can import it. Grant storage access, then retry.");
            }
            return;
        }
        if (request != PERMISSION_REQUEST) return;
        if (results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
            if (pendingScriptAsset != null) dispatchPendingCommand();
            else beginLaunch();
        } else {
            showFailure("Termux permission is required",
                    "Permission was not granted. Tap Open ArchMobile permissions, allow “Run commands in Termux environment”, return here, and tap Retry.");
        }
    }

    private void requestTermuxPermission() {
        try {
            requestPermissions(new String[]{RUN_PERMISSION}, PERMISSION_REQUEST);
        } catch (RuntimeException error) {
            showFailure("Could not request Termux permission",
                    message(error) + "\n\nOpen ArchMobile app permissions and allow “Run commands in Termux environment”.");
        }
    }

    private void dispatchPendingCommand() {
        if (pendingScriptAsset == null) {
            beginLaunch();
            return;
        }
        String asset = pendingScriptAsset;
        String task = pendingTask;
        boolean background = pendingBackground;
        boolean guest = pendingGuest;
        String action = pendingAction;
        String storeValue = pendingStoreValue;
        pendingScriptAsset = null;
        pendingTask = null;
        pendingBackground = false;
        pendingGuest = false;
        pendingAction = null;
        pendingStoreValue = null;
        dispatchScript(asset, task, background, guest, action, storeValue);
    }

    private void showPermissionsMenu() {
        boolean commandAllowed = checkSelfPermission(RUN_PERMISSION) == PackageManager.PERMISSION_GRANTED;
        String[] items = {
                "Run Linux commands in Termux — " + (commandAllowed ? "allowed" : "needs permission"),
                "Check Termux external-command setting",
                "Enable Termux external commands",
                "Set up Android shared-storage access",
                "Allow Termux to open sessions automatically (optional)",
                "Open Termux app settings",
                "Open ArchMobile app settings"
        };
        new AlertDialog.Builder(this).setTitle("Permissions & setup")
                .setMessage("A few setup choices let ArchMobile start Linux and, when you choose, access Android shared files. Optional permissions are not required for a terminal-only session.")
                .setItems(items, (dialog, which) -> {
                    switch (which) {
                        case 0:
                            if (checkSelfPermission(RUN_PERMISSION) == PackageManager.PERMISSION_GRANTED) {
                                Toast.makeText(this, "Termux command permission is already allowed.", Toast.LENGTH_SHORT).show();
                            } else {
                                requestTermuxPermission();
                            }
                            break;
                        case 1:
                            dispatchScript("103-termux-access-setup.sh",
                                    "termux-access-check", false, false, "check");
                            break;
                        case 2:
                            new AlertDialog.Builder(this).setTitle("Enable Termux external commands")
                                    .setMessage("Termux requires allow-external-apps = true before it accepts commands from ArchMobile. This lets ArchMobile run commands inside Termux, so only enable it for an ArchMobile installation you trust.\n\nIn Termux, open ~/.termux/termux.properties, add:\n\nallow-external-apps = true\n\nSave the file, then run termux-reload-settings and return here.")
                                    .setNegativeButton("Not now", null)
                                    .setPositiveButton("Open Termux", (d, w) -> openTermux())
                                    .show();
                            break;
                        case 3:
                            confirmRuntimeAction("Set up Android shared storage?",
                                    "Termux will run termux-setup-storage. Android will ask Termux for access to shared files. This is used to read the Arch Linux archive in Downloads during import; ArchMobile does not request broad file access itself.",
                                    "Continue to Termux", () ->
                                            dispatchScript("103-termux-access-setup.sh",
                                                    "termux-storage-setup", false, false, "storage"));
                            break;
                        case 4:
                            new AlertDialog.Builder(this).setTitle("Optional: automatic session opening")
                                    .setMessage("Android may stop Termux from opening a terminal screen while it is in the background. Allowing Termux to display over other apps can make automatic hand-off work. You can leave this off and tap the Termux notification instead.")
                                    .setNegativeButton("Keep it off", null)
                                    .setPositiveButton("Open Termux setting", (d, w) -> openTermuxOverlaySettings())
                                    .show();
                            break;
                        case 5:
                            openTermuxAppSettings();
                            break;
                        case 6:
                            openAppSettings();
                            break;
                    }
                }).setNegativeButton("Close", null).show();
    }

    private void openTermuxAppSettings() {
        try {
            Intent settings = new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", TERMUX, null));
            startActivity(settings);
        } catch (RuntimeException error) {
            Toast.makeText(this, "Could not open Termux app settings.", Toast.LENGTH_LONG).show();
        }
    }

    private void openTermuxOverlaySettings() {
        try {
            Intent settings;
            if (Build.VERSION.SDK_INT >= 23) {
                settings = new Intent(android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:" + TERMUX));
            } else {
                settings = new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", TERMUX, null));
            }
            startActivity(settings);
        } catch (RuntimeException error) {
            openTermuxAppSettings();
        }
    }

    private void openAppSettings() {
        try {
            Intent settings = new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", getPackageName(), null));
            startActivity(settings);
        } catch (Exception error) {
            Toast.makeText(this, "Could not open ArchMobile app settings.", Toast.LENGTH_LONG).show();
        }
    }

    private void dispatchScript(String asset, String task, boolean background) {
        dispatchScript(asset, task, background, false, null);
    }

    private void dispatchScript(String asset, String task, boolean background, boolean guest, String action) {
        dispatchScript(asset, task, background, guest, action, null);
    }

    private void dispatchScript(String asset, String task, boolean background, boolean guest,
                                String action, String storeValue) {
        if (!installed(TERMUX)) {
            showFailure("Termux is required",
                    "Install and open the official Termux app before running ArchMobile commands.");
            return;
        }
        if (checkSelfPermission(RUN_PERMISSION) != PackageManager.PERMISSION_GRANTED) {
            pendingScriptAsset = asset;
            pendingTask = task;
            pendingBackground = background;
            pendingGuest = guest;
            pendingAction = action;
            pendingStoreValue = storeValue;
            showFailure("Termux permission required",
                    "ArchMobile needs permission to run commands in Termux. Approve the Android permission request, or open ArchMobile app permissions and allow “Run commands in Termux environment”, then retry.");
            requestTermuxPermission();
            return;
        }
        String operationToken = null;
        try {
            if (action != null && !action.matches("[a-z0-9-]+")) throw new IOException("Invalid runtime action.");
            if (storeValue != null && !storeValue.matches("[A-Za-z0-9@._+ -]{1,80}")) {
                throw new IOException("Invalid App Store search or package value.");
            }
            String encoded = android.util.Base64.encodeToString(readAsset(asset), android.util.Base64.NO_WRAP);
            operationToken = UUID.randomUUID().toString().replace("-", "");
            registerPendingToken(this, operationToken);
            String command = "ARCHMOBILE_STATUS_TOKEN='" + operationToken + "'; export ARCHMOBILE_STATUS_TOKEN; ";
            if (action != null) command += "ARCHMOBILE_ACTION='" + action + "'; export ARCHMOBILE_ACTION; ";
            if (storeValue != null) command += "ARCHMOBILE_STORE_VALUE='" + storeValue + "'; export ARCHMOBILE_STORE_VALUE; ";
            command += "printf '%s' '" + encoded + "' | base64 -d | "
                    + (guest ? "proot-distro login archmobile -- /bin/bash -s" : "bash");
            Intent commandIntent = new Intent(RUN_ACTION);
            commandIntent.setClassName(TERMUX, TERMUX_SERVICE);
            commandIntent.putExtra(PATH, TERMUX_BASH);
            commandIntent.putExtra(ARGUMENTS, new String[]{"-lc", command});
            commandIntent.putExtra(BACKGROUND, background);
            commandIntent.putExtra(SESSION_ACTION, "0");
            commandIntent.putExtra(COMMAND_LABEL, "ArchMobile · " + task);
            commandIntent.putExtra(COMMAND_DESCRIPTION,
                    background ? "Runs an ArchMobile maintenance operation." : "Runs an interactive command in Termux.");

            int requestCode = (int) (System.nanoTime() & 0x7fffffff);
            Intent resultIntent = new Intent(this, RuntimeResultReceiver.class);
            resultIntent.setAction(RESULT_ACTION);
            resultIntent.setData(Uri.parse("archmobile://result/" + task + "/" + requestCode));
            resultIntent.putExtra("archmobile_token", operationToken);
            resultIntent.putExtra("archmobile_task", task);
            int flags = PendingIntent.FLAG_ONE_SHOT;
            if (Build.VERSION.SDK_INT >= 31) flags |= PendingIntent.FLAG_MUTABLE;
            PendingIntent callback = PendingIntent.getBroadcast(this, requestCode, resultIntent, flags);
            commandIntent.putExtra(PENDING_INTENT, callback);
            startService(commandIntent);
        } catch (IOException error) {
            if (operationToken != null) removePendingToken(this, operationToken);
            showFailure("Could not prepare the Termux command",
                    message(error) + "\n\nCheck that Termux is installed and its command permission is allowed.");
        } catch (RuntimeException error) {
            if (operationToken != null) removePendingToken(this, operationToken);
            showFailure("Termux could not be started",
                    nonEmpty(message(error), "", "Android rejected the Termux command request.")
                            + "\n\nIn Termux, set allow-external-apps = true in ~/.termux/termux.properties, save it, then run termux-reload-settings.");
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

    private void showRuntimeCenter() {
        final String[] sections = {"Runtime health & updates", "Backup & storage", "Desktop & sharing",
                "Compatibility", "Performance", "Install terminal tools", "Recovery & repair",
                "Workspace checkpoints", "Project Vault", "Arch App Store", "Graphics & GPU Acceleration",
                "Linux workspace & desktop essentials"};
        final String[] descriptions = {
                "System state, rootfs integrity, package updates and safe cleanup",
                "Full Linux backups, restore, export and shared storage",
                "XFCE, display scaling, file manager, keyboard and clipboard",
                "Box64, QEMU x86_64 and per-app launch profiles",
                "CPU, memory, free storage and conservative build-job estimates",
                "Install nnn, btop, Fastfetch, fzf and bat",
                "Inspect failed setup, repair first boot and clean stale downloads",
                "Save and restore terminal sessions and workspace layouts",
                "Encrypted project snapshots, restore staging and retention",
                "Browse and install applications built for Arch Linux ARM64",
                "Experimental Mali GPU bridges, per-app rendering and renderer verification",
                "Shared Android files, familiar home folders, desktop shortcuts and everyday Linux apps"
        };
        final java.util.ArrayList<Integer> visible = new java.util.ArrayList<>();
        for (int i = 0; i < sections.length; i++) visible.add(i);

        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(dp(4), dp(8), dp(4), dp(4));
        panel.setBackgroundColor(Color.rgb(12, 21, 32));

        EditText search = new EditText(this);
        search.setSingleLine(true);
        search.setHint("Search Runtime Center");
        search.setTextColor(Color.rgb(235, 246, 253));
        search.setHintTextColor(Color.rgb(130, 154, 173));
        search.setTextSize(15);
        search.setPadding(dp(14), dp(10), dp(14), dp(10));
        search.setBackground(panelBackground(
                Color.rgb(19, 35, 49), Color.rgb(49, 91, 116), 14));
        panel.addView(search, new LinearLayout.LayoutParams(-1, dp(50)));

        TextView hint = new TextView(this);
        hint.setText("12 tools · Find a feature or task");
        hint.setTextSize(11);
        hint.setTextColor(Color.rgb(125, 155, 177));
        hint.setPadding(dp(4), dp(8), dp(4), dp(4));
        panel.addView(hint, new LinearLayout.LayoutParams(-1, -2));

        android.widget.ListView list = new android.widget.ListView(this);
        list.setDivider(new android.graphics.drawable.ColorDrawable(Color.rgb(34, 55, 72)));
        list.setDividerHeight(dp(1));
        list.setSelector(android.R.color.transparent);
        android.widget.ArrayAdapter<Integer> adapter =
                new android.widget.ArrayAdapter<Integer>(this, android.R.layout.simple_list_item_2, visible) {
            @Override public android.view.View getView(int position, android.view.View convertView,
                                                       android.view.ViewGroup parent) {
                LinearLayout item;
                TextView primary;
                TextView secondary;
                if (convertView instanceof LinearLayout) {
                    item = (LinearLayout) convertView;
                    primary = (TextView) item.getChildAt(0);
                    secondary = (TextView) item.getChildAt(1);
                } else {
                    item = new LinearLayout(MainActivity.this);
                    item.setOrientation(LinearLayout.VERTICAL);
                    item.setPadding(dp(14), dp(11), dp(12), dp(11));
                    primary = new TextView(MainActivity.this);
                    primary.setTextSize(15);
                    primary.setTypeface(android.graphics.Typeface.create(
                            "sans-serif-medium", android.graphics.Typeface.NORMAL));
                    primary.setTextColor(Color.rgb(225, 240, 250));
                    secondary = new TextView(MainActivity.this);
                    secondary.setTextSize(11);
                    secondary.setTextColor(Color.rgb(138, 165, 185));
                    secondary.setPadding(0, dp(3), 0, 0);
                    item.addView(primary, new LinearLayout.LayoutParams(-1, -2));
                    item.addView(secondary, new LinearLayout.LayoutParams(-1, -2));
                }
                int section = getItem(position);
                primary.setText(sections[section]);
                secondary.setText(descriptions[section]);
                return item;
            }
        };
        list.setAdapter(adapter);
        LinearLayout.LayoutParams listParams = new LinearLayout.LayoutParams(-1,
                adaptiveDialogListHeight(410));
        panel.addView(list, listParams);

        AlertDialog dialog = new AlertDialog.Builder(this)
                .setTitle("ArchMobile Runtime Center")
                .setView(panel)
                .setNegativeButton("Close", null)
                .create();
        list.setOnItemClickListener((parent, view, position, id) -> {
            int section = adapter.getItem(position);
            dialog.dismiss();
            openRuntimeSection(section);
        });
        search.addTextChangedListener(new android.text.TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) { }
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {
                String query = s.toString().trim().toLowerCase(java.util.Locale.ROOT);
                visible.clear();
                for (int i = 0; i < sections.length; i++) {
                    if (sections[i].toLowerCase(java.util.Locale.ROOT).contains(query)
                            || descriptions[i].toLowerCase(java.util.Locale.ROOT).contains(query)) {
                        visible.add(i);
                    }
                }
                adapter.notifyDataSetChanged();
                hint.setText(visible.size() + " matching tools");
            }
            @Override public void afterTextChanged(android.text.Editable s) { }
        });
        dialog.show();
    }

    private int adaptiveDialogListHeight(int desiredDp) {
        float density = getResources().getDisplayMetrics().density;
        int screenHeightDp = Math.round(getResources().getDisplayMetrics().heightPixels / density);
        int availableDp = Math.max(120, screenHeightDp - 270);
        return dp(Math.min(desiredDp, availableDp));
    }

    private void openRuntimeSection(int which) {
        switch (which) {
            case 0: showHealthMenu(); break;
            case 1: showStorageMenu(); break;
            case 2: showDesktopMenu(); break;
            case 3: showCompatibilityMenu(); break;
            case 4: runMaintenance("94-performance-center.sh", "report", false, "performance-report"); break;
            case 5:
                confirmRuntimeAction("Install terminal tools?",
                        "ArchMobile will install nnn, btop, Fastfetch, fzf and bat in the ARM64 guest. This downloads packages and uses internal storage.",
                        "Install tools", () ->
                                runMaintenance("85-install-linux-tools.sh", null, false, "linux-tools", true));
                break;
            case 6: showRecoveryMenu(); break;
            case 7: showWorkspaceMenu(); break;
            case 8: showProjectVaultMenu(); break;
            case 9: showArchAppStoreMenu(); break;
            case 10: showGpuMenu(); break;
            case 11: showLinuxWorkspaceMenu(); break;
        }
    }

    private static final class AppStoreEntry {
        final String category;
        final String packageName;
        final String name;
        final String state;
        final String version;
        final String description;
        final String type;

        AppStoreEntry(String category, String packageName, String name, String state,
                      String version, String description, String type) {
            this.category = category;
            this.packageName = packageName;
            this.name = name;
            this.state = state;
            this.version = version;
            this.description = description;
            this.type = type;
        }

        boolean installed() {
            return "installed".equals(state) || "installed-offline".equals(state);
        }

        boolean installable() {
            return "available".equals(state) || "installed".equals(state)
                    || "group-available".equals(state);
        }
    }

    private void showArchAppStoreMenu() {
        String[] sections = {
                "Browse all curated applications",
                "Office & productivity",
                "Graphics & design",
                "Video & audio",
                "Internet & browsers",
                "Development",
                "File managers",
                "Terminal & system tools",
                "Desktop environments",
                "Fonts & accessibility",
                "Search Arch Linux ARM repositories",
                "Installed applications",
                "Update Arch Linux & refresh catalog"
        };
        String[] categories = {"all", "office", "graphics", "media", "internet",
                "development", "files", "terminal", "desktop", "fonts"};
        new AlertDialog.Builder(this).setTitle("Arch App Store · ARM64")
                .setItems(sections, (dialog, which) -> {
                    if (which < categories.length) {
                        runArchAppStoreAction("list", categories[which],
                                "list-" + categories[which], true);
                    } else if (which == 10) {
                        showArchAppStoreSearch();
                    } else if (which == 11) {
                        runArchAppStoreAction("installed", null, "installed", true);
                    } else {
                        new AlertDialog.Builder(this).setTitle("Update Arch Linux?")
                                .setMessage("This runs a complete pacman system upgrade (pacman -Syu) to refresh package databases safely. It may update many installed packages. Review all package changes before confirming.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Review update", (d, w) ->
                                        runArchAppStoreAction("upgrade", null, "upgrade", false))
                                .show();
                    }
                }).setNegativeButton("Back", (dialog, which) -> showRuntimeCenter()).show();
    }

    private void showArchAppStoreSearch() {
        EditText query = new EditText(this);
        query.setSingleLine(true);
        query.setInputType(android.text.InputType.TYPE_CLASS_TEXT
                | android.text.InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        query.setHint("Package name or description");
        new AlertDialog.Builder(this).setTitle("Search ARM64 repositories")
                .setMessage("Searches the configured Arch Linux ARM package databases. A current package database is required.")
                .setView(query)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Search", (dialog, which) -> {
                    String value = query.getText().toString().trim();
                    if (value.isEmpty() || value.length() > 64
                            || !value.matches("[A-Za-z0-9._+ -]+")) {
                        Toast.makeText(this, "Use 1–64 letters, numbers, spaces, dots, underscores, plus signs or hyphens.", Toast.LENGTH_LONG).show();
                        return;
                    }
                    runArchAppStoreAction("search", value, "search", true);
                }).show();
    }

    private void runArchAppStoreAction(String action, String value, String task, boolean background) {
        setLoading(true);
        setStatus("Arch App Store · " + task.replace('-', ' '),
                "Querying the Arch Linux ARM64 package database through pacman.");
        dispatchScript("99-arch-app-store.sh", "maintenance-app-store-" + task,
                background, false, action, value);
    }

    private void showArchAppStoreResults(String output, String task) {
        ArrayList<AppStoreEntry> entries = new ArrayList<>();
        if (output != null) {
            for (String line : output.split("\\R")) {
                if (!line.startsWith("APP\t")) continue;
                String[] fields = line.split("\\t", -1);
                if (fields.length < 8) continue;
                entries.add(new AppStoreEntry(fields[1], fields[2], fields[3],
                        fields[4], fields[5], fields[6], fields[7]));
            }
        }
        String title = task != null && task.contains("installed")
                ? "Installed applications" : "Arch App Store results";
        if (entries.isEmpty()) {
            String message = output == null || output.trim().isEmpty()
                    ? "No package results were returned. Update Arch Linux and try again."
                    : output.length() > 9000 ? output.substring(0, 9000) + "\n… output truncated …" : output;
            new AlertDialog.Builder(this).setTitle(title).setMessage(message)
                    .setPositiveButton("Back to App Store", (dialog, which) -> showArchAppStoreMenu())
                    .setNegativeButton("Close", null).show();
            return;
        }
        ArrayList<AppStoreEntry> filtered = new ArrayList<>(entries);
        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(dp(4), dp(8), dp(4), dp(4));
        panel.setBackgroundColor(Color.rgb(12, 21, 32));

        EditText filter = new EditText(this);
        filter.setSingleLine(true);
        filter.setHint("Filter by app, package or category");
        filter.setTextColor(Color.rgb(235, 246, 253));
        filter.setHintTextColor(Color.rgb(130, 154, 173));
        filter.setTextSize(14);
        filter.setPadding(dp(14), dp(10), dp(14), dp(10));
        filter.setBackground(panelBackground(
                Color.rgb(19, 35, 49), Color.rgb(49, 91, 116), 14));
        panel.addView(filter, new LinearLayout.LayoutParams(-1, dp(50)));

        TextView count = new TextView(this);
        count.setText(entries.size() + " applications");
        count.setTextSize(11);
        count.setTextColor(Color.rgb(125, 155, 177));
        count.setPadding(dp(4), dp(8), dp(4), dp(4));
        panel.addView(count, new LinearLayout.LayoutParams(-1, -2));

        android.widget.ListView list = new android.widget.ListView(this);
        list.setDivider(new android.graphics.drawable.ColorDrawable(Color.rgb(34, 55, 72)));
        list.setDividerHeight(dp(1));
        list.setSelector(android.R.color.transparent);
        android.widget.ArrayAdapter<AppStoreEntry> adapter =
                new android.widget.ArrayAdapter<AppStoreEntry>(this,
                        android.R.layout.simple_list_item_2, filtered) {
            @Override public android.view.View getView(int position, android.view.View convertView,
                                                       android.view.ViewGroup parent) {
                LinearLayout item;
                TextView primary;
                TextView secondary;
                if (convertView instanceof LinearLayout) {
                    item = (LinearLayout) convertView;
                    primary = (TextView) item.getChildAt(0);
                    secondary = (TextView) item.getChildAt(1);
                } else {
                    item = new LinearLayout(MainActivity.this);
                    item.setOrientation(LinearLayout.VERTICAL);
                    item.setPadding(dp(14), dp(10), dp(12), dp(10));
                    primary = new TextView(MainActivity.this);
                    primary.setTextSize(14);
                    primary.setTypeface(android.graphics.Typeface.create(
                            "sans-serif-medium", android.graphics.Typeface.NORMAL));
                    primary.setTextColor(Color.rgb(225, 240, 250));
                    secondary = new TextView(MainActivity.this);
                    secondary.setTextSize(11);
                    secondary.setTextColor(Color.rgb(138, 165, 185));
                    secondary.setPadding(0, dp(3), 0, 0);
                    item.addView(primary, new LinearLayout.LayoutParams(-1, -2));
                    item.addView(secondary, new LinearLayout.LayoutParams(-1, -2));
                }
                AppStoreEntry entry = getItem(position);
                primary.setText(entry.name + "  ·  " + entry.state.replace('-', ' '));
                String metadata = entry.packageName + "  ·  " + entry.category;
                if (!entry.version.isEmpty()) metadata += "  ·  " + entry.version;
                secondary.setText(metadata);
                return item;
            }
        };
        list.setAdapter(adapter);
        panel.addView(list, new LinearLayout.LayoutParams(-1, adaptiveDialogListHeight(400)));

        AlertDialog dialog = new AlertDialog.Builder(this).setTitle(title)
                .setView(panel)
                .setNegativeButton("Back", (d, w) -> showArchAppStoreMenu())
                .create();
        list.setOnItemClickListener((parent, view, position, id) -> {
            AppStoreEntry selected = adapter.getItem(position);
            dialog.dismiss();
            showArchAppStoreDetails(selected);
        });
        filter.addTextChangedListener(new android.text.TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) { }
            @Override public void onTextChanged(CharSequence s, int start, int before, int countChanged) {
                String query = s.toString().trim().toLowerCase(java.util.Locale.ROOT);
                filtered.clear();
                for (AppStoreEntry entry : entries) {
                    String haystack = (entry.name + " " + entry.packageName + " "
                            + entry.category + " " + entry.description + " "
                            + entry.state + " " + entry.version)
                            .toLowerCase(java.util.Locale.ROOT);
                    if (haystack.contains(query)) filtered.add(entry);
                }
                adapter.notifyDataSetChanged();
                count.setText(filtered.size() + " of " + entries.size() + " applications");
            }
            @Override public void afterTextChanged(android.text.Editable s) { }
        });
        dialog.show();
    }

    private void showArchAppStoreDetails(AppStoreEntry entry) {
        String state = entry.state.replace('-', ' ');
        String message = "Package: " + entry.packageName
                + "\nCategory: " + entry.category
                + "\nStatus: " + state
                + (entry.version.isEmpty() ? "" : "\nVersion: " + entry.version)
                + "\n\n" + entry.description
                + "\n\nPackages are checked against the guest's configured ARM64 repositories. "
                + "Graphical applications require a working desktop display; install XFCE + Termux:X11 from Desktop & sharing first. "
                + "Some applications may still be incompatible with Android/PRoot.";
        AlertDialog.Builder builder = new AlertDialog.Builder(this).setTitle(entry.name)
                .setMessage(message).setNegativeButton("Close", null);
        if (entry.installable()) {
            builder.setPositiveButton(entry.type.equals("group") ? "Install group"
                    : entry.installed() ? "Install / upgrade" : "Install",
                    (dialog, which) -> new AlertDialog.Builder(this)
                            .setTitle("Install " + entry.name + "?")
                            .setMessage("Arch App Store will run a full system upgrade together with this install. Pacman will show the complete package, dependency and disk-space transaction. Review it before confirming. Do not interrupt pacman while it is changing packages.")
                            .setNegativeButton("Cancel", null)
                            .setPositiveButton("Continue", (d, w) ->
                                    runArchAppStoreAction("install", entry.packageName,
                                            "install", false))
                            .show());
        }
        if (entry.installed() && "package".equals(entry.type)) {
            builder.setNeutralButton("Remove", (dialog, which) ->
                    new AlertDialog.Builder(this).setTitle("Remove " + entry.name + "?")
                            .setMessage("Pacman will remove the selected package and dependencies no longer required. Review the removal list before confirming.")
                            .setNegativeButton("Cancel", null)
                            .setPositiveButton("Review removal", (d, w) ->
                                    runArchAppStoreAction("remove", entry.packageName,
                                            "remove", false))
                            .show());
        }
        builder.show();
    }

    private void runProjectVaultAction(String action, String task, boolean interactive) {
        runMaintenance("98-project-vault.sh", action, !interactive, "project-vault-" + task, true);
    }

    private void showProjectVaultMenu() {
        String[] items = {"Install / update Restic", "Initialize encrypted repository",
                "Add project folder", "Remove project folder", "Create snapshot now",
                "List snapshots", "Restore file / folder to staging", "Verify repository",
                "Enable automatic snapshots every 30 minutes", "Disable automatic snapshots",
                "Prune old snapshots (keep 7 daily, 4 weekly, 3 monthly)",
                "Project Vault status"};
        new AlertDialog.Builder(this).setTitle("Project Vault")
                .setItems(items, (dialog, which) -> {
                    switch (which) {
                        case 0:
                            confirmRuntimeAction("Install Project Vault tools?",
                                    "This installs curl, bzip2, coreutils and tmux, then downloads the official Restic ARM64 release and verifies its SHA-256 checksum before installation. Pacman will display the package transaction for review.",
                                    "Install tools", () ->
                                            runProjectVaultAction("install", "install", true));
                            break;
                        case 1:
                            new AlertDialog.Builder(this).setTitle("Create encrypted Project Vault?")
                                    .setMessage("Termux will ask you to enter a password twice. Use at least 12 characters and keep a separate copy somewhere safe. The password file is stored locally with restricted permissions; losing the password makes the encrypted repository unreadable.")
                                    .setNegativeButton("Cancel", null)
                                    .setPositiveButton("Initialize", (d, w) ->
                                            runProjectVaultAction("init", "initialize", true))
                                    .show();
                            break;
                        case 2:
                            runProjectVaultAction("add-source", "add-folder", true);
                            break;
                        case 3:
                            runProjectVaultAction("remove-source", "remove-folder", true);
                            break;
                        case 4:
                            runProjectVaultAction("backup", "snapshot", false);
                            break;
                        case 5:
                            runProjectVaultAction("snapshots", "list-snapshots", false);
                            break;
                        case 6:
                            new AlertDialog.Builder(this).setTitle("Restore into a safe staging folder?")
                                    .setMessage("You will choose a snapshot and a file/folder path. Project Vault restores into a separate review folder and will not overwrite the current project.")
                                    .setNegativeButton("Cancel", null)
                                    .setPositiveButton("Continue", (d, w) ->
                                            runProjectVaultAction("restore", "restore", true))
                                    .show();
                            break;
                        case 7:
                            runProjectVaultAction("check", "verify", false);
                            break;
                        case 8:
                            new AlertDialog.Builder(this).setTitle("Enable automatic snapshots?")
                                    .setMessage("Project Vault first creates a snapshot and enables automatic backups every 30 minutes. They start with your next ArchMobile terminal or desktop session and stop when that session exits. This is a local backup on the same device, not protection against device loss.")
                                    .setNegativeButton("Cancel", null)
                                    .setPositiveButton("Enable", (d, w) ->
                                            runProjectVaultAction("auto-on", "auto-enable", false))
                                    .show();
                            break;
                        case 9:
                            runProjectVaultAction("auto-off", "auto-disable", false);
                            break;
                        case 10:
                            new AlertDialog.Builder(this).setTitle("Prune old Project Vault snapshots?")
                                    .setMessage("This applies a retention policy: keep the latest 7 daily, 4 weekly, and 3 monthly snapshots. Older snapshots outside that policy will be forgotten and unused encrypted data blocks will be pruned. This cannot be undone. Your current project files are not changed.")
                                    .setNegativeButton("Cancel", null)
                                    .setPositiveButton("Prune snapshots", (d, w) ->
                                            runProjectVaultAction("prune", "retention-prune", false))
                                    .show();
                            break;
                        case 11:
                            runProjectVaultAction("status", "status", false);
                            break;
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showWorkspaceMenu() {
        String[] items = {"Install / enable workspace checkpoints", "Save workspace now",
                "Restore saved workspace", "Workspace status",
                "Enable terminal scrollback capture", "Disable terminal scrollback capture"};
        new AlertDialog.Builder(this).setTitle("Workspace Checkpoints")
                .setItems(items, (dialog, which) -> {
                    if (which == 0) {
                        new AlertDialog.Builder(this).setTitle("Enable workspace checkpoints?")
                                .setMessage("ArchMobile will install tmux and two pinned open-source plugins in Arch Linux. Close the current plain terminal and relaunch ArchMobile afterward. Automatic saves run every 15 minutes.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Install", (d, w) ->
                                        runMaintenance("97-workspace-checkpoints.sh", "install", false, "workspace-install", true))
                                .show();
                    } else if (which == 1) {
                        runMaintenance("97-workspace-checkpoints.sh", "save", true, "workspace-save", true);
                    } else if (which == 2) {
                        new AlertDialog.Builder(this).setTitle("Restore saved workspace?")
                                .setMessage("tmux-resurrect restores saved terminal sessions, layouts, working directories and supported commands. It does not restore the live memory of programs. Existing panes are handled by the upstream restore tool.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Restore", (d, w) ->
                                        runMaintenance("97-workspace-checkpoints.sh", "restore", true, "workspace-restore", true))
                                .show();
                    } else if (which == 3) {
                        runMaintenance("97-workspace-checkpoints.sh", "status", true, "workspace-status", true);
                    } else if (which == 4) {
                        new AlertDialog.Builder(this).setTitle("Enable scrollback capture?")
                                .setMessage("Future checkpoints can include terminal scrollback. This may contain passwords, private messages, or tokens shown in the terminal. Checkpoints stay in Termux's local Arch home folder with restrictive file permissions.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Enable", (d, w) ->
                                        runMaintenance("97-workspace-checkpoints.sh", "capture-on", true, "workspace-capture-on", true))
                                .show();
                    } else {
                        runMaintenance("97-workspace-checkpoints.sh", "capture-off", true, "workspace-capture-off", true);
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showRecoveryMenu() {
        String[] items = {"Inspect runtime and interrupted setup", "Repair interrupted first boot",
                "Clean abandoned downloads older than 24 hours"};
        new AlertDialog.Builder(this).setTitle("Runtime Recovery & Repair")
                .setItems(items, (dialog, which) -> {
                    if (which == 0) {
                        runMaintenance("96-runtime-recovery.sh", "inspect", false, "recovery-inspect");
                    } else if (which == 1) {
                        new AlertDialog.Builder(this).setTitle("Repair first boot?")
                                .setMessage("This retries Arch Linux keyring setup and package initialization without replacing the installed rootfs. It requires internet access and will not run while Linux is active.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Repair", (d, w) ->
                                        runMaintenance("96-runtime-recovery.sh", "repair-first-boot", false, "recovery-first-boot", false))
                                .show();
                    } else {
                        new AlertDialog.Builder(this).setTitle("Clean abandoned downloads?")
                                .setMessage("Only ArchMobile temporary download folders older than 24 hours will be removed. Installed Linux files and recent downloads are kept.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Clean", (d, w) ->
                                        runMaintenance("96-runtime-recovery.sh", "clean-stale-downloads", false, "recovery-clean-downloads"))
                                .show();
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showHealthMenu() {
        String[] items = {"Runtime status & resources", "Verify root filesystem",
                "Update Arch Linux", "Refresh packages & check database", "Clean safe caches",
                "Update Termux PRoot runtime"};
        new AlertDialog.Builder(this).setTitle("Runtime health & updates")
                .setItems(items, (dialog, which) -> {
                    String[] actions = {"status", "integrity", "update", "repair", "cleanup", "upgrade-host"};
                    String action = actions[which];
                    if ("update".equals(action)) {
                        confirmRuntimeAction("Update Arch Linux?",
                                "Runs a full pacman system upgrade (pacman -Syu). Installed packages and dependencies may change. Save important work and close Linux first.",
                                "Update system", () ->
                                        runMaintenance("91-runtime-center.sh", action, false, "runtime-" + action, false));
                    } else if ("repair".equals(action)) {
                        confirmRuntimeAction("Refresh package databases and repair?",
                                "Runs pacman -Syyu followed by a package database check. This refreshes repository metadata and upgrades packages. It can use significant storage and network data.",
                                "Run repair pass", () ->
                                        runMaintenance("91-runtime-center.sh", action, false, "runtime-" + action, false));
                    } else if ("cleanup".equals(action)) {
                        confirmRuntimeAction("Clean package caches?",
                                "Removes cached package archives and only orphaned PRoot images supported by your PRoot-Distro version. Installed apps and your home files are kept.",
                                "Clean safe caches", () ->
                                        runMaintenance("91-runtime-center.sh", action, false, "runtime-" + action, false));
                    } else if ("upgrade-host".equals(action)) {
                        confirmRuntimeAction("Update Termux PRoot runtime?",
                                "Runs pkg update and reinstalls the Termux proot and proot-distro packages. This changes the Android-side Linux host tools, not the Arch guest.",
                                "Update host tools", () ->
                                        runMaintenance("91-runtime-center.sh", action, false, "runtime-" + action));
                    } else {
                        runMaintenance("91-runtime-center.sh", action, false, "runtime-" + action);
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showStorageMenu() {
        String[] items = {"Create full Linux backup", "Restore latest backup (replaces rootfs)",
                "Export latest backup to Android Downloads", "Prepare shared Android folder",
                "List all Linux backups", "Verify latest backup archive"};
        new AlertDialog.Builder(this).setTitle("Backup & storage")
                .setItems(items, (dialog, which) -> {
                    if (which == 0) {
                        runMaintenance("91-runtime-center.sh", "backup", false, "backup");
                    } else if (which == 1) {
                        new AlertDialog.Builder(this).setTitle("Replace Arch Linux rootfs?")
                                .setMessage("Restore replaces the current ArchMobile filesystem with the latest verified backup. A safety backup is made first, but keep another copy too.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Restore", (d, w) ->
                                        runMaintenance("91-runtime-center.sh", "restore", false, "restore"))
                                .show();
                    } else if (which == 2) {
                        runMaintenance("91-runtime-center.sh", "export", false, "export-backup");
                    } else if (which == 3) {
                        runMaintenance("92-desktop-center.sh", "share", false, "share-folder");
                    } else if (which == 4) {
                        runMaintenance("91-runtime-center.sh", "list-backups", false, "list-backups");
                    } else {
                        runMaintenance("91-runtime-center.sh", "verify-latest", false, "verify-latest-backup");
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showDesktopMenu() {
        String[] items = {"Install XFCE + Termux:X11 packages", "Display scaling: 96 DPI",
                "Display scaling: 120 DPI", "Display scaling: 144 DPI", "Keyboard settings",
                "Mouse settings", "Display settings", "Open graphical file manager",
                "Prepare shared Android folder", "Install clipboard helpers",
                "Apply Mobile Workspace profile", "Mobile Workspace status",
                "Reset Mobile Workspace profile", "Custom display scaling…"};
        new AlertDialog.Builder(this).setTitle("Desktop & sharing")
                .setItems(items, (dialog, which) -> {
                    String[] actions = {"install", "dpi-96", "dpi-120", "dpi-144", "keyboard",
                            "mouse", "display", "file-manager", "share", "clipboard",
                            "mobile-apply", "mobile-status", "mobile-reset"};
                    if (which == 13) {
                        showCustomDpiDialog();
                        return;
                    }
                    String action = actions[which];
                    if ("mobile-apply".equals(action)) {
                        confirmRuntimeAction("Apply Mobile Workspace profile?",
                                "Adds larger XFCE controls, touch-friendly window behavior and desktop shortcuts for installed Linux apps. Existing XFCE values are backed up first so Reset can restore them. Restart XFCE to see all changes.",
                                "Apply profile", () ->
                                        runMaintenance("101-mobile-workspace.sh", "apply", false,
                                                "mobile-workspace-apply", true));
                    } else if ("mobile-status".equals(action)) {
                        runMaintenance("101-mobile-workspace.sh", "status", true,
                                "mobile-workspace-status", true);
                    } else if ("mobile-reset".equals(action)) {
                        confirmRuntimeAction("Reset Mobile Workspace profile?",
                                "Restores the XFCE settings captured before the profile was first applied and removes only ArchMobile-managed desktop shortcuts. Your other shortcuts and files are kept.",
                                "Reset profile", () ->
                                        runMaintenance("101-mobile-workspace.sh", "reset", false,
                                                "mobile-workspace-reset", true));
                    } else if ("install".equals(action)) {
                        confirmRuntimeAction("Install XFCE desktop?",
                                "This installs XFCE, desktop utilities, Termux:X11 and Termux:API. The download can be large and requires free internal storage. The matching Termux:X11 Android companion app must also be installed.",
                                "Install desktop", () ->
                                        runMaintenance("92-desktop-center.sh", action, false, "desktop-" + action, false));
                    } else if ("clipboard".equals(action)) {
                        confirmRuntimeAction("Install clipboard helpers?",
                                "This checks for the Termux:API Android companion and installs two explicit clipboard commands inside Arch Linux. It does not enable continuous X11 clipboard synchronization.",
                                "Continue", () ->
                                        runMaintenance("92-desktop-center.sh", action, false, "desktop-" + action));
                    } else {
                        runMaintenance("92-desktop-center.sh", action, false, "desktop-" + action);
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showCustomDpiDialog() {
        EditText value = new EditText(this);
        value.setSingleLine(true);
        value.setInputType(android.text.InputType.TYPE_CLASS_NUMBER);
        value.setHint("72–200 (example: 135)");
        new AlertDialog.Builder(this).setTitle("Custom desktop scaling")
                .setMessage("Choose a DPI value between 72 and 200. The setting is applied the next time the XFCE desktop starts.")
                .setView(value)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Save DPI", (dialog, which) -> {
                    String entered = value.getText().toString().trim();
                    int dpi;
                    try {
                        dpi = Integer.parseInt(entered);
                    } catch (NumberFormatException error) {
                        Toast.makeText(this, "Enter a whole number from 72 to 200.", Toast.LENGTH_LONG).show();
                        return;
                    }
                    if (dpi < 72 || dpi > 200) {
                        Toast.makeText(this, "DPI must be between 72 and 200.", Toast.LENGTH_LONG).show();
                        return;
                    }
                    runMaintenance("92-desktop-center.sh", "dpi-" + dpi,
                            false, "desktop-dpi-" + dpi);
                }).show();
    }

    private void showLinuxWorkspaceMenu() {
        String[] items = {"Set up Linux home and shared Android files",
                "Check workspace status", "Install command-line essentials",
                "Install lightweight desktop apps", "Reset ArchMobile desktop shortcuts"};
        new AlertDialog.Builder(this).setTitle("Linux Workspace")
                .setItems(items, (dialog, which) -> {
                    switch (which) {
                        case 0:
                            confirmRuntimeAction("Set up your Linux workspace?",
                                    "Creates familiar home folders and shortcuts for apps you already installed. When Termux shared storage is enabled, it also connects Android files at /mnt/shared. Existing files and personal shortcuts are kept.",
                                    "Set up workspace", () ->
                                            runMaintenance("102-linux-workspace.sh", "setup", true,
                                                    "linux-workspace-setup", false));
                            break;
                        case 1:
                            runMaintenance("102-linux-workspace.sh", "status", true,
                                    "linux-workspace-status", false);
                            break;
                        case 2:
                            confirmRuntimeAction("Install command-line essentials?",
                                    "Adds Git, manual pages, shell completion, archive tools, rsync, jq, ripgrep, fd and htop to Arch Linux ARM64. The installer checks repository architecture first. Pacman will show the full upgrade and disk-space changes. Close your Linux session first.",
                                    "Install tools", () ->
                                            runMaintenance("102-linux-workspace.sh", "install-cli", false,
                                                    "linux-cli-essentials", false));
                            break;
                        case 3:
                            confirmRuntimeAction("Install desktop essentials?",
                                    "Adds Mousepad, Ristretto, Xarchiver, Thunar archive integration, XFCE Task Manager and GVFS support. These apps need XFCE/Termux:X11. The installer checks ARM64 package metadata and lets Pacman show all changes. Close your Linux session first.",
                                    "Install desktop apps", () ->
                                            runMaintenance("102-linux-workspace.sh", "install-desktop", false,
                                                    "linux-desktop-essentials", false));
                            break;
                        case 4:
                            confirmRuntimeAction("Reset ArchMobile shortcuts?",
                                    "Removes only desktop shortcuts marked as ArchMobile-managed and the Shared files link created by ArchMobile. Your personal files, folders and other shortcuts stay in place.",
                                    "Reset shortcuts", () ->
                                            runMaintenance("102-linux-workspace.sh", "reset", true,
                                                    "linux-workspace-reset", false));
                            break;
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }
    private void showGpuMenu() {
        String[] items = {"GPU compatibility report",
                "Install Mali GLES / virgl bridge (experimental)",
                "Install ANGLE + Vulkan bridge (experimental)",
                "Configure per-app Linux GPU command",
                "Start GPU bridge", "Stop GPU bridge", "Verify OpenGL renderer"};
        new AlertDialog.Builder(this).setTitle("Graphics & GPU Acceleration")
                .setItems(items, (dialog, which) -> {
                    switch (which) {
                        case 0:
                            runMaintenance("100-gpu-center.sh", "report", true,
                                    "gpu-compatibility-report", false);
                            break;
                        case 1:
                            confirmRuntimeAction("Install GLES / virgl bridge?",
                                    "Installs Termux's virglrenderer Android package and mesa-demos. This uses the existing Android GLES driver through a Linux userspace bridge. It does not install a kernel driver or change /vendor. The published test reports use Mali-G57; Mali-G610 is experimental and must be verified on this phone.",
                                    "Install GLES bridge", () ->
                                            runMaintenance("100-gpu-center.sh", "install-gles", false,
                                                    "gpu-install-gles", false));
                            break;
                        case 2:
                            confirmRuntimeAction("Install ANGLE + Vulkan bridge?",
                                    "Installs Termux ANGLE, virglrenderer and Vulkan loader packages, then registers the existing Mali Vulkan library if it is discoverable. Android's vendor driver is not replaced. This is experimental on Mali-G610 and may not accelerate every app.",
                                    "Install Vulkan bridge", () ->
                                            runMaintenance("100-gpu-center.sh", "install-vulkan", false,
                                                    "gpu-install-vulkan", false));
                            break;
                        case 3:
                            runMaintenance("100-gpu-center.sh", "configure-guest", false,
                                    "gpu-configure-guest", false);
                            break;
                        case 4:
                            runMaintenance("100-gpu-center.sh", "start", false,
                                    "gpu-start", false);
                            break;
                        case 5:
                            runMaintenance("100-gpu-center.sh", "stop", false,
                                    "gpu-stop", false);
                            break;
                        case 6:
                            runMaintenance("100-gpu-center.sh", "verify", false,
                                    "gpu-renderer-verify", false);
                            break;
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showCompatibilityMenu() {
        String[] items = {"Compatibility report", "Install optional Arch Linux x86_64 / QEMU profile",
                "Open x86_64 Arch Linux session", "Build Box64 in ARM64 Arch", "Install per-app launch profiles"};
        new AlertDialog.Builder(this).setTitle("Compatibility")
                .setItems(items, (dialog, which) -> {
                    switch (which) {
                        case 0:
                            runMaintenance("93-compatibility-center.sh", "status", false, "compatibility-report");
                            break;
                        case 1:
                            confirmRuntimeAction("Install x86_64 Arch Linux?",
                                    "This downloads a separate x86_64 Arch userspace and installs QEMU user-mode emulation. It needs substantial storage and runs slower than native ARM64 applications.",
                                    "Install x86_64", () ->
                                            runMaintenance("81-install-x86_64-arch.sh", null, false, "install-qemu-x86_64", false));
                            break;
                        case 2:
                            startInteractiveScript("82-open-x86_64-arch.sh", "x86_64-session");
                            break;
                        case 3:
                            confirmRuntimeAction("Build Box64?",
                                    "This downloads pinned Box64 source code and compiles it inside the ARM64 Arch guest. It may take a while and use significant CPU, memory and storage. The build uses a conservative automatic parallel-job limit.",
                                    "Build Box64", () ->
                                            runMaintenance("90-build-box64.sh", null, false, "build-box64", true));
                            break;
                        case 4:
                            runMaintenance("95-install-app-profiles.sh", null, true, "install-app-profiles", true);
                            break;
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void confirmRuntimeAction(String title, String explanation, String confirmLabel,
                                      Runnable confirmedAction) {
        new AlertDialog.Builder(this)
                .setTitle(title)
                .setMessage(explanation)
                .setNegativeButton("Cancel", null)
                .setPositiveButton(confirmLabel, (dialog, which) -> confirmedAction.run())
                .show();
    }

    private void runMaintenance(String asset, String action, boolean guest, String task) {
        runMaintenance(asset, action, true, task, guest);
    }

    private void runMaintenance(String asset, String action, boolean background, String task, boolean guest) {
        setLoading(true);
        setStatus("Working on your Linux setup…",
                "ArchMobile is running this in Termux. Keep Termux open until the task is finished.");
        dispatchScript(asset, "maintenance-" + task, background, guest, action);
    }

    private void startInteractiveScript(String asset, String task) {
        setLoading(true);
        setStatus("Opening " + task.replace('-', ' ') + "…", "Starting the optional Linux environment.");
        dispatchScript(asset, task, false, false, null);
    }

    private byte[] readRootfsAsset(String name) throws IOException {
        try (InputStream input = getAssets().open("rootfs/" + name);
             ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192];
            int count;
            while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
            return output.toByteArray();
        }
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
        try {
            Intent launch = getPackageManager().getLaunchIntentForPackage(TERMUX);
            if (launch != null) startActivity(launch);
            else openUrl("https://github.com/termux/termux-app");
        } catch (RuntimeException error) {
            Toast.makeText(this, "Could not open Termux. Open it from your Android app list.", Toast.LENGTH_LONG).show();
        }
    }

    private void openUrl(String url) {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Exception error) {
            Toast.makeText(this, "No browser app is available.", Toast.LENGTH_SHORT).show();
        }
    }

    private void setLoading(boolean loading) {
        isLoading = loading;
        spinner.setVisibility(loading ? View.VISIBLE : View.GONE);
        if (loading) {
            getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            headline.setTextColor(Color.rgb(128, 203, 196));
        } else {
            getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        }
        openTermux.setEnabled(!loading);
        permissionSettings.setEnabled(!loading);
        stopSession.setEnabled(!loading);
        diagnostics.setEnabled(!loading);
        lastDiagnostics.setEnabled(!loading);
        runtimeCenter.setEnabled(!loading);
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
        permissionSettings.setVisibility(View.GONE);
        stopSession.setVisibility(View.GONE);
        diagnostics.setVisibility(View.GONE);
        lastDiagnostics.setVisibility(View.GONE);
        runtimeCenter.setVisibility(View.GONE);
    }

    private void showFailure(String title, String description) {
        setLoading(false);
        headline.setText(title);
        headline.setTextColor(Color.rgb(255, 183, 77));
        detail.setText(description);
        retry.setVisibility(View.VISIBLE);
        openTermux.setVisibility(View.VISIBLE);
        boolean termuxAvailable = installed(TERMUX);
        diagnostics.setVisibility(termuxAvailable ? View.VISIBLE : View.GONE);
        lastDiagnostics.setVisibility(termuxAvailable
                && getSharedPreferences(PREFS, MODE_PRIVATE).contains("last_diagnostics")
                ? View.VISIBLE : View.GONE);
        runtimeCenter.setVisibility(termuxAvailable ? View.VISIBLE : View.GONE);
        stopSession.setVisibility(View.GONE);
        permissionSettings.setVisibility(termuxAvailable ? View.VISIBLE : View.GONE);
    }

    private void showRunning() {
        setLoading(false);
        headline.setTextColor(Color.rgb(128, 203, 196));
        setStatus("Your Linux space is ready", "Arch Linux is open in Termux. Switch over to use your terminal or desktop.");
        openTermux.setVisibility(View.VISIBLE);
        stopSession.setVisibility(View.VISIBLE);
        diagnostics.setVisibility(View.VISIBLE);
        lastDiagnostics.setVisibility(getSharedPreferences(PREFS, MODE_PRIVATE)
                .contains("last_diagnostics") ? View.VISIBLE : View.GONE);
        runtimeCenter.setVisibility(View.VISIBLE);
        permissionSettings.setVisibility(View.VISIBLE);
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private static String message(Exception error) {
        return error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage();
    }

    private static String pendingTokenKey(String value) {
        return PENDING_TOKEN_PREFIX + value;
    }

    private static void registerPendingToken(android.content.Context context, String operationToken) {
        long now = System.currentTimeMillis();
        android.content.SharedPreferences preferences =
                context.getSharedPreferences(PREFS, MODE_PRIVATE);
        synchronized (PENDING_TOKEN_LOCK) {
            android.content.SharedPreferences.Editor editor = preferences.edit();
            for (java.util.Map.Entry<String, ?> entry : preferences.getAll().entrySet()) {
                if (!entry.getKey().startsWith(PENDING_TOKEN_PREFIX)
                        || !(entry.getValue() instanceof Long)) continue;
                long issuedAt = (Long) entry.getValue();
                if (issuedAt <= 0L || now - issuedAt > PENDING_TOKEN_TTL_MS) {
                    editor.remove(entry.getKey());
                }
            }
            editor.putLong(pendingTokenKey(operationToken), now);
            if (!editor.commit()) throw new IllegalStateException("Could not save the Termux operation token.");
        }
    }

    private static boolean hasPendingToken(android.content.Context context, String operationToken) {
        if (operationToken == null || operationToken.isEmpty()) return false;
        android.content.SharedPreferences preferences =
                context.getSharedPreferences(PREFS, MODE_PRIVATE);
        synchronized (PENDING_TOKEN_LOCK) {
            long issuedAt = preferences.getLong(pendingTokenKey(operationToken), 0L);
            if (issuedAt <= 0L) return false;
            if (System.currentTimeMillis() - issuedAt > PENDING_TOKEN_TTL_MS) {
                preferences.edit().remove(pendingTokenKey(operationToken)).commit();
                return false;
            }
            return true;
        }
    }

    private static boolean consumePendingToken(android.content.Context context, String operationToken) {
        if (!hasPendingToken(context, operationToken)) return false;
        android.content.SharedPreferences preferences =
                context.getSharedPreferences(PREFS, MODE_PRIVATE);
        synchronized (PENDING_TOKEN_LOCK) {
            long issuedAt = preferences.getLong(pendingTokenKey(operationToken), 0L);
            if (issuedAt <= 0L || System.currentTimeMillis() - issuedAt > PENDING_TOKEN_TTL_MS) {
                preferences.edit().remove(pendingTokenKey(operationToken)).commit();
                return false;
            }
            return preferences.edit().remove(pendingTokenKey(operationToken)).commit();
        }
    }

    private static void removePendingToken(android.content.Context context, String operationToken) {
        if (operationToken == null || operationToken.isEmpty()) return;
        android.content.SharedPreferences preferences =
                context.getSharedPreferences(PREFS, MODE_PRIVATE);
        synchronized (PENDING_TOKEN_LOCK) {
            preferences.edit().remove(pendingTokenKey(operationToken)).apply();
        }
    }

    static void acceptStatus(android.content.Context context, Intent intent) {
        String supplied = intent.getStringExtra("token");
        if (!hasPendingToken(context, supplied)) return;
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
                activity.runtimeCenter.setVisibility(View.VISIBLE);
            } else if ("session-active".equals(stage)) {
                activity.showRunning();
            } else if ("stopped".equals(stage)) {
                activity.setLoading(false);
                activity.setStatus("Arch Linux session stopped", message);
                activity.retry.setVisibility(View.VISIBLE);
                activity.diagnostics.setVisibility(View.VISIBLE);
                activity.runtimeCenter.setVisibility(View.VISIBLE);
            } else {
                activity.setLoading(true);
                activity.setStatus(message, "ArchMobile is preparing the Linux userspace.");
            }
        });
    }

    static void acceptResult(android.content.Context context, Intent intent) {
        String supplied = intent.getStringExtra("archmobile_token");
        if (!consumePendingToken(context, supplied)) return;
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
            String lowerError = internalMessage.toLowerCase(java.util.Locale.ROOT);
            String guidance = lowerError.contains("allow-external-apps")
                    ? "Open Termux and edit ~/.termux/termux.properties. Add allow-external-apps = true, save, then run termux-reload-settings. This setting allows ArchMobile to execute commands inside Termux."
                    : "Check the Termux command permission in Android app settings. Open Permissions & setup for guided steps.";
            showFailure("Termux could not run the command",
                    nonEmpty(internalMessage, "", "Termux rejected the command request.") + "\n\n" + guidance);
            return;
        }
        if ("prepare".equals(task)) {
            if (exitCode == 0) {
                getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                        .putBoolean(ROOTFS_IMPORTED_KEY, true).apply();
                startLinuxSession();
            } else if (exitCode == 23) {
                setLoading(false);
                setStatus("ArchMobile is already preparing", "Another launch is checking the runtime. Retry after it finishes.");
                retry.setVisibility(View.VISIBLE);
                openTermux.setVisibility(View.VISIBLE);
                runtimeCenter.setVisibility(View.VISIBLE);
            } else if (exitCode == 24) {
                setLoading(false);
                setStatus("Your Linux session is already open", "ArchMobile found an active Linux session. Open Termux to return to it.");
                openTermux.setVisibility(View.VISIBLE);
                diagnostics.setVisibility(View.VISIBLE);
                runtimeCenter.setVisibility(View.VISIBLE);
                permissionSettings.setVisibility(View.VISIBLE);
            } else if (exitCode == 25) {
                getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                        .putBoolean(ROOTFS_IMPORTED_KEY, false).apply();
                prepareBundledRootfs();
            } else if (exitCode == 26) {
                getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                        .putBoolean(ROOTFS_IMPORTED_KEY, false).apply();
                showFailure("Termux needs shared-storage access",
                        "Before Linux can be imported, Termux must be able to read Android's shared Download folder. Open Permissions & setup, choose Set up Android shared-storage access, and approve the Android prompt.");
            } else {
                String preparationOutput = nonEmpty(stderr, stdout,
                        "The runtime exited with code " + exitCode + ". Open Runtime Diagnostics for details.");
                showFailure("Arch Linux setup needs attention", preparationOutput);
            }
        } else if ("termux-storage-setup".equals(task)) {
            if (exitCode == 0) {
                dispatchScript("79-prepare-archmobile.sh", "prepare", true);
            } else {
                showFailure("Termux storage setup was not completed",
                        nonEmpty(stderr, stdout, "Termux did not confirm access to shared Android storage.")
                                + "\n\nOpen Permissions & setup to retry or review Termux's Android storage permission.");
            }
        } else if ("termux-access-check".equals(task)) {
            setLoading(false);
            if (exitCode == 0) {
                headline.setTextColor(Color.rgb(128, 203, 196));
                setStatus("Termux external commands are enabled",
                        nonEmpty(stdout, "", "Termux is ready to receive commands from ArchMobile."));
                runtimeCenter.setVisibility(View.VISIBLE);
                permissionSettings.setVisibility(View.VISIBLE);
            } else if (exitCode == 20) {
                showFailure("One Termux setting still needs attention",
                        nonEmpty(stdout, "", "Set allow-external-apps = true in ~/.termux/termux.properties, save the file, then run termux-reload-settings."));
            } else {
                showFailure("Could not check Termux settings",
                        nonEmpty(stderr, stdout, "The Termux settings check could not be completed."));
            }
        } else if ("session".equals(task)) {
            if (exitCode == 0) {
                setLoading(false);
                setStatus("Arch Linux session ended", "The terminal or desktop was closed. Tap Retry to launch Arch Linux again.");
                retry.setVisibility(View.VISIBLE);
                diagnostics.setVisibility(View.VISIBLE);
                runtimeCenter.setVisibility(View.VISIBLE);
            } else if (exitCode == 23 || exitCode == 24) {
                setLoading(false);
                setStatus("An Arch Linux session is already active", "A duplicate launch was blocked. Open Termux to use the existing session.");
                openTermux.setVisibility(View.VISIBLE);
                diagnostics.setVisibility(View.VISIBLE);
                runtimeCenter.setVisibility(View.VISIBLE);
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
            runtimeCenter.setVisibility(View.VISIBLE);
        } else if ("x86_64-session".equals(task)) {
            setLoading(false);
            setStatus(exitCode == 0 ? "x86_64 Linux session ended" : "x86_64 Linux session stopped",
                    nonEmpty(stdout, stderr, "x86_64 session exit code: " + exitCode));
            retry.setVisibility(View.VISIBLE);
            openTermux.setVisibility(View.VISIBLE);
            runtimeCenter.setVisibility(View.VISIBLE);
        } else if ("diagnostics".equals(task)) {
            setLoading(false);
            headline.setText("Runtime diagnostics completed");
            detail.setText("The read-only system report is ready. Copy it or share it for troubleshooting.");
            String report = nonEmpty(stdout, stderr, "No diagnostic output was returned.");
            getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                    .putString("last_diagnostics", report)
                    .putLong("last_diagnostics_time", System.currentTimeMillis())
                    .apply();
            lastDiagnostics.setVisibility(View.VISIBLE);
            AlertDialog.Builder reportDialog = new AlertDialog.Builder(this)
                    .setTitle("ArchMobile diagnostics")
                    .setMessage(report.length() > 16000
                            ? report.substring(0, 16000) + "\n… report truncated in this dialog …"
                            : report)
                    .setPositiveButton("Close", null)
                    .setNeutralButton("Copy report", (dialog, which) -> copyReport(report))
                    .setNegativeButton("Share", (dialog, which) -> shareReport(report));
            reportDialog.show();
            retry.setVisibility(View.VISIBLE);
            runtimeCenter.setVisibility(View.VISIBLE);
        } else if (task != null && (task.startsWith("maintenance-app-store-list-")
                || task.equals("maintenance-app-store-search")
                || task.equals("maintenance-app-store-installed"))) {
            setLoading(false);
            setStatus("Arch App Store results ready", "Select an application to inspect its package details.");
            runtimeCenter.setVisibility(View.VISIBLE);
            showArchAppStoreResults(nonEmpty(stdout, stderr, ""), task);
        } else if (task != null && task.startsWith("maintenance-")) {
            setLoading(false);
            boolean success = exitCode == 0;
            String output = nonEmpty(stdout, stderr, internalMessage.isEmpty()
                    ? "The command exited with code " + exitCode + "." : internalMessage);
            setStatus(success ? "All done" : "That did not work as expected",
                    success ? "The task finished. Here is the report." : "Have a look at the message below, then try again or run a health check.");
            runtimeCenter.setVisibility(View.VISIBLE);
            new AlertDialog.Builder(this).setTitle(success ? "Operation finished" : "Operation needs attention")
                    .setMessage(output.length() > 12000 ? output.substring(0, 12000) + "\n… output truncated …" : output)
                    .setPositiveButton("Close", null).show();
        }
    }

    private void showSavedDiagnostics() {
        android.content.SharedPreferences preferences =
                getSharedPreferences(PREFS, MODE_PRIVATE);
        String report = preferences.getString("last_diagnostics", "");
        if (report.trim().isEmpty()) {
            lastDiagnostics.setVisibility(View.GONE);
            Toast.makeText(this, "No saved diagnostics report is available.", Toast.LENGTH_SHORT).show();
            return;
        }
        long savedAt = preferences.getLong("last_diagnostics_time", 0L);
        String title = savedAt > 0
                ? "Saved diagnostics · " + android.text.format.DateFormat.getMediumDateFormat(this)
                        .format(new java.util.Date(savedAt)) + " "
                        + android.text.format.DateFormat.getTimeFormat(this).format(new java.util.Date(savedAt))
                : "Saved ArchMobile diagnostics";
        AlertDialog.Builder builder = new AlertDialog.Builder(this).setTitle(title)
                .setMessage(report.length() > 16000
                        ? report.substring(0, 16000) + "\n… report truncated in this dialog …"
                        : report)
                .setPositiveButton("Close", null)
                .setNeutralButton("Copy report", (dialog, which) -> copyReport(report))
                .setNegativeButton("Share", (dialog, which) -> shareReport(report));
        builder.show();
    }

    private void copyReport(String report) {
        android.content.ClipboardManager clipboard =
                (android.content.ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
        if (clipboard == null) {
            Toast.makeText(this, "Clipboard is unavailable.", Toast.LENGTH_LONG).show();
            return;
        }
        clipboard.setPrimaryClip(android.content.ClipData.newPlainText(
                "ArchMobile diagnostics", report));
        Toast.makeText(this, "Diagnostics copied to clipboard.", Toast.LENGTH_SHORT).show();
    }

    private void shareReport(String report) {
        Intent share = new Intent(Intent.ACTION_SEND);
        share.setType("text/plain");
        share.putExtra(Intent.EXTRA_SUBJECT, "ArchMobile diagnostics");
        share.putExtra(Intent.EXTRA_TEXT, report);
        try {
            startActivity(Intent.createChooser(share, "Share ArchMobile diagnostics"));
        } catch (Exception error) {
            Toast.makeText(this, "No app is available to share the report.", Toast.LENGTH_LONG).show();
        }
    }

    private static String nonEmpty(String first, String second, String fallback) {
        if (first != null && !first.trim().isEmpty()) return first;
        if (second != null && !second.trim().isEmpty()) return second;
        return fallback;
    }
}
