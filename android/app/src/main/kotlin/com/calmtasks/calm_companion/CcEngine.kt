package com.calmtasks.calm_companion

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Build 15: one Flutter engine runs cc (its server and checks), started by
 * the screen or by [CcService] after a restart, and kept while the service
 * keeps the app alive.
 */
object CcEngine {
    private const val ID = "cc"
    var activity: MainActivity? = null

    /** The update notification was tapped: install when the screen shows. */
    var openedForUpdate = false

    fun get(context: Context): FlutterEngine {
        FlutterEngineCache.getInstance().get(ID)?.let { return it }
        val app = context.applicationContext
        val engine = FlutterEngine(app)
        val channel = CcChannel(app)
        MethodChannel(engine.dartExecutor.binaryMessenger, "cc/storage")
            .setMethodCallHandler { call, result -> channel.handle(call, result) }
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ID, engine)
        return engine
    }
}
