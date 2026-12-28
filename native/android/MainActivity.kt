package com.aether.audio.hoco_ew85

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var bridge: JieliAndroidBleBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = JieliAndroidBleBridge(this, flutterEngine)
    }

    override fun onDestroy() {
        bridge?.dispose()
        super.onDestroy()
    }
}

class JieliAndroidBleBridge(
    private val context: Context,
    flutterEngine: FlutterEngine,
) : EventChannel.StreamHandler {

    private val methodChannel =
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.aether.audio/ble")
    private val eventChannel =
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.aether.audio/ble_events")

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val btManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
    private val btAdapter: BluetoothAdapter? = btManager.adapter

    private var eventSink: EventChannel.EventSink? = null
    private var leScanner: BluetoothLeScanner? = null
    private var scanCallback: ScanCallback? = null

    private var activeGatt: BluetoothGatt? = null
    private var writeChar: BluetoothGattCharacteristic? = null
    private var notifyChar: BluetoothGattCharacteristic? = null
    private var sppSocket: BluetoothSocket? = null
    private var sppOut: OutputStream? = null
    @Volatile
    private var sppRunning = false

    companion object {
        private val CCCD_UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
        private val SPP_UUID = UUID.fromString("00001101-0000-1000-8000-00805f9b34fb")
    }

    init {
        eventChannel.setStreamHandler(this)
        methodChannel.setMethodCallHandler(::onMethodCall)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun emit(map: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(map)
        }
    }

    private fun hasScanPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_SCAN) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) ==
                PackageManager.PERMISSION_GRANTED
        }
    }

    private fun hasConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getAdapterState" -> {
                val adapter = btAdapter
                val state = when {
                    adapter == null -> "unsupported"
                    adapter.isEnabled -> "on"
                    else -> "off"
                }
                result.success(state)
            }
            "getAudioRouteName" -> {
                queryActiveAudioDevice { dev ->
                    result.success(dev?.name)
                }
            }
            "getActiveAudioDevice" -> {
                queryActiveAudioDevice { dev ->
                    if (dev != null) {
                        result.success(mapOf("id" to dev.address, "name" to (dev.name ?: "")))
                    } else {
                        result.success(null)
                    }
                }
            }
            "startScan" -> {
                startScan()
                result.success(true)
            }
            "stopScan" -> {
                stopScan()
                result.success(true)
            }
            "connect" -> {
                val id = call.argument<String>("id")
                if (id == null) {
                    result.error("INVALID_ARGS", "Missing id", null)
                } else {
                    connect(id)
                    result.success(true)
                }
            }
            "pair" -> {
                val id = call.argument<String>("id")
                if (id == null) {
                    result.error("INVALID_ARGS", "Missing id", null)
                } else {
                    pairAndConnect(id)
                    result.success(true)
                }
            }
            "disconnect" -> {
                disconnect()
                result.success(true)
            }
            "write" -> {
                val bytes = call.argument<List<Int>>("bytes")
                if (bytes == null) {
                    result.error("INVALID_ARGS", "Missing bytes", null)
                } else {
                    writeBytes(bytes.map { (it and 0xFF).toByte() }.toByteArray(), result)
                }
            }
            else -> result.notImplemented()
        }
    }

    @SuppressLint("MissingPermission")
    private fun queryActiveAudioDevice(callback: (BluetoothDevice?) -> Unit) {
        val adapter = btAdapter
        if (adapter == null || !adapter.isEnabled || !hasConnectPermission()) {
            callback(null)
            return
        }
        try {
            adapter.getProfileProxy(context, object : BluetoothProfile.ServiceListener {
                override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
                    val active = try {
                        proxy.connectedDevices.firstOrNull()
                    } catch (_: Exception) {
                        null
                    }
                    adapter.closeProfileProxy(profile, proxy)
                    if (active != null) {
                        callback(active)
                    } else {
                        adapter.getProfileProxy(context, object : BluetoothProfile.ServiceListener {
                            override fun onServiceConnected(p2: Int, proxy2: BluetoothProfile) {
                                val hfp = try {
                                    proxy2.connectedDevices.firstOrNull()
                                } catch (_: Exception) {
                                    null
                                }
                                adapter.closeProfileProxy(p2, proxy2)
                                callback(hfp)
                            }
                            override fun onServiceDisconnected(p2: Int) {}
                        }, BluetoothProfile.HEADSET)
                    }
                }

                override fun onServiceDisconnected(profile: Int) {}
            }, BluetoothProfile.A2DP)
        } catch (_: Exception) {
            callback(null)
        }
    }

    @SuppressLint("MissingPermission")
    private fun startScan() {
        val adapter = btAdapter ?: return
        if (!adapter.isEnabled) return

        // 0. Emit active A2DP / HFP audio device immediately
        queryActiveAudioDevice { dev ->
            if (dev != null) {
                emit(
                    mapOf(
                        "type" to "deviceFound",
                        "id" to dev.address,
                        "name" to (dev.name ?: ""),
                        "rssi" to -35,
                        "paired" to true,
                        "isActiveAudio" to true,
                        "mfgCompanyId" to 0,
                        "mfgBytes" to emptyList<Int>(),
                        "serviceUuids" to emptyList<String>(),
                    )
                )
            }
        }

        // 1. Emit bonded devices immediately (Classic + Dual-mode + BLE)
        if (hasConnectPermission()) {
            try {
                for (dev in adapter.bondedDevices) {
                    emit(
                        mapOf(
                            "type" to "deviceFound",
                            "id" to dev.address,
                            "name" to (dev.name ?: ""),
                            "rssi" to -42,
                            "paired" to true,
                            "mfgCompanyId" to 0,
                            "mfgBytes" to emptyList<Int>(),
                            "serviceUuids" to emptyList<String>(),
                        )
                    )
                }
            } catch (_: Exception) {
            }
        }

        // 2. Start BLE LE Scan
        if (!hasScanPermission()) return
        stopScan()
        leScanner = adapter.bluetoothLeScanner ?: return
        val cb = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                val dev = result.device ?: return
                val rec = result.scanRecord
                val name = rec?.deviceName ?: (if (hasConnectPermission()) dev.name else null) ?: ""
                var mfgCompanyId = 0
                var mfgBytes = emptyList<Int>()
                val mfgData = rec?.manufacturerSpecificData
                if (mfgData != null && mfgData.size() > 0) {
                    mfgCompanyId = mfgData.keyAt(0)
                    mfgBytes = mfgData.valueAt(0).map { it.toInt() and 0xFF }
                }
                val uuids = rec?.serviceUuids?.map { it.uuid.toString() } ?: emptyList()

                emit(
                    mapOf(
                        "type" to "deviceFound",
                        "id" to dev.address,
                        "name" to name,
                        "rssi" to result.rssi,
                        "paired" to (if (hasConnectPermission()) dev.bondState == BluetoothDevice.BOND_BONDED else false),
                        "mfgCompanyId" to mfgCompanyId,
                        "mfgBytes" to mfgBytes,
                        "serviceUuids" to uuids,
                    )
                )
            }
        }
        scanCallback = cb
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()
        leScanner?.startScan(null, settings, cb)
    }

    @SuppressLint("MissingPermission")
    private fun stopScan() {
        val cb = scanCallback ?: return
        scanCallback = null
        if (hasScanPermission()) {
            try {
                leScanner?.stopScan(cb)
            } catch (_: Exception) {
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun pairAndConnect(id: String) {
        val adapter = btAdapter ?: return
        if (!hasConnectPermission()) return
        val dev = adapter.getRemoteDevice(id)
        if (dev.bondState == BluetoothDevice.BOND_NONE) {
            try {
                dev.createBond()
            } catch (_: Exception) {
            }
        }
        connect(id)
    }

    @SuppressLint("MissingPermission")
    private fun connect(id: String) {
        val adapter = btAdapter ?: return
        if (!hasConnectPermission()) {
            emit(mapOf("type" to "error", "message" to "Thiếu quyền BLUETOOTH_CONNECT"))
            return
        }
        stopScan()
        disconnect()

        val dev = adapter.getRemoteDevice(id)
        activeGatt = dev.connectGatt(context, false, object : BluetoothGattCallback() {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                if (newState == BluetoothProfile.STATE_CONNECTED && status == BluetoothGatt.GATT_SUCCESS) {
                    if (!gatt.requestMtu(512)) {
                        gatt.discoverServices()
                    }
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                    if (writeChar == null && dev.bondState == BluetoothDevice.BOND_BONDED) {
                        // Fallback to Classic Bluetooth SPP (0x1101) for bonded dual-mode JieLi earbuds
                        gatt.close()
                        activeGatt = null
                        connectViaSpp(dev)
                    } else {
                        gatt.close()
                        if (activeGatt == gatt) activeGatt = null
                        emit(mapOf("type" to "disconnected", "message" to "GATT status=$status"))
                    }
                }
            }

            override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
                gatt.discoverServices()
            }

            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    if (dev.bondState == BluetoothDevice.BOND_BONDED) {
                        gatt.close()
                        activeGatt = null
                        connectViaSpp(dev)
                    } else {
                        emit(mapOf("type" to "error", "message" to "discoverServices failed: $status"))
                    }
                    return
                }
                finalizeGatt(gatt, dev)
            }

            @Deprecated("Deprecated in API 33")
            override fun onCharacteristicChanged(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
            ) {
                val data = characteristic.value ?: return
                emit(mapOf("type" to "data", "bytes" to data.map { it.toInt() and 0xFF }))
            }

            override fun onCharacteristicChanged(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                value: ByteArray,
            ) {
                emit(mapOf("type" to "data", "bytes" to value.map { it.toInt() and 0xFF }))
            }
        }, BluetoothDevice.TRANSPORT_AUTO)
    }

    @SuppressLint("MissingPermission")
    private fun finalizeGatt(gatt: BluetoothGatt, dev: BluetoothDevice) {
        val services = gatt.services ?: emptyList()
        var w: BluetoothGattCharacteristic? = null
        var n: BluetoothGattCharacteristic? = null
        val svcList = services.map { s ->
            "${s.uuid}[${s.characteristics.joinToString(",") { it.uuid.toString() }}]"
        }

        for (s in services) {
            if (s.uuid.toString().lowercase().contains("ae00")) {
                for (c in s.characteristics) {
                    val cu = c.uuid.toString().lowercase()
                    if (cu.contains("ae01")) w = c
                    if (cu.contains("ae02")) n = c
                }
            }
        }

        if (w == null || n == null) {
            val preferred = listOf("ae30", "fe00", "ff00", "ffe0", "fd00")
            for (s in services) {
                val su = s.uuid.toString().lowercase()
                if (preferred.any { su.contains(it) }) {
                    for (c in s.characteristics) {
                        val p = c.properties
                        if (w == null && ((p and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0 ||
                                (p and BluetoothGattCharacteristic.PROPERTY_WRITE) != 0)) {
                            w = c
                        }
                        if (n == null && ((p and BluetoothGattCharacteristic.PROPERTY_NOTIFY) != 0 ||
                                (p and BluetoothGattCharacteristic.PROPERTY_INDICATE) != 0)) {
                            n = c
                        }
                    }
                    if (w != null && n != null) break
                }
            }
        }

        if (w == null || n == null) {
            if (dev.bondState == BluetoothDevice.BOND_BONDED) {
                gatt.close()
                activeGatt = null
                connectViaSpp(dev)
                return
            }
            emit(
                mapOf(
                    "type" to "error",
                    "message" to "Không tìm thấy kênh điều khiển BLE (AE00). Services: ${svcList.joinToString("; ")}",
                )
            )
            gatt.disconnect()
            return
        }

        writeChar = w
        notifyChar = n
        gatt.setCharacteristicNotification(n, true)
        val desc = n.getDescriptor(CCCD_UUID)
        if (desc != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                gatt.writeDescriptor(desc, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
            } else {
                @Suppress("DEPRECATION")
                desc.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                @Suppress("DEPRECATION")
                gatt.writeDescriptor(desc)
            }
        }

        emit(
            mapOf(
                "type" to "connected",
                "id" to dev.address,
                "name" to (dev.name ?: ""),
                "transport" to "BLE/GATT",
                "services" to svcList,
            )
        )
    }

    @SuppressLint("MissingPermission")
    private fun connectViaSpp(dev: BluetoothDevice) {
        ioExecutor.execute {
            try {
                val sock = dev.createRfcommSocketToServiceRecord(SPP_UUID)
                sock.connect()
                sppSocket = sock
                sppOut = sock.outputStream
                sppRunning = true

                emit(
                    mapOf(
                        "type" to "connected",
                        "id" to dev.address,
                        "name" to (dev.name ?: ""),
                        "transport" to "Classic/SPP",
                        "services" to listOf("SPP 00001101"),
                    )
                )

                val input: InputStream = sock.inputStream
                val buf = ByteArray(1024)
                while (sppRunning) {
                    val len = input.read(buf)
                    if (len <= 0) break
                    val list = (0 until len).map { buf[it].toInt() and 0xFF }
                    emit(mapOf("type" to "data", "bytes" to list))
                }
            } catch (e: Exception) {
                emit(mapOf("type" to "error", "message" to "SPP failed: ${e.message}"))
            } finally {
                sppRunning = false
                try {
                    sppSocket?.close()
                } catch (_: Exception) {
                }
                sppSocket = null
                sppOut = null
                emit(mapOf("type" to "disconnected", "message" to "SPP closed"))
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun writeBytes(bytes: ByteArray, result: MethodChannel.Result) {
        val out = sppOut
        if (out != null && sppRunning) {
            ioExecutor.execute {
                try {
                    out.write(bytes)
                    out.flush()
                    mainHandler.post { result.success(true) }
                } catch (e: Exception) {
                    mainHandler.post { result.error("WRITE_ERR", e.message, null) }
                }
            }
            return
        }

        val gatt = activeGatt
        val wc = writeChar
        if (gatt == null || wc == null) {
            result.error("NOT_CONNECTED", "Chưa kết nối GATT/SPP", null)
            return
        }
        val writeType =
            if ((wc.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0) {
                BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
            } else {
                BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
            }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            gatt.writeCharacteristic(wc, bytes, writeType)
        } else {
            @Suppress("DEPRECATION")
            wc.writeType = writeType
            @Suppress("DEPRECATION")
            wc.value = bytes
            @Suppress("DEPRECATION")
            gatt.writeCharacteristic(wc)
        }
        result.success(true)
    }

    @SuppressLint("MissingPermission")
    private fun disconnect() {
        sppRunning = false
        try {
            sppSocket?.close()
        } catch (_: Exception) {
        }
        sppSocket = null
        sppOut = null

        try {
            activeGatt?.disconnect()
            activeGatt?.close()
        } catch (_: Exception) {
        }
        activeGatt = null
        writeChar = null
        notifyChar = null
    }

    fun dispose() {
        stopScan()
        disconnect()
        ioExecutor.shutdownNow()
    }
}
