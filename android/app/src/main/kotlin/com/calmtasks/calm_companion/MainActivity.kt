package com.calmtasks.calm_companion

import android.content.Context
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Build 15: the screen borrows the one engine that runs cc (see [CcEngine]),
 * so closing the screen doesn't stop cc answering your phone.
 */
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        CcEngine.activity = this
        noteUpdateTap(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        noteUpdateTap(intent)
    }

    override fun onDestroy() {
        if (CcEngine.activity === this) CcEngine.activity = null
        super.onDestroy()
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine = CcEngine.get(context)

    override fun shouldDestroyEngineWithHost(): Boolean = false

    private fun noteUpdateTap(i: Intent?) {
        if (i?.getBooleanExtra(CcService.EXTRA_UPDATE, false) == true) {
            CcEngine.openedForUpdate = true
        }
    }
}
