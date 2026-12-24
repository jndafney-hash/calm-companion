package com.calmtasks.calm_companion

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Build 8: "All files access" so ROM folders can be read.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cc/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasAccess" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.R ||
                            Environment.isExternalStorageManager()
                    )
                    "askAccess" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            try {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                        Uri.parse("package:$packageName")
                                    )
                                )
                            } catch (_: Exception) {
                                startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                            }
                        } else {
                            requestPermissions(arrayOf(android.Manifest.permission.READ_EXTERNAL_STORAGE), 1)
                        }
                        result.success(null)
                    }
                    "volumes" -> {
                        // Build 10: every storage (phone + SD cards) with its
                        // path and name, straight from Android.
                        val out = ArrayList<Map<String, Any>>()
                        val sm = getSystemService(android.os.storage.StorageManager::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            for (v in sm.storageVolumes) {
                                val dir = v.directory ?: continue
                                out.add(mapOf(
                                    "path" to dir.absolutePath,
                                    "name" to (v.getDescription(this) ?: dir.name),
                                    "removable" to v.isRemovable
                                ))
                            }
                        } else {
                            // Older Android: the app folders tell us the roots.
                            for (f in getExternalFilesDirs(null)) {
                                if (f == null) continue
                                val root = f.absolutePath.substringBefore("/Android/")
                                out.add(mapOf(
                                    "path" to root,
                                    "name" to (if (root.contains("emulated")) "Phone storage" else "SD card"),
                                    "removable" to !root.contains("emulated")
                                ))
                            }
                        }
                        result.success(out)
                    }
                    "installApk" -> {
                        // Only our own update file in the app's cache.
                        val path = call.argument<String>("path") ?: ""
                        val dir = File(cacheDir, "cc_update").canonicalPath + File.separator
                        val apk = File(path)
                        if (!apk.canonicalPath.startsWith(dir) || !apk.name.endsWith(".apk")) {
                            result.error("bad", "Not an update file", null)
                        } else {
                            val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                            startActivity(
                                Intent(Intent.ACTION_VIEW)
                                    .setDataAndType(uri, "application/vnd.android.package-archive")
                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
