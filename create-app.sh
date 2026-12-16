#!/bin/bash
# Creates the To-Do Reminder Android app's code. GitHub runs this for you.
set -e
mkdir -p app app/src/main app/src/main/java/com/my/todoreminder app/src/main/res/drawable
cat > settings.gradle << 'EOF_FILE'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "TodoReminder"
include ':app'
EOF_FILE
cat > build.gradle << 'EOF_FILE'
plugins { id 'com.android.application' version '8.5.2' apply false }
EOF_FILE
cat > gradle.properties << 'EOF_FILE'
org.gradle.jvmargs=-Xmx2g
EOF_FILE
cat > app/build.gradle << 'EOF_FILE'
plugins { id 'com.android.application' }
android {
    namespace 'com.my.todoreminder'
    compileSdk 34
    defaultConfig {
        applicationId 'com.my.todoreminder'
        minSdk 24
        targetSdk 34
        versionCode 1
        versionName '1.0'
    }
    compileOptions {
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }
}
EOF_FILE
cat > app/src/main/AndroidManifest.xml << 'EOF_FILE'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32" />
    <uses-permission android:name="android.permission.USE_EXACT_ALARM" />
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <application
        android:label="To-Do Reminder"
        android:icon="@drawable/ic_launcher"
        android:allowBackup="true"
        android:theme="@android:style/Theme.Material.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true" android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <receiver android:name=".AlarmReceiver" android:exported="false" />
        <receiver android:name=".BootReceiver" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            </intent-filter>
        </receiver>
    </application>
</manifest>
EOF_FILE
cat > app/src/main/res/drawable/ic_launcher.xml << 'EOF_FILE'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#6366F1" android:pathData="M4,54a50,50 0 1,0 100,0a50,50 0 1,0 -100,0z" />
    <path android:strokeColor="#FFFFFF" android:strokeWidth="10" android:strokeLineCap="round"
        android:strokeLineJoin="round" android:fillColor="#00000000" android:pathData="M32,56L47,71L78,38" />
</vector>
EOF_FILE
cat > app/src/main/java/com/my/todoreminder/AlarmReceiver.java << 'EOF_FILE'
package com.my.todoreminder;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.graphics.drawable.Icon;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.os.Build;

import java.util.List;

/** Runs when an alarm goes off and shows the notification on the screen. */
public class AlarmReceiver extends BroadcastReceiver {

    static final String CHANNEL = "todo_reminders_v1";

    @Override
    public void onReceive(Context c, Intent intent) {
        String action = intent.getAction();
        long id = intent.getLongExtra("id", -1);
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);

        if ("TEST".equals(action)) {
            TaskStore.Task t = new TaskStore.Task();
            t.id = -1;
            t.text = "Test reminder works!";
            t.when = System.currentTimeMillis() + 5 * 60000L;
            t.before = 5;
            show(c, t);
            return;
        }
        if ("DONE".equals(action)) {
            List<TaskStore.Task> list = TaskStore.load(c);
            for (TaskStore.Task t : list) if (t.id == id) t.done = true;
            TaskStore.save(c, list);
            nm.cancel(TaskStore.code(id));
            return;
        }
        if ("SNOOZE".equals(action)) {
            nm.cancel(TaskStore.code(id));
            TaskStore.Task t = TaskStore.find(c, id);
            if (t != null) TaskStore.scheduleAt(c, t, System.currentTimeMillis() + 5 * 60000L);
            return;
        }
        TaskStore.Task t = TaskStore.find(c, id);
        if (t == null || t.done) return;
        show(c, t);
    }

    static void createChannel(Context c) {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        NotificationChannel ch = new NotificationChannel(CHANNEL, "To-do reminders",
                NotificationManager.IMPORTANCE_HIGH);
        ch.setDescription("Pops up before your tasks");
        ch.enableVibration(true);
        ch.setVibrationPattern(new long[]{0, 600, 250, 600, 250, 600});
        ch.enableLights(true);
        ch.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        AudioAttributes aa = new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
        ch.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION), aa);
        nm.createNotificationChannel(ch);
    }

    static void show(Context c, TaskStore.Task t) {
        createChannel(c);
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);

        Notification.Builder b = Build.VERSION.SDK_INT >= 26
                ? new Notification.Builder(c, CHANNEL)
                : new Notification.Builder(c);

        long mins = Math.max(0, Math.round((t.when - System.currentTimeMillis()) / 60000.0));
        String body = (mins > 0 ? "Starts in " + mins + " min" : "Starts now")
                + " (at " + TaskStore.timeText(c, t.when) + ")";

        PendingIntent open = PendingIntent.getActivity(c, 0, new Intent(c, MainActivity.class),
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);

        b.setSmallIcon(android.R.drawable.ic_popup_reminder)
                .setContentTitle("⏰ " + t.text)
                .setContentText(body)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
                .setShowWhen(true)
                .setContentIntent(open);

        if (Build.VERSION.SDK_INT < 26) {
            b.setPriority(Notification.PRIORITY_MAX);
            b.setDefaults(Notification.DEFAULT_ALL);
        }

        if (t.id > 0) {
            Intent done = new Intent(c, AlarmReceiver.class).setAction("DONE").putExtra("id", t.id);
            Intent snooze = new Intent(c, AlarmReceiver.class).setAction("SNOOZE").putExtra("id", t.id);
            int flags = PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
            b.addAction(new Notification.Action.Builder(
                    Icon.createWithResource(c, android.R.drawable.checkbox_on_background), "Done ✓",
                    PendingIntent.getBroadcast(c, TaskStore.code(t.id), done, flags)).build());
            b.addAction(new Notification.Action.Builder(
                    Icon.createWithResource(c, android.R.drawable.ic_lock_idle_alarm), "Snooze 5 min",
                    PendingIntent.getBroadcast(c, TaskStore.code(t.id), snooze, flags)).build());
        }

        try {
            nm.notify(TaskStore.code(t.id), b.build());
        } catch (SecurityException ignored) { }
    }
}
EOF_FILE
cat > app/src/main/java/com/my/todoreminder/BootReceiver.java << 'EOF_FILE'
package com.my.todoreminder;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Phones forget alarms when restarted, so set them again after a restart. */
public class BootReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context c, Intent intent) {
        TaskStore.rescheduleAll(c);
    }
}
EOF_FILE
cat > app/src/main/java/com/my/todoreminder/MainActivity.java << 'EOF_FILE'
package com.my.todoreminder;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.app.TimePickerDialog;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.text.InputType;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.List;
import java.util.Locale;

public class MainActivity extends Activity {

    private static final int BG = Color.parseColor("#0F0D2E");
    private static final int CARD = Color.parseColor("#1E1B4B");
    private static final int MUTED = Color.parseColor("#A5A3D6");
    private static final int[] BEFORE = {5, 10, 15, 2, 0};
    private static final String[] BEFORE_LABELS =
            {"5 min before", "10 min before", "15 min before", "2 min before", "At the time"};

    private EditText input;
    private Button timeBtn;
    private Spinner beforeSpin;
    private LinearLayout listBox;
    private TextView countText;
    private int pickH = -1, pickM = -1;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().setStatusBarColor(BG);
        buildUi();
        AlarmReceiver.createChannel(this);
        askNotificationPermission();
    }

    @Override
    protected void onResume() {
        super.onResume();
        TaskStore.rescheduleAll(this);
        render();
    }

    // ---------- UI ----------
    private int dp(int v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    private GradientDrawable rounded(int color, int radiusDp) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(radiusDp));
        return g;
    }

    private TextView text(String s, int sp, boolean bold, int color) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(sp);
        t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.DEFAULT_BOLD);
        return t;
    }

    private TextView label(String s) {
        TextView t = text(s, 13, false, MUTED);
        t.setPadding(0, dp(12), 0, dp(4));
        return t;
    }

    private Button button(String s, String color) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setTextSize(16);
        b.setTextColor(Color.WHITE);
        b.setBackground(rounded(Color.parseColor(color), 12));
        b.setPadding(dp(12), dp(12), dp(12), dp(12));
        return b;
    }

    private LinearLayout.LayoutParams lp(int w, int topDp) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(w, ViewGroup.LayoutParams.WRAP_CONTENT);
        p.topMargin = dp(topDp);
        return p;
    }

    private void buildUi() {
        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(BG);
        scroll.setFillViewport(true);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(16), dp(20), dp(16), dp(28));
        scroll.addView(root);

        root.addView(text("📝 My To-Do Reminder", 24, true, Color.WHITE));
        root.addView(text(new SimpleDateFormat("EEEE, d MMMM", Locale.getDefault()).format(new Date()),
                14, false, MUTED));

        // input card
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(rounded(CARD, 16));
        card.setPadding(dp(14), dp(4), dp(14), dp(14));

        card.addView(label("What do you need to do?"));
        input = new EditText(this);
        input.setHint("e.g. Gym, Call mom, Study");
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        input.setSingleLine(true);
        input.setTextColor(Color.WHITE);
        input.setHintTextColor(MUTED);
        card.addView(input);

        card.addView(label("Time"));
        timeBtn = button("🕒 Pick time", "#312E81");
        timeBtn.setOnClickListener(v -> pickTime());
        card.addView(timeBtn, lp(ViewGroup.LayoutParams.MATCH_PARENT, 0));

        card.addView(label("Remind me"));
        beforeSpin = new Spinner(this);
        beforeSpin.setAdapter(new ArrayAdapter<>(this,
                android.R.layout.simple_spinner_dropdown_item, BEFORE_LABELS));
        card.addView(beforeSpin);

        Button add = button("+ Add task", "#6366F1");
        add.setOnClickListener(v -> addTask());
        card.addView(add, lp(ViewGroup.LayoutParams.MATCH_PARENT, 14));

        root.addView(card, lp(ViewGroup.LayoutParams.MATCH_PARENT, 16));

        // list header
        LinearLayout head = new LinearLayout(this);
        head.setGravity(Gravity.CENTER_VERTICAL);
        TextView h = text("Your list", 18, true, Color.WHITE);
        head.addView(h, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        countText = text("", 13, false, MUTED);
        head.addView(countText);
        root.addView(head, lp(ViewGroup.LayoutParams.MATCH_PARENT, 22));

        listBox = new LinearLayout(this);
        listBox.setOrientation(LinearLayout.VERTICAL);
        root.addView(listBox, lp(ViewGroup.LayoutParams.MATCH_PARENT, 8));

        // bottom buttons
        LinearLayout bottom = new LinearLayout(this);
        Button test = button("🔔 Test (10 sec)", "#312E81");
        test.setTextSize(14);
        test.setOnClickListener(v -> testReminder());
        Button fix = button("⚙️ Fix alerts", "#312E81");
        fix.setTextSize(14);
        fix.setOnClickListener(v -> fixAlerts());
        LinearLayout.LayoutParams half = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        half.rightMargin = dp(5);
        LinearLayout.LayoutParams half2 = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        half2.leftMargin = dp(5);
        bottom.addView(test, half);
        bottom.addView(fix, half2);
        root.addView(bottom, lp(ViewGroup.LayoutParams.MATCH_PARENT, 18));

        setContentView(scroll);
    }

    private void render() {
        listBox.removeAllViews();
        List<TaskStore.Task> list = TaskStore.load(this);
        long endToday = TaskStore.startOfToday() + 24L * 60 * 60 * 1000;
        long now = System.currentTimeMillis();
        int left = 0;

        for (TaskStore.Task t : list) {
            if (!t.done) left++;

            LinearLayout row = new LinearLayout(this);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setBackground(rounded(CARD, 14));
            row.setPadding(dp(6), dp(8), dp(4), dp(8));

            CheckBox cb = new CheckBox(this);
            cb.setChecked(t.done);
            final long id = t.id;
            cb.setOnCheckedChangeListener((b, checked) -> {
                List<TaskStore.Task> l = TaskStore.load(this);
                for (TaskStore.Task x : l) {
                    if (x.id == id) {
                        x.done = checked;
                        if (checked) TaskStore.cancel(this, x); else TaskStore.schedule(this, x);
                    }
                }
                TaskStore.save(this, l);
                listBox.post(this::render);
            });
            row.addView(cb);

            LinearLayout info = new LinearLayout(this);
            info.setOrientation(LinearLayout.VERTICAL);
            TextView tt = text(t.text, 17, false, Color.WHITE);
            String day = t.when >= endToday ? "Tomorrow " : "";
            String status;
            if (t.done) status = "Done";
            else if (t.when < now) status = "Time passed";
            else status = t.before == 0 ? "🔔 at the time" : "🔔 " + t.before + " min before";
            TextView meta = text(day + TaskStore.timeText(this, t.when) + "  ·  " + status, 13, false, MUTED);
            if (t.done) {
                tt.setPaintFlags(tt.getPaintFlags() | Paint.STRIKE_THRU_TEXT_FLAG);
                row.setAlpha(0.55f);
            } else if (t.when < now) {
                meta.setTextColor(Color.parseColor("#F87171"));
            }
            info.addView(tt);
            info.addView(meta);
            row.addView(info, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));

            TextView del = text("✕", 20, false, Color.parseColor("#F87171"));
            del.setPadding(dp(14), dp(8), dp(12), dp(8));
            del.setOnClickListener(v -> {
                List<TaskStore.Task> l = TaskStore.load(this);
                for (int i = l.size() - 1; i >= 0; i--) {
                    if (l.get(i).id == id) {
                        TaskStore.cancel(this, l.get(i));
                        l.remove(i);
                    }
                }
                TaskStore.save(this, l);
                render();
            });
            row.addView(del);

            listBox.addView(row, lp(ViewGroup.LayoutParams.MATCH_PARENT, 8));
        }

        if (list.isEmpty()) {
            TextView empty = text("No tasks yet.\nAdd your first one above 👆", 15, false, MUTED);
            empty.setGravity(Gravity.CENTER);
            empty.setPadding(0, dp(28), 0, dp(28));
            listBox.addView(empty);
            countText.setText("");
        } else {
            countText.setText(left + " of " + list.size() + " left");
        }
    }

    // ---------- actions ----------
    private long timeToday(int h, int m) {
        Calendar c = Calendar.getInstance();
        c.set(Calendar.HOUR_OF_DAY, h);
        c.set(Calendar.MINUTE, m);
        c.set(Calendar.SECOND, 0);
        c.set(Calendar.MILLISECOND, 0);
        return c.getTimeInMillis();
    }

    private void pickTime() {
        Calendar now = Calendar.getInstance();
        int h = pickH >= 0 ? pickH : now.get(Calendar.HOUR_OF_DAY);
        int m = pickM >= 0 ? pickM : now.get(Calendar.MINUTE);
        new TimePickerDialog(this, (tp, hh, mm) -> {
            pickH = hh;
            pickM = mm;
            timeBtn.setText("🕒 " + TaskStore.timeText(this, timeToday(hh, mm)));
        }, h, m, android.text.format.DateFormat.is24HourFormat(this)).show();
    }

    private void addTask() {
        String txt = input.getText().toString().trim();
        if (txt.isEmpty()) {
            input.setError("Type a task first");
            return;
        }
        if (pickH < 0) {
            toast("Pick a time first");
            return;
        }
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(timeToday(pickH, pickM));
        boolean tomorrow = false;
        if (c.getTimeInMillis() <= System.currentTimeMillis()) {
            c.add(Calendar.DAY_OF_MONTH, 1);
            tomorrow = true;
        }

        TaskStore.Task t = new TaskStore.Task();
        t.id = System.currentTimeMillis();
        t.text = txt;
        t.when = c.getTimeInMillis();
        t.before = BEFORE[beforeSpin.getSelectedItemPosition()];

        List<TaskStore.Task> list = TaskStore.load(this);
        list.add(t);
        TaskStore.save(this, list);
        TaskStore.schedule(this, t);

        input.setText("");
        pickH = -1;
        pickM = -1;
        timeBtn.setText("🕒 Pick time");
        toast(tomorrow ? "That time has passed today, so it's set for tomorrow" : "Added! Reminder is set ✓");
        render();
    }

    private void testReminder() {
        Intent i = new Intent(this, AlarmReceiver.class).setAction("TEST");
        PendingIntent pi = PendingIntent.getBroadcast(this, 999, i,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        TaskStore.setAlarm(this, System.currentTimeMillis() + 10000, pi);
        toast("Test reminder in 10 seconds. Lock your phone now!");
    }

    private void fixAlerts() {
        String[] items = {
                "1. Turn on notifications",
                "2. Battery: set to \"No restrictions\"",
                "3. Allow alarms & reminders"
        };
        new AlertDialog.Builder(this)
                .setTitle("If reminders don't show up")
                .setItems(items, (d, which) -> {
                    try {
                        Intent i;
                        if (which == 0 && Build.VERSION.SDK_INT >= 26) {
                            i = new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName());
                        } else if (which == 2 && Build.VERSION.SDK_INT >= 31) {
                            i = new Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                    Uri.parse("package:" + getPackageName()));
                        } else {
                            i = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:" + getPackageName()));
                        }
                        startActivity(i);
                    } catch (Exception e) {
                        startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:" + getPackageName())));
                    }
                })
                .show();
    }

    private void askNotificationPermission() {
        if (Build.VERSION.SDK_INT >= 33
                && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 1);
        }
    }

    private void toast(String s) {
        Toast.makeText(this, s, Toast.LENGTH_LONG).show();
    }
}
EOF_FILE
cat > app/src/main/java/com/my/todoreminder/TaskStore.java << 'EOF_FILE'
package com.my.todoreminder;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.os.Build;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.Date;
import java.util.Iterator;
import java.util.List;

/** Saves tasks on the phone and sets the system alarms for reminders. */
public class TaskStore {

    public static class Task {
        public long id;
        public String text;
        public long when;     // task time (millis)
        public int before;    // minutes before to remind
        public boolean done;
    }

    private static final String PREFS = "todo";
    private static final String KEY = "tasks";

    public static List<Task> load(Context c) {
        List<Task> list = new ArrayList<>();
        try {
            String raw = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]");
            JSONArray a = new JSONArray(raw);
            for (int i = 0; i < a.length(); i++) {
                JSONObject o = a.getJSONObject(i);
                Task t = new Task();
                t.id = o.getLong("id");
                t.text = o.getString("text");
                t.when = o.getLong("when");
                t.before = o.optInt("before", 5);
                t.done = o.optBoolean("done", false);
                list.add(t);
            }
        } catch (Exception ignored) { }
        Collections.sort(list, (x, y) -> Long.compare(x.when, y.when));
        return list;
    }

    public static void save(Context c, List<Task> list) {
        JSONArray a = new JSONArray();
        try {
            for (Task t : list) {
                JSONObject o = new JSONObject();
                o.put("id", t.id);
                o.put("text", t.text);
                o.put("when", t.when);
                o.put("before", t.before);
                o.put("done", t.done);
                a.put(o);
            }
        } catch (Exception ignored) { }
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, a.toString()).apply();
    }

    public static Task find(Context c, long id) {
        for (Task t : load(c)) if (t.id == id) return t;
        return null;
    }

    public static long startOfToday() {
        Calendar cal = Calendar.getInstance();
        cal.set(Calendar.HOUR_OF_DAY, 0);
        cal.set(Calendar.MINUTE, 0);
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        return cal.getTimeInMillis();
    }

    /** New day = fresh list: removes tasks from earlier days. */
    public static List<Task> removeOldDays(Context c) {
        List<Task> list = load(c);
        long start = startOfToday();
        boolean changed = false;
        Iterator<Task> it = list.iterator();
        while (it.hasNext()) {
            if (it.next().when < start) { it.remove(); changed = true; }
        }
        if (changed) save(c, list);
        return list;
    }

    public static int code(long id) {
        return (int) (id ^ (id >>> 32));
    }

    public static String timeText(Context c, long millis) {
        return android.text.format.DateFormat.getTimeFormat(c).format(new Date(millis));
    }

    private static PendingIntent alarmIntent(Context c, long id) {
        Intent i = new Intent(c, AlarmReceiver.class);
        i.setAction("REMIND");
        i.putExtra("id", id);
        return PendingIntent.getBroadcast(c, code(id), i,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    public static void setAlarm(Context c, long at, PendingIntent pi) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        try {
            if (Build.VERSION.SDK_INT >= 31 && !am.canScheduleExactAlarms()) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
            } else {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
            }
        } catch (SecurityException e) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi);
        }
    }

    public static void schedule(Context c, Task t) {
        cancel(c, t);
        if (t.done) return;
        long now = System.currentTimeMillis();
        if (t.when <= now) return;
        long at = t.when - t.before * 60000L;
        if (at <= now) at = now + 2000;
        setAlarm(c, at, alarmIntent(c, t.id));
    }

    public static void scheduleAt(Context c, Task t, long at) {
        setAlarm(c, at, alarmIntent(c, t.id));
    }

    public static void cancel(Context c, Task t) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        am.cancel(alarmIntent(c, t.id));
    }

    public static void rescheduleAll(Context c) {
        for (Task t : removeOldDays(c)) schedule(c, t);
    }
}
EOF_FILE
