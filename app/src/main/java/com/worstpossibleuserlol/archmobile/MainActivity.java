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
import android.graphics.drawable.GradientDrawable;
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
import android.widget.ImageView;
import android.widget.ScrollView;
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

/** Arch Linux dashboard and Termux/PRoot runtime controller. */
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
    private static final int ROOTFS_STORAGE_PERMISSION_REQUEST = 4103;
    private static final String ROOTFS_ARCHIVE = "ArchLinuxARM-aarch64-latest.tar.gz";
    private static final String ROOTFS_SIGNATURE = ROOTFS_ARCHIVE + ".sig";
    private static final String ROOTFS_SIDECAR = ROOTFS_ARCHIVE + ".sha256";
    private static final String ROOTFS_RELATIVE_PATH = Environment.DIRECTORY_DOWNLOADS + "/ArchMobile/";
    private static final String ROOTFS_URL = "https://mirror.ufscar.br/archlinuxarm/os/" + ROOTFS_ARCHIVE;
    private static final String ROOTFS_SIGNATURE_URL = ROOTFS_URL + ".sig";
    private static final String ROOTFS_SIGNING_KEY = "68B3537F39A313B3E574D06777193F152BDBE6A6";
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
    private TextView stateBadge;
    private LottieAnimationView spinner;
    private Button downloadRootfsButton;
    private Button retry;
    private Button openTermux;
    private Button stopSession;
    private Button diagnostics;
    private Button runtimeCenter;
    private String token;
    private boolean sessionRequested;
    private volatile boolean rootfsDownloadRunning;
    private boolean pendingRootfsDownload;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        current = new WeakReference<>(this);
        getWindow().setStatusBarColor(Color.rgb(0, 0, 0));
        getWindow().setNavigationBarColor(Color.rgb(0, 0, 0));
        getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        makeDashboardScreen();
        refreshDashboardState();
    }

    @Override protected void onDestroy() {
        if (current.get() == this) current.clear();
        getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (spinner != null) spinner.cancelAnimation();
        super.onDestroy();
    }

    private void makeDashboardScreen() {
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setBackgroundColor(Color.rgb(0, 0, 0));

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(22), dp(16), dp(22), dp(32));
        scroll.addView(root, new ScrollView.LayoutParams(-1, -2));

        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);
        ImageView logo = new ImageView(this);
        logo.setImageResource(R.drawable.ic_archmobile_logo);
        logo.setScaleType(ImageView.ScaleType.FIT_CENTER);
        header.addView(logo, new LinearLayout.LayoutParams(dp(48), dp(48)));

        LinearLayout brand = new LinearLayout(this);
        brand.setOrientation(LinearLayout.VERTICAL);
        brand.setPadding(dp(12), 0, 0, 0);
        TextView title = makeText("ArchMobile", 21, 0xFFF5F5F7, true);
        TextView subtitle = makeText("ARCH LINUX ARM64 · ANDROID", 10, 0xFF8E8E93, true);
        subtitle.setLetterSpacing(0.08f);
        brand.addView(title);
        brand.addView(subtitle);
        header.addView(brand, new LinearLayout.LayoutParams(0, -2, 1));

        TextView settings = makeText("⚙", 25, 0xFFAEAEB2, false);
        settings.setGravity(Gravity.CENTER);
        settings.setBackground(roundDrawable(0xFF1C1C1E, 0xFF2C2C2E, dp(30)));
        settings.setOnClickListener(v -> showRuntimeCenter());
        header.addView(settings, new LinearLayout.LayoutParams(dp(46), dp(46)));
        root.addView(header);

        LinearLayout statusCard = new LinearLayout(this);
        statusCard.setOrientation(LinearLayout.VERTICAL);
        statusCard.setPadding(dp(18), dp(18), dp(18), dp(18));
        statusCard.setBackground(roundDrawable(0xFF111113, 0xFF2C2C2E, dp(22)));
        LinearLayout.LayoutParams statusParams = new LinearLayout.LayoutParams(-1, -2);
        statusParams.topMargin = dp(26);
        root.addView(statusCard, statusParams);

        LinearLayout statusTop = new LinearLayout(this);
        statusTop.setOrientation(LinearLayout.HORIZONTAL);
        statusTop.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout statusText = new LinearLayout(this);
        statusText.setOrientation(LinearLayout.VERTICAL);
        headline = makeText("Arch Linux ARM64", 18, 0xFFF5F5F7, true);
        detail = makeText("Your Linux environment is ready to set up.", 13, 0xFFAEAEB2, false);
        detail.setPadding(0, dp(5), 0, 0);
        statusText.addView(headline);
        statusText.addView(detail);
        statusTop.addView(statusText, new LinearLayout.LayoutParams(0, -2, 1));

        stateBadge = makeText("NOT INSTALLED", 10, Color.WHITE, true);
        stateBadge.setGravity(Gravity.CENTER);
        stateBadge.setPadding(dp(10), dp(7), dp(10), dp(7));
        stateBadge.setBackground(roundDrawable(0xFF25344A, 0xFF25344A, dp(18)));
        statusTop.addView(stateBadge);
        statusCard.addView(statusTop);

        spinner = new LottieAnimationView(this);
        spinner.setVisibility(View.GONE);
        spinner.setRepeatCount(LottieDrawable.INFINITE);
        spinner.setFailureListener(error -> runOnUiThread(() -> {
            if (!isFinishing() && !isDestroyed()) spinner.setVisibility(View.GONE);
        }));
        spinner.addLottieOnCompositionLoadedListener(composition -> runOnUiThread(() -> {
            if (!isFinishing() && !isDestroyed() && spinner.getVisibility() == View.VISIBLE) {
                spinner.playAnimation();
            }
        }));
        spinner.setAnimation(R.raw.archmobile_loading);
        LinearLayout.LayoutParams spinnerParams = new LinearLayout.LayoutParams(dp(30), dp(30));
        spinnerParams.topMargin = dp(12);
        statusCard.addView(spinner, spinnerParams);

        addSection(root, "SYSTEM");
        TextView systemHint = makeText("A lightweight Android app. Download the Arch Linux ARM64 system only when you need it.", 13, 0xFF8E8E93, false);
        systemHint.setPadding(dp(3), 0, dp(3), dp(10));
        root.addView(systemHint);
        downloadRootfsButton = new Button(this);
        stylePrimaryButton(downloadRootfsButton);
        downloadRootfsButton.setText("↓  Download Arch Linux ARM64");
        downloadRootfsButton.setOnClickListener(v -> downloadArchLinux());
        root.addView(downloadRootfsButton, matchWrap());

        addSection(root, "WORKSPACE");
        root.addView(makeActionCard("Launch desktop", "Start XFCE when configured, otherwise open the Arch terminal", "▣", 0xFF0A84FF, v -> beginLaunch()));
        root.addView(makeActionCard("Open Termux", "Switch to the Linux command session and host tools", ">_", 0xFF64D2FF, v -> openTermux()));
        root.addView(makeActionCard("Stop Linux session", "Safely stop the tracked Arch Linux process", "■", 0xFFFF453A, v -> stopLinux()));

        addSection(root, "APPLICATIONS");
        root.addView(makeActionCard("Arch App Store", "Browse ARM64 packages and manage installed software with Pacman", "▦", 0xFF30D158, v -> showArchAppStoreMenu()));
        root.addView(makeActionCard("File manager", "Open the Linux file manager inside your Arch environment", "▤", 0xFF64D2FF,
                v -> startInteractiveScript("86-open-file-manager.sh", "file-manager")));

        addSection(root, "SYSTEM TOOLS");
        root.addView(makeActionCard("Runtime Center", "Health, updates, backups, desktop settings, recovery and storage", "⚙", 0xFF0A84FF, v -> showRuntimeCenter()));
        root.addView(makeActionCard("Compatibility", "Optional x86_64 environment, QEMU and Box64 tools", "↔", 0xFFBF9AF7, v -> showCompatibilityMenu()));
        root.addView(makeActionCard("Runtime diagnostics", "Check Termux, storage, Linux files and active sessions", "⌁", 0xFFFF9F0A, v -> runDiagnostics()));

        TextView footer = makeText("ARCH LINUX ARM64  ·  USERSPACE ON ANDROID", 10, 0xFF636366, true);
        footer.setGravity(Gravity.CENTER);
        footer.setLetterSpacing(0.08f);
        LinearLayout.LayoutParams footerParams = new LinearLayout.LayoutParams(-1, -2);
        footerParams.topMargin = dp(26);
        root.addView(footer, footerParams);

        // Legacy action buttons remain attached for the existing status/result callbacks.
        // They are intentionally hidden; the visible dashboard cards above are the controls.
        LinearLayout hiddenControls = new LinearLayout(this);
        hiddenControls.setVisibility(View.GONE);
        retry = makeButton("Launch Arch Linux");
        retry.setOnClickListener(v -> beginLaunch());
        openTermux = makeButton("Open Termux");
        openTermux.setOnClickListener(v -> openTermux());
        stopSession = makeButton("Stop Arch Linux session");
        stopSession.setOnClickListener(v -> stopLinux());
        diagnostics = makeButton("Run runtime diagnostics");
        diagnostics.setOnClickListener(v -> runDiagnostics());
        runtimeCenter = makeButton("Runtime Center");
        runtimeCenter.setOnClickListener(v -> showRuntimeCenter());
        hiddenControls.addView(retry);
        hiddenControls.addView(openTermux);
        hiddenControls.addView(stopSession);
        hiddenControls.addView(diagnostics);
        hiddenControls.addView(runtimeCenter);
        root.addView(hiddenControls);

        setContentView(scroll);
    }

    private void refreshDashboardState() {
        boolean imported = getSharedPreferences(PREFS, MODE_PRIVATE)
                .getBoolean(ROOTFS_IMPORTED_KEY, false);
        if (imported) {
            setBadge("INSTALLED", 0xFF183B2B, 0xFF30D158);
            setStatus("Arch Linux ARM64 installed", "Your Arch userspace is managed through Termux and PRoot-Distro.");
            downloadRootfsButton.setVisibility(View.GONE);
        } else if (stagedRootfsExists()) {
            setBadge("DOWNLOADED", 0xFF183B2B, 0xFF30D158);
            setStatus("Arch Linux ARM64 downloaded", "Your system image is ready. Install it to create the Arch userspace.");
            downloadRootfsButton.setText("Install downloaded Arch Linux");
            downloadRootfsButton.setOnClickListener(v -> beginLaunch());
            downloadRootfsButton.setVisibility(View.VISIBLE);
        } else {
            setBadge("NOT INSTALLED", 0xFF25344A, 0xFF64D2FF);
            setStatus("Arch Linux ARM64", "Download the official system image here, then install it into your userspace.");
            downloadRootfsButton.setText("↓  Download Arch Linux ARM64");
            downloadRootfsButton.setOnClickListener(v -> downloadArchLinux());
            downloadRootfsButton.setVisibility(View.VISIBLE);
        }
    }

    private void addSection(LinearLayout parent, String label) {
        TextView section = makeText(label, 11, 0xFF8E8E93, true);
        section.setLetterSpacing(0.1f);
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-1, -2);
        params.topMargin = dp(23);
        params.bottomMargin = dp(10);
        parent.addView(section, params);
    }

    private TextView makeText(String value, int size, int color, boolean bold) {
        TextView text = new TextView(this);
        text.setText(value);
        text.setTextSize(size);
        text.setTextColor(color);
        if (bold) text.setTypeface(android.graphics.Typeface.DEFAULT, android.graphics.Typeface.BOLD);
        return text;
    }

    private GradientDrawable roundDrawable(int fill, int stroke, int radius) {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setColor(fill);
        drawable.setCornerRadius(radius);
        drawable.setStroke(dp(1), stroke);
        return drawable;
    }

    private LinearLayout makeActionCard(String title, String subtitle, String glyph,
                                        int accent, View.OnClickListener listener) {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.HORIZONTAL);
        card.setGravity(Gravity.CENTER_VERTICAL);
        card.setPadding(dp(14), dp(14), dp(14), dp(14));
        card.setBackground(roundDrawable(0xFF1C1C1E, 0xFF2C2C2E, dp(19)));
        card.setClickable(true);
        card.setFocusable(true);
        card.setOnClickListener(listener);

        TextView icon = makeText(glyph, 20, accent, true);
        icon.setGravity(Gravity.CENTER);
        icon.setBackground(roundDrawable(0xFF111113, 0xFF2C2C2E, dp(13)));
        card.addView(icon, new LinearLayout.LayoutParams(dp(44), dp(44)));

        LinearLayout textColumn = new LinearLayout(this);
        textColumn.setOrientation(LinearLayout.VERTICAL);
        textColumn.setPadding(dp(13), 0, dp(6), 0);
        textColumn.addView(makeText(title, 15, 0xFFF5F5F7, true));
        TextView description = makeText(subtitle, 12, 0xFFAEAEB2, false);
        description.setPadding(0, dp(4), 0, 0);
        textColumn.addView(description);
        card.addView(textColumn, new LinearLayout.LayoutParams(0, -2, 1));
        TextView arrow = makeText("›", 25, 0xFF636366, false);
        arrow.setGravity(Gravity.CENTER);
        card.addView(arrow, new LinearLayout.LayoutParams(dp(22), -2));

        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-1, -2);
        params.bottomMargin = dp(9);
        card.setLayoutParams(params);
        return card;
    }

    private LinearLayout.LayoutParams matchWrap() {
        return new LinearLayout.LayoutParams(-1, -2);
    }

    private void stylePrimaryButton(Button button) {
        button.setAllCaps(false);
        button.setTextSize(15);
        button.setTypeface(android.graphics.Typeface.DEFAULT, android.graphics.Typeface.BOLD);
        button.setTextColor(Color.WHITE);
        button.setPadding(dp(16), dp(12), dp(16), dp(12));
        button.setBackground(roundDrawable(0xFF0A84FF, 0xFF0A84FF, dp(16)));
        button.setMinHeight(dp(54));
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
        sessionRequested = false;
        setLoading(true);
        setStatus("Checking Android and Termux…",
                "Verifying the Termux command bridge and Arch Linux runtime.");
        if (!installed(TERMUX)) {
            showFailure("Termux is required",
                    "Install the official Termux app, open it once, then return to ArchMobile. Termux provides the host command environment; Android remains the host system.");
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
        if (Build.VERSION.SDK_INT < 29
                && checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{android.Manifest.permission.WRITE_EXTERNAL_STORAGE},
                    ROOTFS_STORAGE_PERMISSION_REQUEST);
            return;
        }
        token = UUID.randomUUID().toString().replace("-", "");
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(TOKEN_KEY, token).commit();
        boolean imported = getSharedPreferences(PREFS, MODE_PRIVATE)
                .getBoolean(ROOTFS_IMPORTED_KEY, false);
        if (!imported && !stagedRootfsExists()) {
            setLoading(false);
            setBadge("NOT INSTALLED", 0xFF25344A, 0xFF64D2FF);
            setStatus("Download Arch Linux first",
                    "The Android app is ready. Download the Arch Linux ARM64 filesystem below; it is kept outside the APK.");
            downloadRootfsButton.setVisibility(View.VISIBLE);
            return;
        }
        setStatus("Preparing Arch Linux…",
                "Verifying the downloaded system image and checking the existing container.");
        dispatchScript("79-prepare-archmobile.sh", "prepare", true);
    }

    private boolean stagedRootfsExists() {
        return downloadExists(ROOTFS_ARCHIVE)
                && downloadExists(ROOTFS_SIGNATURE)
                && downloadExists(ROOTFS_SIDECAR);
    }

    private void downloadArchLinux() {
        if (rootfsDownloadRunning) return;
        if (Build.VERSION.SDK_INT < 29
                && checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED) {
            pendingRootfsDownload = true;
            requestPermissions(new String[]{android.Manifest.permission.WRITE_EXTERNAL_STORAGE},
                    ROOTFS_STORAGE_PERMISSION_REQUEST);
            return;
        }
        rootfsDownloadRunning = true;
        downloadRootfsButton.setEnabled(false);
        setLoading(true);
        setBadge("DOWNLOADING", 0xFF25344A, 0xFF64D2FF);
        setStatus("Downloading Arch Linux ARM64…",
                "Fetching the official ARM64 base system and its detached signature.");
        new Thread(() -> {
            try {
                deleteDownload(ROOTFS_ARCHIVE);
                deleteDownload(ROOTFS_SIGNATURE);
                deleteDownload(ROOTFS_SIDECAR);
                String sha256 = downloadHttpsFile(ROOTFS_URL, ROOTFS_ARCHIVE, "application/gzip");
                downloadHttpsFile(ROOTFS_SIGNATURE_URL, ROOTFS_SIGNATURE, "application/pgp-signature");
                String sidecar = sha256 + "  " + ROOTFS_ARCHIVE + "\n";
                writeDownload(ROOTFS_SIDECAR, "text/plain",
                        new ByteArrayInputStream(sidecar.getBytes(java.nio.charset.StandardCharsets.UTF_8)),
                        null);
                if (!isStagedArchiveValid(sha256)) {
                    throw new IOException("The downloaded Arch Linux archive failed its local integrity check.");
                }
                runOnUiThread(() -> {
                    rootfsDownloadRunning = false;
                    downloadRootfsButton.setEnabled(true);
                    downloadRootfsButton.setText("Install downloaded Arch Linux");
                    downloadRootfsButton.setOnClickListener(v -> beginLaunch());
                    setLoading(false);
                    setBadge("DOWNLOADED", 0xFF183B2B, 0xFF30D158);
                    setStatus("Arch Linux ARM64 downloaded",
                            "The image is staged in Downloads/ArchMobile. Install it to create your Arch userspace.");
                    downloadRootfsButton.setVisibility(View.VISIBLE);
                });
            } catch (Exception error) {
                deleteDownload(ROOTFS_ARCHIVE);
                deleteDownload(ROOTFS_SIGNATURE);
                deleteDownload(ROOTFS_SIDECAR);
                runOnUiThread(() -> {
                    rootfsDownloadRunning = false;
                    downloadRootfsButton.setEnabled(true);
                    downloadRootfsButton.setText("↓  Download Arch Linux ARM64");
                    downloadRootfsButton.setOnClickListener(v -> downloadArchLinux());
                    setLoading(false);
                    setBadge("DOWNLOAD FAILED", 0xFF432321, 0xFFFF9F0A);
                    setStatus("Could not download Arch Linux",
                            message(error) + "\n\nCheck your connection and storage space, then retry.");
                    downloadRootfsButton.setVisibility(View.VISIBLE);
                });
            }
        }, "ArchMobile-rootfs-download").start();
    }

    private String downloadHttpsFile(String address, String displayName, String mimeType)
            throws Exception {
        java.net.URL url = new java.net.URL(address);
        if (!"https".equalsIgnoreCase(url.getProtocol())) {
            throw new IOException("Arch Linux downloads must use HTTPS.");
        }
        java.net.HttpURLConnection connection =
                (java.net.HttpURLConnection) url.openConnection();
        connection.setInstanceFollowRedirects(true);
        connection.setConnectTimeout(20000);
        connection.setReadTimeout(90000);
        connection.setRequestProperty("User-Agent", "ArchMobile/2.0");
        connection.setRequestProperty("Accept-Encoding", "identity");
        try {
            int response = connection.getResponseCode();
            if (response < 200 || response >= 300) {
                throw new IOException("Download server returned HTTP " + response + ".");
            }
            if (!"https".equalsIgnoreCase(connection.getURL().getProtocol())) {
                throw new IOException("The download server attempted to downgrade the connection from HTTPS.");
            }
            try (InputStream input = connection.getInputStream()) {
                return writeDownload(displayName, mimeType, input, null);
            }
        } finally {
            connection.disconnect();
        }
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
                while ((count = input.read(buffer)) != -1) digest.update(buffer, 0, count);
            }
        } else {
            File file = new File(new File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "ArchMobile"), ROOTFS_ARCHIVE);
            if (!file.isFile() || !file.canRead()) return false;
            try (InputStream input = new java.io.FileInputStream(file)) {
                byte[] buffer = new byte[1024 * 1024];
                int count;
                while ((count = input.read(buffer)) != -1) digest.update(buffer, 0, count);
            }
        }
        return expectedSha256.equals(toHex(digest.digest()));
    }

    private Uri findDownload(String displayName) {
        if (Build.VERSION.SDK_INT < 29) return null;
        String selection = MediaStore.MediaColumns.DISPLAY_NAME + "=? AND "
                + MediaStore.MediaColumns.RELATIVE_PATH + "=?";
        try (Cursor cursor = getContentResolver().query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                new String[]{MediaStore.MediaColumns._ID},
                selection, new String[]{displayName, ROOTFS_RELATIVE_PATH}, null)) {
            if (cursor != null && cursor.moveToFirst()) {
                long id = cursor.getLong(0);
                return ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id);
            }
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
            Uri existing = findDownload(displayName);
            if (existing != null) {
                try { getContentResolver().delete(existing, null, null); }
                catch (Exception ignored) { }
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
        if (uri == null) throw new IOException("Android could not create the Arch Linux download in Downloads.");
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        long copied = 0;
        try (InputStream source = input;
             OutputStream output = getContentResolver().openOutputStream(uri, "w")) {
            if (output == null) throw new IOException("Android could not open the staged rootfs file.");
            byte[] buffer = new byte[1024 * 1024];
            int count;
            while ((count = source.read(buffer)) != -1) {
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
            throw new IOException("Android could not finish publishing the Arch Linux download.");
        }
        return actual;
    }

    private void updateRootfsProgress(long copiedBytes) {
        if (copiedBytes == 0 || copiedBytes % (64L * 1024 * 1024) >= 1024 * 1024) return;
        final long megabytes = copiedBytes / (1024 * 1024);
        runOnUiThread(() -> setStatus("Downloading Arch Linux ARM64…",
                "Downloaded " + megabytes + " MiB to Downloads/ArchMobile."));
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
        if (request == ROOTFS_STORAGE_PERMISSION_REQUEST) {
            boolean wasDownload = pendingRootfsDownload;
            pendingRootfsDownload = false;
            if (results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
                if (wasDownload) downloadArchLinux(); else beginLaunch();
            } else {
                showFailure("Shared storage permission is required",
                        "ArchMobile must stage its bundled Linux archive in Downloads so Termux can import it. Grant storage access, then retry.");
            }
            return;
        }
        if (request != PERMISSION_REQUEST) return;
        if (results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
            beginLaunch();
        } else {
            showFailure("Termux permission is required",
                    "Allow “Run commands in Termux environment” in Android Settings → Apps → ArchMobile → Permissions, then tap Retry.");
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
        try {
            if (action != null && !action.matches("[a-z0-9-]+")) throw new IOException("Invalid runtime action.");
            if (storeValue != null && !storeValue.matches("[A-Za-z0-9@._+ -]{1,80}")) {
                throw new IOException("Invalid App Store search or package value.");
            }
            String encoded = android.util.Base64.encodeToString(readAsset(asset), android.util.Base64.NO_WRAP);
            String command = "ARCHMOBILE_STATUS_TOKEN='" + token + "'; export ARCHMOBILE_STATUS_TOKEN; ";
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
                    background ? "Runs an ArchMobile maintenance operation." : "Starts an interactive Arch Linux session.");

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

    private void showRuntimeCenter() {
        String[] sections = {"Runtime health & updates", "Backup & storage", "Desktop & sharing",
                "Compatibility", "Performance", "Install terminal tools", "Recovery & repair",
                "Workspace checkpoints", "Project Vault", "Arch App Store"};
        new AlertDialog.Builder(this).setTitle("ArchMobile Runtime Center")
                .setItems(sections, (dialog, which) -> {
                    switch (which) {
                        case 0: showHealthMenu(); break;
                        case 1: showStorageMenu(); break;
                        case 2: showDesktopMenu(); break;
                        case 3: showCompatibilityMenu(); break;
                        case 4: runMaintenance("94-performance-center.sh", "report", false, "performance-report"); break;
                        case 5: runMaintenance("85-install-linux-tools.sh", null, true, "linux-tools"); break;
                        case 6: showRecoveryMenu(); break;
                        case 7: showWorkspaceMenu(); break;
                        case 8: showProjectVaultMenu(); break;
                        case 9: showArchAppStoreMenu(); break;
                    }
                }).setNegativeButton("Close", null).show();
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
        token = UUID.randomUUID().toString().replace("-", "");
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(TOKEN_KEY, token).commit();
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
        String[] labels = new String[entries.size()];
        for (int i = 0; i < entries.size(); i++) {
            AppStoreEntry entry = entries.get(i);
            String state = entry.state.replace('-', ' ');
            labels[i] = entry.name + "  ·  " + state
                    + (entry.version.isEmpty() ? "" : "  ·  " + entry.version);
        }
        new AlertDialog.Builder(this).setTitle(title)
                .setItems(labels, (dialog, which) -> showArchAppStoreDetails(entries.get(which)))
                .setNegativeButton("Back", (dialog, which) -> showArchAppStoreMenu()).show();
    }

    private void showArchAppStoreDetails(AppStoreEntry entry) {
        String state = entry.state.replace('-', ' ');
        String message = "Package: " + entry.packageName
                + "\nCategory: " + entry.category
                + "\nStatus: " + state
                + (entry.version.isEmpty() ? "" : "\nVersion: " + entry.version)
                + "\n\n" + entry.description
                + "\\n\\nPackages are checked against the guest's configured ARM64 repositories. "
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
                "Project Vault status"};
        new AlertDialog.Builder(this).setTitle("Project Vault")
                .setItems(items, (dialog, which) -> {
                    switch (which) {
                        case 0:
                            runProjectVaultAction("install", "install", false);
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
                                    .setMessage("Project Vault first creates a snapshot, then saves every 30 minutes while ArchMobile is running. If Android stops Termux, automatic snapshots resume the next time ArchMobile launches. This is a local backup on the same device, not protection against device loss.")
                                    .setNegativeButton("Cancel", null)
                                    .setPositiveButton("Enable", (d, w) ->
                                            runProjectVaultAction("auto-on", "auto-enable", false))
                                    .show();
                            break;
                        case 9:
                            runProjectVaultAction("auto-off", "auto-disable", false);
                            break;
                        case 10:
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
                                        runMaintenance("97-workspace-checkpoints.sh", "install", true, "workspace-install", true))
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
                                        runMaintenance("96-runtime-recovery.sh", "repair-first-boot", false, "recovery-first-boot"))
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
                    runMaintenance("91-runtime-center.sh", actions[which], false, "runtime-" + actions[which]);
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showStorageMenu() {
        String[] items = {"Create full Linux backup", "Restore latest backup (replaces rootfs)",
                "Export latest backup to Android Downloads", "Prepare shared Android folder"};
        new AlertDialog.Builder(this).setTitle("Backup & storage")
                .setItems(items, (dialog, which) -> {
                    if (which == 0) {
                        runMaintenance("91-runtime-center.sh", "backup", false, "backup");
                    } else if (which == 1) {
                        new AlertDialog.Builder(this).setTitle("Replace Arch Linux rootfs?")
                                .setMessage("Restore replaces the current ArchMobile filesystem with the latest backup. A safety backup is made first, but keep another copy too.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Restore", (d, w) ->
                                        runMaintenance("91-runtime-center.sh", "restore", false, "restore"))
                                .show();
                    } else if (which == 2) {
                        runMaintenance("91-runtime-center.sh", "export", false, "export-backup");
                    } else {
                        runMaintenance("92-desktop-center.sh", "share", false, "share-folder");
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void showDesktopMenu() {
        String[] items = {"Install XFCE + Termux:X11 packages", "Display scaling: 96 DPI",
                "Display scaling: 120 DPI", "Display scaling: 144 DPI", "Keyboard settings",
                "Mouse settings", "Display settings", "Open Thunar file manager",
                "Prepare shared Android folder", "Install clipboard helpers"};
        new AlertDialog.Builder(this).setTitle("Desktop & sharing")
                .setItems(items, (dialog, which) -> {
                    String[] actions = {"install", "dpi-96", "dpi-120", "dpi-144", "keyboard",
                            "mouse", "display", "file-manager", "share", "clipboard"};
                    runMaintenance("92-desktop-center.sh", actions[which], false, "desktop-" + actions[which]);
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
                            runMaintenance("81-install-x86_64-arch.sh", null, false, "install-qemu-x86_64");
                            break;
                        case 2:
                            startInteractiveScript("82-open-x86_64-arch.sh", "x86_64-session");
                            break;
                        case 3:
                            runMaintenance("90-build-box64.sh", null, true, "build-box64", true);
                            break;
                        case 4:
                            runMaintenance("95-install-app-profiles.sh", null, true, "install-app-profiles", true);
                            break;
                    }
                }).setNegativeButton("Back", (d, w) -> showRuntimeCenter()).show();
    }

    private void runMaintenance(String asset, String action, boolean guest, String task) {
        runMaintenance(asset, action, true, task, guest);
    }

    private void runMaintenance(String asset, String action, boolean background, String task, boolean guest) {
        token = UUID.randomUUID().toString().replace("-", "");
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(TOKEN_KEY, token).commit();
        setLoading(true);
        setStatus("Running " + task.replace('-', ' ') + "…",
                "ArchMobile is working through Termux. Do not close Termux during this operation.");
        dispatchScript(asset, "maintenance-" + task, background, guest, action);
    }

    private void startInteractiveScript(String asset, String task) {
        token = UUID.randomUUID().toString().replace("-", "");
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(TOKEN_KEY, token).commit();
        setLoading(true);
        setStatus("Opening " + task.replace('-', ' ') + "…", "Starting the optional Linux environment.");
        dispatchScript(asset, task, false, false, null);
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
        if (loading && spinner.getComposition() != null) spinner.playAnimation();
        if (!loading) spinner.cancelAnimation();
        if (loading) headline.setTextColor(Color.rgb(128, 203, 196));
        retry.setVisibility(View.GONE);
    }

    private void setStatus(String title, String description) {
        headline.setText(title);
        detail.setText(description);
        if (stateBadge != null && title.toLowerCase(java.util.Locale.ROOT).contains("running")) {
            setBadge("RUNNING", 0xFF183B2B, 0xFF30D158);
        } else if (stateBadge != null && title.toLowerCase(java.util.Locale.ROOT).contains("stopped")) {
            setBadge("STOPPED", 0xFF25344A, 0xFF64D2FF);
        }
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString("last_message", title).apply();
    }

    private void setBadge(String label, int background, int foreground) {
        if (stateBadge == null) return;
        stateBadge.setText(label);
        stateBadge.setTextColor(foreground);
        stateBadge.setBackground(roundDrawable(background, background, dp(18)));
    }

    private void hideActions() {
        retry.setVisibility(View.GONE);
        openTermux.setVisibility(View.GONE);
        stopSession.setVisibility(View.GONE);
        diagnostics.setVisibility(View.GONE);
        runtimeCenter.setVisibility(View.GONE);
    }

    private void showFailure(String title, String description) {
        setLoading(false);
        headline.setText(title);
        headline.setTextColor(Color.rgb(255, 183, 77));
        detail.setText(description);
        retry.setVisibility(View.VISIBLE);
        openTermux.setVisibility(View.VISIBLE);
        diagnostics.setVisibility(View.VISIBLE);
        runtimeCenter.setVisibility(View.VISIBLE);
        stopSession.setVisibility(View.GONE);
        if (downloadRootfsButton != null && !getSharedPreferences(PREFS, MODE_PRIVATE).getBoolean(ROOTFS_IMPORTED_KEY, false)) downloadRootfsButton.setVisibility(View.VISIBLE);
        setBadge("NEEDS ATTENTION", 0xFF432321, 0xFFFF9F0A);
    }

    private void showRunning() {
        setLoading(false);
        headline.setTextColor(Color.rgb(128, 203, 196));
        setStatus("Arch Linux is running", "Your Linux session is open in Termux. Switch to Termux to use your terminal or desktop.");
        setBadge("RUNNING", 0xFF183B2B, 0xFF30D158);
        downloadRootfsButton.setVisibility(View.GONE);
        openTermux.setVisibility(View.VISIBLE);
        stopSession.setVisibility(View.VISIBLE);
        diagnostics.setVisibility(View.VISIBLE);
        runtimeCenter.setVisibility(View.VISIBLE);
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
                setStatus("An Arch Linux session is already active", "Duplicate launch blocked. Open Termux to return to your running Linux environment.");
                openTermux.setVisibility(View.VISIBLE);
                diagnostics.setVisibility(View.VISIBLE);
                runtimeCenter.setVisibility(View.VISIBLE);
            } else {
                String preparationOutput = nonEmpty(stderr, stdout,
                        "The runtime exited with code " + exitCode + ". Run diagnostics.");
                if (preparationOutput.contains("downloaded Arch Linux image is missing")) {
                    getSharedPreferences(PREFS, MODE_PRIVATE).edit()
                            .putBoolean(ROOTFS_IMPORTED_KEY, false).apply();
                }
                showFailure("Arch Linux preparation failed", preparationOutput);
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
            detail.setText("Diagnostic output is shown below.");
            new AlertDialog.Builder(this).setTitle("ArchMobile diagnostics")
                    .setMessage(nonEmpty(stdout, stderr, "No diagnostic output was returned."))
                    .setPositiveButton("Close", null).show();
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
            setStatus(success ? "ArchMobile operation completed" : "ArchMobile operation failed",
                    success ? "Review the operation report below." : "Review the error report below, then retry or run diagnostics.");
            runtimeCenter.setVisibility(View.VISIBLE);
            new AlertDialog.Builder(this).setTitle(task.substring("maintenance-".length()).replace('-', ' ')
                    + (success ? " — completed" : " — failed"))
                    .setMessage(output.length() > 12000 ? output.substring(0, 12000) + "\n… output truncated …" : output)
                    .setPositiveButton("Close", null).show();
        }
    }

    private static String nonEmpty(String first, String second, String fallback) {
        if (first != null && !first.trim().isEmpty()) return first;
        if (second != null && !second.trim().isEmpty()) return second;
        return fallback;
    }
}
