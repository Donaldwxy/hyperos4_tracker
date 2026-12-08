package com.wxy.hyperos4_tracker

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.wxy.hyperos4_tracker/bluetooth"
        private const val REQ_SCAN = 1001
        private var pendingScanResult: MethodChannel.Result? = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getConnectedDevices" -> result.success(readConnectedDevices())
                    "diagnose" -> result.success(diagnose())
                    "scanNearby" -> scanNearby(result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_SCAN) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            pendingScanResult?.success(listOf("PERMISSION_DENIED"))
            pendingScanResult = null
            return
        }
        doBleScan { lines ->
            pendingScanResult?.success(lines)
            pendingScanResult = null
        }
    }

    /**
     * 断连现场快照：只读「当前仍连接在系统上的」设备。
     * 不改权限模型、不扫描、不弹框，权限缺失时返回空列表。
     */
    private fun readConnectedDevices(): List<Map<String, String>> {
        if (!hasConnectPermission()) return emptyList()
        val manager = getSystemService(BluetoothManager::class.java) ?: return emptyList()
        val adapter = manager.adapter ?: return emptyList()
        if (!adapter.isEnabled) return emptyList()

        val profiles = linkedMapOf<String, Int>()
        profiles["HEADSET"] = BluetoothProfile.HEADSET
        profiles["A2DP"] = BluetoothProfile.A2DP
        profiles["GATT"] = BluetoothProfile.GATT
        profiles["GATT_SERVER"] = BluetoothProfile.GATT_SERVER
        profiles["SAP"] = BluetoothProfile.SAP
        profiles["HID_DEVICE"] = BluetoothProfile.HID_DEVICE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            profiles["HEARING_AID"] = BluetoothProfile.HEARING_AID
        }
        if (Build.VERSION.SDK_INT >= 33) {
            profiles["LE_AUDIO"] = BluetoothProfile.LE_AUDIO
        }

        val merged = LinkedHashMap<String, Map<String, String>>()
        fun add(device: BluetoothDevice) {
            val address = safeAddress(device) ?: return
            merged.putIfAbsent(
                address,
                mapOf("address" to address, "name" to safeName(device))
            )
        }

        // 第一层：标准 API。HyperOS 4 上 getConnectedDevices(A2DP/HEADSET) 可能直接抛异常，
        // 所以这里对每一层都单独捕获，失败也不影响其他层。
        for ((_, profile) in profiles) {
            val devices: List<BluetoothDevice> = try {
                manager.getConnectedDevices(profile) ?: emptyList()
            } catch (_: Throwable) {
                emptyList()
            }
            devices.forEach { add(it) }
        }

        // 第二层：Deprecated 的 adapter.getConnectedDevices()。部分 ROM 上这条旧路径仍可用。
        addLegacyConnectedDevices(adapter, profiles) { add(it) }

        // 第三层：HyperOS 4 实测仍然有效的隐藏 API BluetoothDevice.isConnected()。
        // 已配对设备里返回 TRUE 的，就是系统认为当前仍连着的设备（手表 / LE Audio 耳机常见）。
        val bonded: List<BluetoothDevice> = try {
            adapter.bondedDevices?.toList() ?: emptyList()
        } catch (_: Throwable) {
            emptyList()
        }
        bonded.forEach { device ->
            if (isConnectedReflect(device) == true || connectionStateReflect(device) == 10) {
                add(device)
            }
        }

        return merged.values.sortedBy { it["name"].orEmpty() }
    }

    /**
     * API 36 已移除 BluetoothAdapter.getConnectedDevices() 的公开符号，
     * 这里用反射调用旧接口；拿不到就直接返回 null，不影响其余兜底。
     */
    private fun legacyConnectedDevicesReflect(
        adapter: BluetoothAdapter,
        profile: Int
    ): List<BluetoothDevice>? = try {
        val method = BluetoothAdapter::class.java
            .getDeclaredMethod("getConnectedDevices", Int::class.javaPrimitiveType)
        method.isAccessible = true
        @Suppress("UNCHECKED_CAST")
        method.invoke(adapter, profile) as? List<BluetoothDevice>
    } catch (_: Throwable) {
        null
    }

    private fun addLegacyConnectedDevices(
        adapter: BluetoothAdapter,
        profiles: Map<String, Int>,
        add: (BluetoothDevice) -> Unit
    ) {
        for ((_, profile) in profiles) {
            legacyConnectedDevicesReflect(adapter, profile)
                ?.forEach(add)
        }
    }

    /**
     * 诊断：把 Android 实际暴露的每一层蓝牙数据原样导出为文本。
     * 全部值都是 String，避免跨平台嵌套 Map 的类型转换问题。
     */
    private fun diagnose(): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        out["sdk"] = Build.VERSION.SDK_INT.toString()
        out["device"] = "${Build.MANUFACTURER} ${Build.MODEL}"

        val connectGranted = hasConnectPermission()
        out["connectPermission"] = if (connectGranted) "已授予" else "未授予"
        val scanGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            checkSelfPermission(Manifest.permission.BLUETOOTH_ADMIN) ==
                PackageManager.PERMISSION_GRANTED
        }
        out["scanPermission"] = if (scanGranted) "已授予" else "未授予（点下方按钮申请）"

        val manager = getSystemService(BluetoothManager::class.java)
        val adapter = manager?.adapter
        out["adapter"] = when {
            manager == null -> "无 BluetoothManager"
            adapter == null -> "无蓝牙适配器"
            !adapter.isEnabled -> "已关闭"
            else -> "已开启"
        }

        if (manager == null || adapter == null || !adapter.isEnabled || !connectGranted) {
            out["connectedProfiles"] = "（蓝牙关闭或权限未授予，无法读取）"
            out["bondedDevices"] = "（同上）"
            return out
        }

        val profiles = linkedMapOf<String, Int>()
        profiles["HEADSET"] = BluetoothProfile.HEADSET
        profiles["A2DP"] = BluetoothProfile.A2DP
        profiles["GATT"] = BluetoothProfile.GATT
        profiles["GATT_SERVER"] = BluetoothProfile.GATT_SERVER
        profiles["SAP"] = BluetoothProfile.SAP
        profiles["HID_DEVICE"] = BluetoothProfile.HID_DEVICE
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            profiles["HEARING_AID"] = BluetoothProfile.HEARING_AID
        }
        if (Build.VERSION.SDK_INT >= 33) {
            profiles["LE_AUDIO"] = BluetoothProfile.LE_AUDIO
        }
        if (Build.VERSION.SDK_INT >= 34) {
            profiles["LE_AUDIO_GROUP"] = 23
        }

        val profileLines = ArrayList<String>()
        for ((label, profile) in profiles) {
            val devices: List<BluetoothDevice> = try {
                manager.getConnectedDevices(profile) ?: emptyList()
            } catch (e: Throwable) {
                profileLines.add("$label: 不支持 (${e.javaClass.simpleName})")
                continue
            }
            if (devices.isEmpty()) {
                profileLines.add("$label: 0 台")
            } else {
                for (device in devices) {
                    profileLines.add("$label: ${safeName(device)} [${safeAddress(device)}]")
                }
            }
        }
        out["connectedProfiles"] = profileLines.joinToString("\n")

        // 旧路径：反射调用 API 36 已移除公开符号的 adapter.getConnectedDevices()。
        val legacyLines = ArrayList<String>()
        for ((label, profile) in profiles) {
            val devices = legacyConnectedDevicesReflect(adapter, profile)
            if (devices == null) {
                legacyLines.add("$label: 不可用（旧接口已移除或被隐藏 API 拦截）")
                continue
            }
            if (devices.isEmpty()) {
                legacyLines.add("$label: 0 台")
            } else {
                devices.forEach {
                    legacyLines.add("$label: ${safeName(it)} [${safeAddress(it)}]")
                }
            }
        }
        out["legacyConnectedProfiles"] = legacyLines.joinToString("\n")

        val bonded: List<BluetoothDevice> = try {
            adapter.bondedDevices?.toList() ?: emptyList()
        } catch (e: Throwable) {
            emptyList()
        }
        val bondLines = ArrayList<String>()
        if (bonded.isEmpty()) {
            bondLines.add("（配对列表为空）")
        } else {
            for (device in bonded) {
                bondLines.add("${safeName(device)}  [${safeAddress(device)}]")
                bondLines.add("  bond=${bondStateText(device.bondState)}")
                bondLines.add(
                    "  A2DP=${stateText(manager, device, BluetoothProfile.A2DP)} " +
                        "HEADSET=${stateText(manager, device, BluetoothProfile.HEADSET)} " +
                        "GATT=${stateText(manager, device, BluetoothProfile.GATT)}"
                )
                val leAudio = if (Build.VERSION.SDK_INT >= 33) {
                    stateText(manager, device, BluetoothProfile.LE_AUDIO)
                } else {
                    "n/a(API<33)"
                }
                bondLines.add("  LE_AUDIO=$leAudio  reflect=${reflectConnected(device)}")
            }
        }
        out["bondedDevices"] = bondLines.joinToString("\n")

        // 隐藏 API 的兜底结果：小米手表 / LE Audio 耳机常在这里才显示为 TRUE。
        val reflectLines = ArrayList<String>()
        for (device in bonded) {
            val connected = isConnectedReflect(device)
            val state = connectionStateReflect(device)
            if (connected == true || state == 10) {
                reflectLines.add(
                    "${safeName(device)} [${safeAddress(device)}]  " +
                        "isConnected=$connected  getConnectionState=$state"
                )
            }
        }
        out["reflectConnectedDevices"] = if (reflectLines.isEmpty()) {
            "（隐藏 API 也未发现连接中设备）"
        } else {
            reflectLines.joinToString("\n")
        }
        return out
    }

    /** 诊断专用：申请「附近设备」权限后 BLE 扫描 6 秒，返回带 RSSI 的设备。 */
    private fun scanNearby(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            pendingScanResult = result
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_SCAN), REQ_SCAN)
            return
        }
        doBleScan { lines -> result.success(lines) }
    }

    private fun doBleScan(onDone: (List<String>) -> Unit) {
        val adapter = getSystemService(BluetoothManager::class.java)?.adapter
        val scanner = try {
            adapter?.bluetoothLeScanner
        } catch (_: Throwable) {
            null
        }
        if (scanner == null) {
            onDone(listOf("（无 BLE 扫描器）"))
            return
        }

        val finished = java.util.concurrent.atomic.AtomicBoolean(false)
        fun finish(lines: List<String>) {
            if (finished.compareAndSet(false, true)) onDone(lines)
        }

        val found = LinkedHashMap<String, String>()
        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                val address = safeAddress(result.device) ?: return
                val name = safeName(result.device)
                found.putIfAbsent(
                    address,
                    "$name  [$address]  RSSI=${result.rssi}dBm"
                )
            }

            override fun onScanFailed(errorCode: Int) {
                finish(listOf("扫描失败 errorCode=$errorCode"))
            }
        }

        try {
            scanner.startScan(callback)
        } catch (e: Throwable) {
            finish(listOf("启动扫描失败: ${e.javaClass.simpleName}"))
            return
        }

        Handler(Looper.getMainLooper()).postDelayed({
            try {
                scanner.stopScan(callback)
            } catch (_: Throwable) {
            }
            finish(
                if (found.isEmpty()) listOf("（6 秒内未扫到设备）")
                else found.values.toList()
            )
        }, 6000)
    }

    private fun hasConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            checkSelfPermission(Manifest.permission.BLUETOOTH) ==
                PackageManager.PERMISSION_GRANTED
        }
    }

    private fun safeAddress(device: BluetoothDevice): String? = try {
        device.address.takeIf { it.isNotBlank() }
    } catch (_: Throwable) {
        null
    }

    private fun safeName(device: BluetoothDevice): String = try {
        device.name?.takeIf { it.isNotBlank() } ?: "(无名称)"
    } catch (_: Throwable) {
        "(读取失败)"
    }

    private fun bondStateText(state: Int): String = when (state) {
        BluetoothDevice.BOND_BONDED -> "BONDED 已配对"
        BluetoothDevice.BOND_BONDING -> "BONDING"
        BluetoothDevice.BOND_NONE -> "NONE 未配对"
        else -> "unknown($state)"
    }

    private fun stateText(
        manager: BluetoothManager,
        device: BluetoothDevice,
        profile: Int
    ): String = try {
        when (manager.getConnectionState(device, profile)) {
            BluetoothProfile.STATE_CONNECTED -> "CONNECTED"
            BluetoothProfile.STATE_CONNECTING -> "CONNECTING"
            BluetoothProfile.STATE_DISCONNECTED -> "disconnected"
            BluetoothProfile.STATE_DISCONNECTING -> "DISCONNECTING"
            else -> "?"
        }
    } catch (e: Throwable) {
        "n/a(${e.javaClass.simpleName})"
    }

    private fun isConnectedReflect(device: BluetoothDevice): Boolean? = try {
        val method = BluetoothDevice::class.java.getDeclaredMethod("isConnected")
        method.isAccessible = true
        method.invoke(device) as? Boolean
    } catch (_: Throwable) {
        null
    }

    /** 部分设备提供隐藏的 getConnectionState()，返回 10 = STATE_CONNECTED。 */
    private fun connectionStateReflect(device: BluetoothDevice): Int? = try {
        val method = BluetoothDevice::class.java.getDeclaredMethod("getConnectionState")
        method.isAccessible = true
        method.invoke(device) as? Int
    } catch (_: Throwable) {
        null
    }

    private fun reflectConnected(device: BluetoothDevice): String =
        when (val value = isConnectedReflect(device)) {
            true -> "TRUE"
            false -> "false"
            null -> "blocked"
        }
}
