package io.github.connormkelly48netizen.ark_survival

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity(), SensorEventListener, LocationListener {
    private val channel = "ark/navigation"
    private var aiBridge: AiBridge? = null
    private lateinit var lm: LocationManager
    private lateinit var sm: SensorManager
    private var fix: Location? = null
    private var heading: Double? = null
    private var requested = false
    private var active = false
    private var gpsError: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        KnowledgeBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        aiBridge = AiBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        sm = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    requested = true
                    if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
                        requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), 901)
                    }
                    startSensors()
                    result.success(null)
                }
                "stop" -> { requested = false; stopSensors(); result.success(null) }
                "status" -> {
                    val loc = fix
                    result.success(mapOf(
                        "permission" to (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED),
                        "gpsEnabled" to lm.isProviderEnabled(LocationManager.GPS_PROVIDER),
                        "heading" to heading, "error" to gpsError,
                        "lat" to loc?.latitude, "lon" to loc?.longitude,
                        "accuracy" to loc?.accuracy?.toDouble(), "time" to loc?.time,
                        "altitude" to if (loc?.hasAltitude() == true) loc.altitude else null
                    ))
                }
                else -> result.notImplemented()
            }
        }
    }
    private fun startSensors() {
        if (!requested) return
        stopSensors()
        gpsError = null
        sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_UI)
        }
        active = true
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
            try {
                if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                    fix = lm.getLastKnownLocation(LocationManager.GPS_PROVIDER)
                    lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, this, Looper.getMainLooper())
                }
            } catch (e: Exception) { gpsError = e.message }
        }
    }
    private fun stopSensors() {
        if (active) { lm.removeUpdates(this); sm.unregisterListener(this); active = false }
        heading = null
    }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 901) startSensors()
    }
    override fun onResume() { super.onResume(); if (::lm.isInitialized && requested) startSensors() }
    override fun onPause() { aiBridge?.stop(); if (::lm.isInitialized) stopSensors(); super.onPause() }
    override fun onLocationChanged(location: Location) { fix = location }
    override fun onProviderEnabled(provider: String) { if (requested) startSensors() }
    override fun onProviderDisabled(provider: String) { fix = null }
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
    override fun onSensorChanged(event: SensorEvent) {
        val matrix = FloatArray(9)
        val angles = FloatArray(3)
        SensorManager.getRotationMatrixFromVector(matrix, event.values)
        SensorManager.getOrientation(matrix, angles)
        heading = (Math.toDegrees(angles[0].toDouble()) + 360) % 360
    }
    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) { if (accuracy == SensorManager.SENSOR_STATUS_UNRELIABLE) heading = null }
}
