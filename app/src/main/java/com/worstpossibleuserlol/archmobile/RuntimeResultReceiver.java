package com.worstpossibleuserlol.archmobile;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Receives the one-shot result bundle returned by Termux RUN_COMMAND. */
public final class RuntimeResultReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        if (intent == null || !MainActivity.RESULT_ACTION.equals(intent.getAction())) return;
        MainActivity.acceptResult(context, intent);
    }
}
