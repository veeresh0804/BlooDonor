package com.bloodonor.bloodonor

import android.Manifest.permission.ACCESS_COARSE_LOCATION
import android.Manifest.permission.ACCESS_FINE_LOCATION
import android.content.pm.PackageManager.PERMISSION_GRANTED
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val locationManager by lazy { getSystemService(LocationManager::class.java) }
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { failLocation("location_timeout") }
    private var channel: MethodChannel? = null
    private var pendingLocation: MethodChannel.Result? = null
    private var listener: LocationListener? = null
    private var permissionPending = false
    private var started = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.bloodonor.bloodonor/device_location",
        ).also { locationChannel ->
            locationChannel.setMethodCallHandler { call, result ->
                if (call.method == "readCurrentLocation") readLocation(result)
                else result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        failLocation("inactive")
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStart() {
        super.onStart()
        started = true
    }

    override fun onStop() {
        started = false
        failLocation("inactive")
        super.onStop()
    }

    private fun readLocation(result: MethodChannel.Result) {
        if (!started || isFinishing) {
            result.error("inactive", null, null)
            return
        }
        if (pendingLocation != null || permissionPending) {
            result.error("busy", null, null)
            return
        }

        pendingLocation = result
        handler.postDelayed(timeout, 20_000L)
        if (hasLocationPermission()) {
            startLocationUpdates()
        } else {
            permissionPending = true
            requestPermissions(
                arrayOf(ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION),
                LOCATION_PERMISSION_REQUEST,
            )
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != LOCATION_PERMISSION_REQUEST) return
        permissionPending = false
        if (pendingLocation == null) return
        if (hasLocationPermission()) startLocationUpdates()
        else failLocation("permission_denied")
    }

    private fun hasLocationPermission(): Boolean =
        checkSelfPermission(ACCESS_COARSE_LOCATION) == PERMISSION_GRANTED ||
            checkSelfPermission(ACCESS_FINE_LOCATION) == PERMISSION_GRANTED

    private fun startLocationUpdates() {
        val manager = locationManager
        if (manager == null) {
            failLocation("location_disabled")
            return
        }
        val providers = mutableSetOf(LocationManager.NETWORK_PROVIDER)
        if (checkSelfPermission(ACCESS_FINE_LOCATION) == PERMISSION_GRANTED) {
            providers.add(LocationManager.GPS_PROVIDER)
        }
        providers.retainAll(manager.getProviders(true).toSet())
        if (providers.isEmpty()) {
            failLocation("location_disabled")
            return
        }

        val updates = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                if (listener !== this) return
                val age = SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos
                if (age !in 0L..30_000_000_000L || !location.hasAccuracy()) return
                takeLocationResult()?.success(
                    mapOf("latitude" to location.latitude, "longitude" to location.longitude),
                )
            }

            override fun onProviderDisabled(provider: String) {
                if (listener !== this) return
                providers.remove(provider)
                if (providers.isEmpty()) failLocation("location_disabled")
            }

            // Older Android releases require these callbacks to be implemented.
            override fun onProviderEnabled(provider: String) = Unit
            @Deprecated("Required for older Android releases")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
        }
        listener = updates
        try {
            for (provider in providers) {
                manager.requestLocationUpdates(provider, 0L, 0f, updates, Looper.getMainLooper())
            }
        } catch (_: SecurityException) {
            failLocation("permission_denied")
        } catch (_: IllegalArgumentException) {
            failLocation("location_disabled")
        }
    }

    private fun failLocation(code: String) {
        takeLocationResult()?.error(code, null, null)
    }

    private fun takeLocationResult(): MethodChannel.Result? {
        val result = pendingLocation
        pendingLocation = null
        handler.removeCallbacks(timeout)
        val updates = listener
        listener = null
        if (updates != null) {
            // The user can revoke location access while a fix is pending.
            try {
                locationManager?.removeUpdates(updates)
            } catch (_: SecurityException) {
                // Android also stops delivery when permission is revoked.
            }
        }
        return result
    }

    private companion object {
        const val LOCATION_PERMISSION_REQUEST = 2871
    }
}
