package com.calmtasks.calm_companion

import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Build 15: the "cc/storage" channel, moved out of MainActivity so it also
 * works when cc was started in the background (after a restart) with no
 * screen open. Things that need a screen use [CcEngine.activity].
 */
class CcChannel(base: Context) : ContextWrapper(base.applicationContext) {
    private val main = Handler(Looper.getMainLooper())

    fun handle(call: MethodCall, result: MethodChannel.Result) {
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
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                    } catch (_: Exception) {
                        startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }
                } else {
                    CcEngine.activity?.requestPermissions(arrayOf(android.Manifest.permission.READ_EXTERNAL_STORAGE), 1)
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
                // Build 15: pattern "." with a higher limit = every app,
                // for "+ App" on the phone (smaller icons).
                val re = Regex(call.argument<String>("pattern") ?: "^$", RegexOption.IGNORE_CASE)
                val limit = call.argument<Int>("limit") ?: 40
                val px = call.argument<Int>("icon") ?: 96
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
                            if (!seen.add(pkg) || out.size >= limit) continue
                            val version = try {
                                @Suppress("DEPRECATION")
                                pm.getPackageInfo(pkg, 0).versionName
                            } catch (_: Exception) { null }
                            out.add(mapOf(
                                "name" to label,
                                "package" to pkg,
                                "version" to version,
                                "icon" to iconPng(ri.loadIcon(pm), px)
                            ))
                        }
                    } catch (_: Exception) {}
                    main.post { result.success(out) }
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
            // Build 15: keep running in the background (a quiet
            // notification), and say when an update is ready.
            "background" -> {
                val on = call.argument<Boolean>("on") ?: true
                CcService.setWanted(this, on)
                if (on) {
                    if (Build.VERSION.SDK_INT >= 33) {
                        CcEngine.activity?.requestPermissions(
                            arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 2
                        )
                    }
                    CcService.start(this)
                } else {
                    stopService(Intent(this, CcService::class.java))
                }
                result.success(null)
            }
            "updateReady" -> {
                CcService.updateReady = call.argument<Int>("build")
                if (CcService.wanted(this)) CcService.start(this)
                result.success(null)
            }
            "takeOpenedForUpdate" -> {
                val v = CcEngine.openedForUpdate
                CcEngine.openedForUpdate = false
                result.success(v)
            }
            else -> result.notImplemented()
        }
    }

    /** An app icon as a small PNG, base64 (null if it can't be drawn). */
    private fun iconPng(d: android.graphics.drawable.Drawable?, px: Int): String? = try {
        if (d == null) null else {
            val bmp = android.graphics.Bitmap.createBitmap(px, px, android.graphics.Bitmap.Config.ARGB_8888)
            val c = android.graphics.Canvas(bmp)
            d.setBounds(0, 0, px, px)
            d.draw(c)
            val out = java.io.ByteArrayOutputStream()
            bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out)
            android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
        }
    } catch (_: Exception) {
        null
    }
}
