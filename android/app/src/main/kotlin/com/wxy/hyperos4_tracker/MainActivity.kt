package com.wxy.hyperos4_tracker

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.wxy.hyperos4_tracker/bluetooth"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "getConnectedDevices") {
                    result.success(readConnectedDevices())
                } else {
                    result.notImplemented()
                }
            }
    }

    /**
     * 读取「当前仍连接在系统上的」蓝牙设备。
     *
     * 注意：flutter_blue_plus 的 systemDevices() 底层调用
     * BluetoothManager.getConnectedDevices(BluetoothProfile.GATT)，只能看到 BLE GATT 设备，
     * 看不到 HUAWEI FreeBuds 这类经典蓝牙音频设备。这里遍历所有常见 profile 补齐。
     *
     * 只读取，不申请权限、不扫描、不连接。权限未授予时返回空列表，避免自动化拉起时弹窗卡住。
     */
    private fun readConnectedDevices(): List<Map<String, String>> {
        if (!hasBluetoothPermission()) return emptyList()

        val manager = getSystemService(BluetoothManager::class.java) ?: return emptyList()
        val adapter = manager.adapter ?: return emptyList()
        if (!adapter.isEnabled) return emptyList()

        val profiles = mutableListOf<Int>().apply {
            add(BluetoothProfile.HEADSET)      // 1  免提/通话
            add(BluetoothProfile.A2DP)         // 2  音乐/耳机
            add(BluetoothProfile.GATT)         // 7  BLE
            add(BluetoothProfile.GATT_SERVER)  // 8  BLE Server
            add(BluetoothProfile.SAP)          // 10 SIM Access
            add(BluetoothProfile.HID_DEVICE)   // 19 键鼠/手表
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                add(BluetoothProfile.HEARING_AID) // 21 助听器
            }
            if (Build.VERSION.SDK_INT >= 33) {
                add(BluetoothProfile.LE_AUDIO)    // 22 LE Audio
            }
        }

        val merged = LinkedHashMap<String, Map<String, String>>()
        for (profile in profiles) {
            val devices: List<BluetoothDevice> = try {
                manager.getConnectedDevices(profile) ?: emptyList()
            } catch (_: Throwable) {
                // 某些 profile 在部分机型上不支持，直接跳过。
                emptyList()
            }
            for (device in devices) {
                val address = try {
                    device.address
                } catch (_: Throwable) {
                    continue
                }
                if (address.isBlank()) continue
                val name = try {
                    device.name ?: ""
                } catch (_: Throwable) {
                    ""
                }
                merged.putIfAbsent(
                    address,
                    mapOf("address" to address, "name" to name)
                )
            }
        }

        return merged.values.sortedBy { it["name"].orEmpty() }
    }

    private fun hasBluetoothPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            checkSelfPermission(Manifest.permission.BLUETOOTH) ==
                PackageManager.PERMISSION_GRANTED
        }
    }
}
