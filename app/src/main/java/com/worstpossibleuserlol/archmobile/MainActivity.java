package com.worstpossibleuserlol.archmobile;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.Base64;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;

/** ArchMobile delegates Linux sessions to the user's separately installed Termux runtime. */
public final class MainActivity extends Activity {
    private static final String TERMUX_PACKAGE="com.termux";
    private static final String TERMUX_SERVICE="com.termux.app.RunCommandService";
    private static final String TERMUX_BASH="/data/data/com.termux/files/usr/bin/bash";
    private static final String RUN_ACTION="com.termux.RUN_COMMAND";
    private static final String RUN_PERMISSION="com.termux.permission.RUN_COMMAND";
    private static final int REQUEST_PERMISSION=4102;
    private TextView status;
    private String pendingAsset,pendingLabel;

    @Override protected void onCreate(Bundle state){super.onCreate(state);setContentView(buildUi());refreshStatus();}
    @Override protected void onResume(){super.onResume();if(status!=null)refreshStatus();}

    private ScrollView buildUi(){
        ScrollView scroll=new ScrollView(this);scroll.setFillViewport(true);scroll.setBackgroundColor(Color.rgb(16,24,32));
        LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);int pad=dp(20);root.setPadding(pad,pad,pad,pad);
        scroll.addView(root,new ScrollView.LayoutParams(-1,-2));
        root.addView(text("ArchMobile",30,Color.WHITE,true));
        add(root,text("Arch Linux ARM64 userspace for Android. Android stays installed; Termux runs the Linux environment.",15,Color.LTGRAY,false),8);
        status=text("Checking Termux…",14,Color.rgb(128,203,196),true);add(root,status,18);
        section(root,"RUNTIME");
        action(root,"1 · Prepare Termux","00-prepare-termux.sh","Install PRoot-Distro, curl, and gzip in Termux.");
        action(root,"2 · Install Arch Linux ARM64","10-install-arch.sh","Download the official ARM64 rootfs over HTTPS, check gzip integrity, and import it.");
        action(root,"3 · Initialize Arch Linux","20-first-boot.sh","Initialize Arch Linux ARM package signing and update the guest system.");
        action(root,"4 · Open Arch terminal","30-open-terminal.sh","Start an interactive shell inside the ArchMobile container.");
        action(root,"5 · Update Arch Linux","70-update-arch.sh","Run the normal Arch Linux rolling-release update.");
        section(root,"DESKTOP");
        action(root,"6 · Install XFCE + Thunar","40-install-desktop.sh","Install XFCE, D-Bus session tools, and the Thunar file manager.");
        action(root,"7 · Prepare Termux:X11","50-prepare-x11.sh","Install the Termux-side X11 package. The Android X11 app is installed separately.");
        action(root,"8 · Launch XFCE","60-launch-xfce.sh","Start Termux:X11 and launch the XFCE session inside Arch Linux.");
        section(root,"REQUIREMENTS");
        add(root,text("Install Termux first. Grant ArchMobile the “Run commands in Termux environment” permission, then set allow-external-apps=true in Termux settings. For the desktop, also install the Termux:X11 Android app from its official project.\n\nThis app never embeds Termux binaries or silently changes Termux security settings. Each action opens a visible Termux terminal session.",13,Color.LTGRAY,false),8);
        Button guide=button("Open Termux RUN_COMMAND setup guide");guide.setOnClickListener(v->openUrl("https://github.com/termux/termux-app/wiki/RUN_COMMAND-Intent"));add(root,guide,8);
        Button open=button("Open Termux");open.setOnClickListener(v->openTermux());add(root,open,8);
        return scroll;
    }
    private void action(LinearLayout parent,String title,String asset,String description){
        Button b=button(title);b.setContentDescription(title+". "+description);b.setOnClickListener(v->runAsset(asset,title));add(parent,b,8);
    }
    private void section(LinearLayout parent,String label){add(parent,text(label,12,Color.rgb(128,203,196),true),18);}
    private void add(LinearLayout parent,View child,int margin){
        LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,ViewGroup.LayoutParams.WRAP_CONTENT);p.topMargin=dp(margin);parent.addView(child,p);
    }
    private TextView text(String value,int size,int color,boolean bold){
        TextView t=new TextView(this);t.setText(value);t.setTextSize(size);t.setTextColor(color);if(bold)t.setTypeface(null,android.graphics.Typeface.BOLD);return t;
    }
    private Button button(String label){
        Button b=new Button(this);b.setText(label);b.setAllCaps(false);b.setTextColor(Color.WHITE);
        b.setBackgroundTintList(android.content.res.ColorStateList.valueOf(Color.rgb(38,73,82)));return b;
    }
    private void runAsset(String asset,String label){
        if(!isInstalled(TERMUX_PACKAGE)){
            new AlertDialog.Builder(this).setTitle("Termux is required")
                .setMessage("Install Termux from its official F-Droid or GitHub distribution, open it once, then return to ArchMobile.")
                .setPositiveButton("Open Termux project",(d,w)->openUrl("https://github.com/termux/termux-app"))
                .setNegativeButton("Cancel",null).show();return;
        }
        if(Build.VERSION.SDK_INT>=23&&checkSelfPermission(RUN_PERMISSION)!=PackageManager.PERMISSION_GRANTED){
            pendingAsset=asset;pendingLabel=label;requestPermissions(new String[]{RUN_PERMISSION},REQUEST_PERMISSION);return;
        }
        dispatch(asset,label);
    }
    @Override public void onRequestPermissionsResult(int request,String[] permissions,int[] grants){
        super.onRequestPermissionsResult(request,permissions,grants);if(request!=REQUEST_PERMISSION)return;
        if(grants.length>0&&grants[0]==PackageManager.PERMISSION_GRANTED&&pendingAsset!=null){
            String a=pendingAsset,l=pendingLabel;pendingAsset=null;pendingLabel=null;dispatch(a,l);
        }else{
            pendingAsset=null;pendingLabel=null;
            new AlertDialog.Builder(this).setTitle("Termux permission needed")
                .setMessage("In Android Settings → Apps → ArchMobile → Permissions, allow “Run commands in Termux environment”. Also enable allow-external-apps=true manually in Termux's termux.properties file.")
                .setPositiveButton("Open ArchMobile settings",(d,w)->startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName()))))
                .setNegativeButton("Close",null).show();
        }
    }
    private void dispatch(String asset,String label){
        try{
            String encoded=Base64.encodeToString(readAsset(asset),Base64.NO_WRAP);
            String command="printf '%s' '"+encoded+"' | base64 -d | bash";
            Intent i=new Intent(RUN_ACTION);i.setClassName(TERMUX_PACKAGE,TERMUX_SERVICE);
            i.putExtra("com.termux.RUN_COMMAND_PATH",TERMUX_BASH);
            i.putExtra("com.termux.RUN_COMMAND_ARGUMENTS",new String[]{"-lc",command});
            i.putExtra("com.termux.RUN_COMMAND_BACKGROUND",false);
            i.putExtra("com.termux.RUN_COMMAND_COMMAND_LABEL","ArchMobile · "+label);
            i.putExtra("com.termux.RUN_COMMAND_COMMAND_DESCRIPTION","ArchMobile runs this predefined script in your Termux installation.");
            startService(i);Toast.makeText(this,"Opened in Termux: "+label,Toast.LENGTH_LONG).show();
        }catch(IOException|SecurityException|IllegalStateException e){
            new AlertDialog.Builder(this).setTitle("Could not start Termux command")
                .setMessage(e.getMessage()==null?e.getClass().getSimpleName():e.getMessage()).setPositiveButton("OK",null).show();
        }
    }
    private byte[] readAsset(String name)throws IOException{
        try(InputStream in=getAssets().open("scripts/"+name);ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] buffer=new byte[8192];int count;while((count=in.read(buffer))!=-1)out.write(buffer,0,count);return out.toByteArray();
        }
    }
    private void refreshStatus(){
        boolean termux=isInstalled(TERMUX_PACKAGE),x11=isInstalled("com.termux.x11");
        String p=Build.VERSION.SDK_INT<23||checkSelfPermission(RUN_PERMISSION)==PackageManager.PERMISSION_GRANTED?"granted":"not granted";
        status.setText("Termux: "+(termux?"installed":"not installed")+"\nRUN_COMMAND permission: "+p+"\nTermux:X11 app: "+(x11?"installed":"not installed"));
    }
    private boolean isInstalled(String pkg){
        try{getPackageManager().getPackageInfo(pkg,0);return true;}catch(PackageManager.NameNotFoundException e){return false;}
    }
    private void openTermux(){
        Intent i=getPackageManager().getLaunchIntentForPackage(TERMUX_PACKAGE);if(i!=null)startActivity(i);else openUrl("https://github.com/termux/termux-app");
    }
    private void openUrl(String url){
        try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)));}catch(Exception e){Toast.makeText(this,"No browser app found.",Toast.LENGTH_SHORT).show();}
    }
    private int dp(int n){return Math.round(n*getResources().getDisplayMetrics().density);}
}