package com.worstpossibleuserlol.archmobile;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Receives token-checked startup-stage updates from the bundled runtime scripts. */
public final class RuntimeStatusReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        if (intent == null || !MainActivity.STATUS_ACTION.equals(intent.getAction())) return;
        MainActivity.acceptStatus(context, intent);
    }
}
