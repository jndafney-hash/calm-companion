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
                    "apps" -> {
                        // Build 12: launcher apps whose name or package looks
                        // like a gaming app, with a small PNG of the icon.
                        val re = Regex(call.argument<String>("pattern") ?: "^$", RegexOption.IGNORE_CASE)
                        Thread {
                            val out = ArrayList<Map<String, Any?>>()
                            try {
                                val pm = packageManager
                                val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                                @Suppress("DEPRECATION")
                                val list = pm.queryIntentActivities(launcher, 0)
                                val seen = HashSet<String>()
                                for (ri in list) {
                                    val pkg = ri.activityInfo.packageName
                                    val label = ri.loadLabel(pm).toString()
                                    if (!re.containsMatchIn(label) && !re.containsMatchIn(pkg)) continue
                                    if (!seen.add(pkg) || out.size >= 40) continue
                                    val version = try {
                                        @Suppress("DEPRECATION")
                                        pm.getPackageInfo(pkg, 0).versionName
                                    } catch (_: Exception) { null }
                                    out.add(mapOf(
                                        "name" to label,
                                        "package" to pkg,
                                        "version" to version,
                                        "icon" to iconPng(ri.loadIcon(pm))
                                    ))
                                }
                            } catch (_: Exception) {}
                            runOnUiThread { result.success(out) }
                        }.start()
                    }
                    // Build 13: the folder updates are saved in (the same one
                    // installApk accepts; Dart's temp folder is a different one).
                    "updateDir" -> {
                        val d = File(cacheDir, "cc_update").apply { mkdirs() }
                        result.success(d.path)
                    }
                    "installApk" -> {
                        // Only our own update file in the app's cache.
                        val path = call.argument<String>("path") ?: ""
                        val dir = File(cacheDir, "cc_update").canonicalPath + File.separator
                        val apk = File(path)
                        if (!apk.canonicalPath.startsWith(dir) || !apk.name.endsWith(".apk") || !apk.isFile) {
                            result.error("bad", "Not an update file", null)
                        } else if (android.os.Build.VERSION.SDK_INT >= 26 &&
                            !packageManager.canRequestPackageInstalls()) {
                            // Build 13: Android asks once to allow installs from cc.
                            try {
                                startActivity(
                                    Intent(
                                        android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                        android.net.Uri.parse("package:$packageName")
                                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                )
                            } catch (_: Exception) {}
                            result.error("allow", "Allow installs from Calm Companion", null)
                        } else {
                            try {
                                val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                                startActivity(
                                    Intent(Intent.ACTION_VIEW)
                                        .setDataAndType(uri, "application/vnd.android.package-archive")
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                                )
                                result.success(null)
                            } catch (e: Exception) {
                                result.error("open", e.message ?: "The installer didn't open", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** An app icon as a 96 px PNG, base64 (null if it can't be drawn). */
    private fun iconPng(d: android.graphics.drawable.Drawable?): String? = try {
        if (d == null) null else {
            val bmp = android.graphics.Bitmap.createBitmap(96, 96, android.graphics.Bitmap.Config.ARGB_8888)
            val c = android.graphics.Canvas(bmp)
            d.setBounds(0, 0, 96, 96)
            d.draw(c)
            val out = java.io.ByteArrayOutputStream()
            bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out)
            android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
        }
    } catch (_: Exception) {
        null
    }
}
