package com.maxai.ttfl.notifications

import android.content.Intent
import android.os.Build
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactContextBaseJavaModule
import com.facebook.react.bridge.ReactMethod

class MaxNotificationBridgeModule(
  private val context: ReactApplicationContext
) : ReactContextBaseJavaModule(context) {

  override fun getName(): String = "MaxNotificationBridge"

  @ReactMethod
  fun start(deviceId: String, sessionKey: String, expiresAt: String, promise: Promise) {
    try {
      require(deviceId.isNotBlank()) { "A registered MAX device ID is required." }
      require(sessionKey.length >= 32) { "The MAX device session key is invalid." }
      SecureDeviceSessionStore.save(context, deviceId, sessionKey, expiresAt)
      val intent = Intent(context, MaxNotificationService::class.java)
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        context.startForegroundService(intent)
      } else {
        context.startService(intent)
      }
      promise.resolve(true)
    } catch (error: Exception) {
      promise.reject("MAX_NOTIFICATION_START_FAILED", error)
    }
  }

  @ReactMethod
  fun stop(promise: Promise) {
    try {
      context.stopService(Intent(context, MaxNotificationService::class.java))
      promise.resolve(true)
    } catch (error: Exception) {
      promise.reject("MAX_NOTIFICATION_STOP_FAILED", error)
    }
  }

  @ReactMethod
  fun clear(promise: Promise) {
    try {
      context.stopService(Intent(context, MaxNotificationService::class.java))
      SecureDeviceSessionStore.clear(context)
      promise.resolve(true)
    } catch (error: Exception) {
      promise.reject("MAX_NOTIFICATION_CLEAR_FAILED", error)
    }
  }

  @ReactMethod
  fun setAppForeground(isForeground: Boolean, promise: Promise) {
    SecureDeviceSessionStore.runtimePreferences(context)
      .edit()
      .putBoolean("app_foreground", isForeground)
      .apply()
    promise.resolve(true)
  }
}
