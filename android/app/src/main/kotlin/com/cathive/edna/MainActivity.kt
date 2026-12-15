package com.cathive.edna

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File

class ClipboardProvider : FileProvider()

class MainActivity: FlutterActivity() {

    private var pendingPermissionResult: MethodChannel.Result? = null

    // E.D.N.A. is often a dashboard beside the game that nobody touches for
    // a long time, so the screen stays on while it is in front.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PERMISSIONS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNearbyWifiPermission" -> requestNearbyWifiPermission(result)
                else -> result.notImplemented()
            }
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(
            messenger, "edna/window", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "copyImage" -> copyImage(call.arguments as ByteArray, result)
                else -> result.notImplemented()
            }
        }
    }

    // Android pastes images by content URI. A fresh URI for each image keeps
    // an older grant from ever giving access to the next screenshot.
    private fun copyImage(png: ByteArray, result: MethodChannel.Result) {
        try {
            val directory = File(cacheDir, "clipboard").apply { mkdirs() }
            val file = File.createTempFile("edna-", ".png", directory)
            file.writeBytes(png)
            val uri = FileProvider.getUriForFile(this, "$packageName.clipboard", file)
            val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
            clipboard.setPrimaryClip(ClipData.newUri(contentResolver, "E.D.N.A.", uri))
            directory.listFiles()?.forEach { if (it != file) it.delete() }
            result.success(null)
        } catch (error: Exception) {
            result.error("clipboard", error.message, null)
        }
    }

    // Android 13+ refuses to grant a Wi-Fi multicast lock (which mDNS needs
    // and which bonsoir acquires on every start) without this runtime
    // permission; discovering services silently finds nothing without it.
    private fun requestNearbyWifiPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.NEARBY_WIFI_DEVICES)
            == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.NEARBY_WIFI_DEVICES),
            REQUEST_CODE_NEARBY_WIFI
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_CODE_NEARBY_WIFI) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    companion object {
        private const val PERMISSIONS_CHANNEL = "com.cathive.edna/permissions"
        private const val REQUEST_CODE_NEARBY_WIFI = 1
    }
}
