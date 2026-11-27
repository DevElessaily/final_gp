package com.example.graduation_project

import android.Manifest
import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.shounakmulay.telephony.sms.IncomingSmsReceiver

class MainActivity : FlutterActivity() {
    private val smsChannel = "com.example.graduation_project/sms_receiver"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, smsChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setReceiverEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") == true
                        val state = if (enabled) {
                            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                        } else {
                            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                        }
                        packageManager.setComponentEnabledSetting(
                            ComponentName(this, IncomingSmsReceiver::class.java),
                            state,
                            PackageManager.DONT_KILL_APP,
                        )
                        result.success(true)
                    }

                    "hasSmsPermissions" -> {
                        val canRead = checkSelfPermission(Manifest.permission.READ_SMS) ==
                            PackageManager.PERMISSION_GRANTED
                        val canReceive = checkSelfPermission(Manifest.permission.RECEIVE_SMS) ==
                            PackageManager.PERMISSION_GRANTED
                        result.success(canRead && canReceive)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
