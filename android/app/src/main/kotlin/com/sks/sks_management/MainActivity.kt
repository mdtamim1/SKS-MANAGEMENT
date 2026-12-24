package com.sks.sks_management

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val updaterChannelName = "sks_management/app_updater"
    private val executor = Executors.newSingleThreadExecutor()

    @Volatile
    private var cachedBaseSha256: String? = null

    private fun detectPrimaryAbi(): String {
        val supported = Build.SUPPORTED_ABIS ?: emptyArray()
        for (abi in supported) {
            if (abi == "arm64-v8a" || abi == "armeabi-v7a" || abi == "x86_64") {
                return abi
            }
        }
        return "arm64-v8a"
    }

    private fun computeSha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(65536)
        FileInputStream(file).use { input ->
            var read = input.read(buffer)
            while (read != -1) {
                digest.update(buffer, 0, read)
                read = input.read(buffer)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersionInfo" -> {
                        executor.execute {
                            try {
                                val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                    packageManager.getPackageInfo(
                                        packageName,
                                        PackageManager.PackageInfoFlags.of(0)
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    packageManager.getPackageInfo(packageName, 0)
                                }
                                val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                    pkgInfo.longVersionCode.toInt()
                                } else {
                                    @Suppress("DEPRECATION")
                                    pkgInfo.versionCode
                                }
                                val updatesDir = File(cacheDir, "updates").apply {
                                    if (!exists()) mkdirs()
                                }
                                val sourcePath = applicationInfo.sourceDir
                                var baseHash = cachedBaseSha256
                                if (baseHash == null && !sourcePath.isNullOrBlank()) {
                                    val srcFile = File(sourcePath)
                                    if (srcFile.exists() && srcFile.canRead()) {
                                        baseHash = computeSha256(srcFile)
                                        cachedBaseSha256 = baseHash
                                    }
                                }
                                val payload = mapOf(
                                    "versionCode" to versionCode,
                                    "versionName" to (pkgInfo.versionName ?: "1.0.0"),
                                    "updateDir" to updatesDir.absolutePath,
                                    "abi" to detectPrimaryAbi(),
                                    "installedApkPath" to sourcePath,
                                    "installedApkSha256" to baseHash
                                )
                                runOnUiThread { result.success(payload) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("VERSION_ERROR", e.message, null) }
                            }
                        }
                    }

                    "canRequestPackageInstalls" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }

                    "openInstallPermissionSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    }

                    "sha256File" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "File path missing", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val hex = computeSha256(File(path))
                                runOnUiThread { result.success(hex) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("HASH_ERROR", e.message, null) }
                            }
                        }
                    }

                    "applyBsdiffPatch" -> {
                        val oldPath = call.argument<String>("oldApkPath") ?: applicationInfo.sourceDir
                        val patchPath = call.argument<String>("patchPath")
                        val outPath = call.argument<String>("outApkPath")
                        if (oldPath.isNullOrBlank() || patchPath.isNullOrBlank() || outPath.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Patch paths missing", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val outFile = File(outPath)
                                BsdiffPatcher.applyPatch(File(oldPath), File(patchPath), outFile)
                                val outSha = computeSha256(outFile)
                                runOnUiThread { result.success(outSha) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("PATCH_ERROR", e.message, null) }
                            }
                        }
                    }

                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK path missing", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val apkFile = File(path)
                            if (!apkFile.exists()) {
                                result.error("FILE_NOT_FOUND", "APK file not found", null)
                                return@setMethodCallHandler
                            }
                            val uri = FileProvider.getUriForFile(
                                this,
                                "${applicationContext.packageName}.fileprovider",
                                apkFile
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                        Intent.FLAG_ACTIVITY_NEW_TASK
                                )
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}
