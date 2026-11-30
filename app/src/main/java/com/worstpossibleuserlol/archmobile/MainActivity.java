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
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;

/** Delegates Linux operations to the user's separately installed Termux runtime. */
public final class MainActivity extends Activity {
    private static final String TERMUX_PACKAGE="com.termux";
    private static final String TERMUX_SERVICE="com.termux.app.RunCommandService";
    private static final String TERMUX_BASH="/data/data/com.termux/files/usr/bin/bash";
    private static final String ACTION_RUN_COMMAND="com.termux.RUN_COMMAND";
    private static final String PERMISSION_RUN_COMMAND="com.termux.permission.RUN_COMMAND";
    private static final int REQUEST_PERMISSION=4102;
    private TextView status;
    private String pendingAsset,pendingLabel;

    @Override protected void onCreate(Bundle state){super.onCreate(state);setContentView(buildUi());refreshStatus();}
    @Override protected void onResume(){super.onResume();if(status!=null)refreshStatus();}

    private ScrollView buildUi(){
        ScrollView scroll=new ScrollView(this);scroll.setFillViewport(true);scroll.setBackgroundColor(Color.rgb(16,24,32));
        LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);int pad=dp(20);root.setPadding(pad,pad,pad,pad);
        scroll.addView(root,new ScrollView.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,ViewGroup.LayoutParams.WRAP_CONTENT));
        root.addView(text("ArchMobile",30,Color.WHITE,true));
        add(root,text("Arch Linux ARM64 userspace for Android. Android stays installed; Termux runs the Linux environment.",15,Color.LTGRAY,false),8);
        status=text("Checking Termux…",14,Color.rgb(128,203,196),true);add(root,status,18);
        section(root,"RUNTIME");
        action(root,"1 · Prepare Termux","00-prepare-termux.sh","Install PRoot-Distro, curl, and gzip in Termux.");
        action(root,"2 · Install Arch Linux ARM64","10-install-arch.sh","Download the official ARM64 rootfs over HTTPS, check gzip integrity, and import it.");
        action(root,"3 · Initialize Arch Linux","20-first-boot.sh","Initialize Arch Linux ARM package signing and update the guest system.");
        action(root,"4 · Open Arch terminal","30-open-terminal.sh","Start an interactive shell inside the ArchMobile container.");
        action(root,"5 · Update Arch Linux","70-update-arch.sh","Run the normal Arch Linux rolling-release update.");
        section(root,"REQUIREMENTS");
        add(root,text("Install Termux first. Grant ArchMobile the “Run commands in Termux environment” permission, then set allow-external-apps=true in Termux settings. For the desktop, install the Termux:X11 Android app separately.\n\nThis app never embeds Termux binaries or silently changes Termux security settings. Each action opens a visible Termux terminal session.",13,Color.LTGRAY,false),8);
        Button guide=button("Open Termux RUN_COMMAND setup guide");guide.setOnClickListener(v->openUrl("https://github.com/termux/termux-app/wiki/RUN_COMMAND-Intent"));add(root,guide,8);
        Button open=button("Open Termux");open.setOnClickListener(v->openTermux());add(root,open,8);
        return scroll;
    }
    private void action(LinearLayout p,String title,String asset,String desc){Button b=button(title);b.setContentDescription(title+". "+desc);b.setOnClickListener(v->runAsset(asset,title));add(p,b,8);}
    private void section(LinearLayout p,String s){add(p,text(s,12,Color.rgb(128,203,196),true),18);}
    private void add(LinearLayout p,android.view.View v,int top){LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(-1,-2);lp.topMargin=dp(top);p.addView(v,lp);}
    private TextView text(String s,int sp,int color,boolean bold){TextView v=new TextView(this);v.setText(s);v.setTextSize(sp);v.setTextColor(color);if(bold)v.setTypeface(null,android.graphics.Typeface.BOLD);return v;}
    private Button button(String s){Button b=new Button(this);b.setText(s);b.setAllCaps(false);b.setTextColor(Color.WHITE);b.setBackgroundTintList(android.content.res.ColorStateList.valueOf(Color.rgb(38,73,82)));return b;}

    private void runAsset(String asset,String label){
        if(!isInstalled(TERMUX_PACKAGE)){new AlertDialog.Builder(this).setTitle("Termux is required").setMessage("Install Termux from its official F-Droid or GitHub distribution, open it once, then return to ArchMobile.").setPositiveButton("Open Termux project",(d,w)->openUrl("https://github.com/termux/termux-app")).setNegativeButton("Cancel",null).show();return;}
        if(Build.VERSION.SDK_INT>=23&&checkSelfPermission(PERMISSION_RUN_COMMAND)!=PackageManager.PERMISSION_GRANTED){pendingAsset=asset;pendingLabel=label;requestPermissions(new String[]{PERMISSION_RUN_COMMAND},REQUEST_PERMISSION);return;}
        dispatch(asset,label);
    }
    @Override public void onRequestPermissionsResult(int request,String[] permissions,int[] grants){
        super.onRequestPermissionsResult(request,permissions,grants);if(request!=REQUEST_PERMISSION)return;
        if(grants.length>0&&grants[0]==PackageManager.PERMISSION_GRANTED&&pendingAsset!=null){String a=pendingAsset,l=pendingLabel;pendingAsset=null;pendingLabel=null;dispatch(a,l);}
        else{pendingAsset=null;pendingLabel=null;new AlertDialog.Builder(this).setTitle("Termux permission needed").setMessage("In Android Settings → Apps → ArchMobile → Permissions, allow “Run commands in Termux environment”. Also set allow-external-apps=true manually in Termux's termux.properties file.").setPositiveButton("Open ArchMobile settings",(d,w)->startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName())))).setNegativeButton("Close",null).show();}
    }
    private void dispatch(String asset,String label){
        try{
            String encoded=Base64.encodeToString(readAsset(asset),Base64.NO_WRAP);
            String command="printf '%s' '"+encoded+"' | base64 -d | bash";
            Intent i=new Intent(ACTION_RUN_COMMAND);i.setClassName(TERMUX_PACKAGE,TERMUX_SERVICE);
            i.putExtra("com.termux.RUN_COMMAND_PATH",TERMUX_BASH);
            i.putExtra("com.termux.RUN_COMMAND_ARGUMENTS",new String[]{"-lc",command});
            i.putExtra("com.termux.RUN_COMMAND_BACKGROUND",false);
            i.putExtra("com.termux.RUN_COMMAND_COMMAND_LABEL","ArchMobile · "+label);
            i.putExtra("com.termux.RUN_COMMAND_COMMAND_DESCRIPTION","ArchMobile delegates this predefined action to your Termux installation.");
            startService(i);Toast.makeText(this,"Opened in Termux: "+label,Toast.LENGTH_LONG).show();
        }catch(IOException|SecurityException|IllegalStateException e){new AlertDialog.Builder(this).setTitle("Could not start Termux command").setMessage(e.getMessage()==null?e.getClass().getSimpleName():e.getMessage()).setPositiveButton("OK",null).show();}
    }
    private byte[] readAsset(String name)throws IOException{
        try(InputStream in=getAssets().open("scripts/"+name);ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] buffer=new byte[8192];int n;while((n=in.read(buffer))!=-1)out.write(buffer,0,n);return out.toByteArray();
        }
    }
    private void refreshStatus(){
        boolean termux=isInstalled(TERMUX_PACKAGE);
        String permission=Build.VERSION.SDK_INT<23||checkSelfPermission(PERMISSION_RUN_COMMAND)==PackageManager.PERMISSION_GRANTED?"granted":"not granted";
        status.setText("Termux: "+(termux?"installed":"not installed")+"\nRUN_COMMAND permission: "+permission);
    }
    private boolean isInstalled(String pkg){try{getPackageManager().getPackageInfo(pkg,0);return true;}catch(PackageManager.NameNotFoundException e){return false;}}
    private void openTermux(){Intent i=getPackageManager().getLaunchIntentForPackage(TERMUX_PACKAGE);if(i!=null)startActivity(i);else openUrl("https://github.com/termux/termux-app");}
    private void openUrl(String url){try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)));}catch(Exception e){Toast.makeText(this,"No browser app found.",Toast.LENGTH_SHORT).show();}}
    private int dp(int value){return Math.round(value*getResources().getDisplayMetrics().density);}
}