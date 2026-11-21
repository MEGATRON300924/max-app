package com.maxai.ttfl.notifications

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.IBinder
import android.util.Log
import com.maxai.ttfl.MainActivity
import com.maxai.ttfl.R
import org.json.JSONObject
import java.io.BufferedReader
import java.io.IOException
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.nio.charset.StandardCharsets

class MaxNotificationService : Service() {
  @Volatile private var running = false
  @Volatile private var activeConnection: HttpURLConnection? = null
  private var worker: Thread? = null

  override fun onCreate() {
    super.onCreate()
    createNotificationChannels()
  }

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    val session = SecureDeviceSessionStore.read(this)
    if (session == null) {
      stopSelf(startId)
      return START_NOT_STICKY
    }

    val foreground = buildServiceNotification("Connecting to MAX notifications…")
    if (Build.VERSION.SDK_INT >= 34) {
      startForeground(
        SERVICE_NOTIFICATION_ID,
        foreground,
        ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
      )
    } else {
      startForeground(SERVICE_NOTIFICATION_ID, foreground)
    }

    if (worker?.isAlive != true) {
      running = true
      worker = Thread({ connectLoop() }, "MAX-Notification-Stream").apply {
        isDaemon = true
        start()
      }
    }
    return START_STICKY
  }

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onDestroy() {
    running = false
    activeConnection?.disconnect()
    worker?.interrupt()
    worker = null
    super.onDestroy()
  }

  private fun connectLoop() {
    var retryDelay = INITIAL_RETRY_MS
    while (running && !Thread.currentThread().isInterrupted) {
      try {
        val session = SecureDeviceSessionStore.read(this)
          ?: throw IOException("MAX notification session is unavailable.")
        val deviceId = session.optString("deviceId")
        val sessionKey = session.optString("sessionKey")
        if (deviceId.isBlank() || sessionKey.isBlank()) {
          throw IOException("MAX notification session is incomplete.")
        }

        val cursorPrefs = getSharedPreferences(CURSOR_PREFS, Context.MODE_PRIVATE)
        val after = cursorPrefs.getString("after", null) ?: java.time.Instant.now().toString()
        val afterId = cursorPrefs.getString("after_id", null)
        val query = StringBuilder("?after=")
          .append(URLEncoder.encode(after, "UTF-8"))
        if (!afterId.isNullOrBlank()) {
          query.append("&after_id=").append(URLEncoder.encode(afterId, "UTF-8"))
        }

        val connection = (URL(EVENTS_URL + query).openConnection() as HttpURLConnection).apply {
          requestMethod = "GET"
          connectTimeout = CONNECT_TIMEOUT_MS
          readTimeout = READ_TIMEOUT_MS
          setRequestProperty("Accept", "text/event-stream")
          setRequestProperty("Cache-Control", "no-cache")
          setRequestProperty("X-MAX-Device-ID", deviceId)
          setRequestProperty("X-MAX-Device-Session", sessionKey)
        }
        activeConnection = connection
        val status = connection.responseCode
        if (status == 401 || status == 403) {
          updateServiceNotification("Open MAX AI to reconnect notifications.")
          running = false
          stopSelf()
          return
        }
        if (status != HttpURLConnection.HTTP_OK) {
          throw IOException("MAX notification stream returned HTTP $status.")
        }

        updateServiceNotification("Connected to MAX notifications")
        retryDelay = INITIAL_RETRY_MS
        BufferedReader(InputStreamReader(connection.inputStream, StandardCharsets.UTF_8)).use { reader ->
          var eventName = "message"
          val data = StringBuilder()
          while (running && !Thread.currentThread().isInterrupted) {
            val line = reader.readLine() ?: break
            when {
              line.startsWith("event:") -> eventName = line.substringAfter("event:").trim()
              line.startsWith("data:") -> {
                if (data.isNotEmpty()) data.append('\n')
                data.append(line.substringAfter("data:").trimStart())
              }
              line.isEmpty() -> {
                if (data.isNotEmpty()) {
                  handleEvent(eventName, data.toString())
                  data.setLength(0)
                }
                eventName = "message"
              }
            }
          }
        }
      } catch (error: Exception) {
        if (running && error !is InterruptedException) {
          Log.w(TAG, "MAX notification stream disconnected; retrying.", error)
          updateServiceNotification(
            if (hasNetwork()) "Reconnecting to MAX notifications…" else "Waiting for internet connection…"
          )
        }
      } finally {
        activeConnection?.disconnect()
        activeConnection = null
      }

      if (running) {
        try {
          Thread.sleep(retryDelay)
        } catch (_: InterruptedException) {
          Thread.currentThread().interrupt()
          break
        }
        retryDelay = (retryDelay * 2).coerceAtMost(MAX_RETRY_MS)
      }
    }
  }

  private fun handleEvent(eventName: String, rawData: String) {
    val event = try {
      JSONObject(rawData)
    } catch (_: Exception) {
      return
    }

    val eventId = event.optString("id")
    val createdAt = event.optString("createdAt")
    if (createdAt.isNotBlank()) {
      getSharedPreferences(CURSOR_PREFS, Context.MODE_PRIVATE)
        .edit()
        .putString("after", createdAt)
        .putString("after_id", eventId)
        .apply()
    }

    val type = event.optString("eventType", eventName).uppercase()
    if (type !in DISPLAYABLE_EVENT_TYPES) return

    val foreground = SecureDeviceSessionStore.runtimePreferences(this)
      .getBoolean("app_foreground", true)
    if (foreground) return

    val payload = event.optJSONObject("payload") ?: JSONObject()
    val title = payload.optString("title").takeIf { it.isNotBlank() } ?: defaultTitle(type)
    val body = (payload.optString("body").ifBlank { payload.optString("message") })
      .ifBlank { "You have a new MAX update." }
      .take(240)
    showEventNotification(eventId.ifBlank { "$type-$createdAt" }, title, body, type)
  }

  private fun defaultTitle(type: String): String = when (type) {
    "SECURITY_ALERT" -> "MAX security alert"
    "ANNOUNCEMENT", "BROADCAST" -> "MAX announcement"
    "DEVICE_CHANGED" -> "MAX device update"
    "SUBSCRIPTION_UPDATED" -> "MAX subscription update"
    "AUTOMATION_EVENT" -> "MAX automation update"
    else -> "MAX AI update"
  }

  private fun showEventNotification(eventId: String, title: String, body: String, type: String) {
    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    val notification = Notification.Builder(this, EVENT_CHANNEL_ID)
      .setSmallIcon(R.drawable.ic_stat_max)
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(Notification.BigTextStyle().bigText(body))
      .setAutoCancel(true)
      .setColor(0xFF6AA9FF.toInt())
      .setContentIntent(openAppPendingIntent(eventId, type))
      .build()
    manager.notify(eventId.hashCode(), notification)
  }

  private fun openAppPendingIntent(eventId: String, type: String): PendingIntent {
    val intent = Intent(this, MainActivity::class.java).apply {
      flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
      putExtra("max_notification_event_id", eventId)
      putExtra("max_notification_event_type", type)
    }
    return PendingIntent.getActivity(
      this,
      eventId.hashCode(),
      intent,
      PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
  }

  private fun buildServiceNotification(message: String): Notification {
    return Notification.Builder(this, SERVICE_CHANNEL_ID)
      .setSmallIcon(R.drawable.ic_stat_max)
      .setContentTitle("MAX AI background notifications")
      .setContentText(message)
      .setOngoing(true)
      .setCategory(Notification.CATEGORY_SERVICE)
      .setContentIntent(openAppPendingIntent("service", "SERVICE"))
      .build()
  }

  private fun updateServiceNotification(message: String) {
    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    manager.notify(SERVICE_NOTIFICATION_ID, buildServiceNotification(message))
  }

  private fun createNotificationChannels() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    manager.createNotificationChannel(
      NotificationChannel(SERVICE_CHANNEL_ID, "MAX background connection", NotificationManager.IMPORTANCE_LOW)
    )
    manager.createNotificationChannel(
      NotificationChannel(EVENT_CHANNEL_ID, "MAX updates", NotificationManager.IMPORTANCE_DEFAULT)
    )
  }

  private fun hasNetwork(): Boolean {
    val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    val network = manager.activeNetwork ?: return false
    val capabilities = manager.getNetworkCapabilities(network) ?: return false
    return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
  }

  companion object {
    private const val TAG = "MaxNotificationService"
    private const val EVENTS_URL = "https://max-backend-z0ee.onrender.com/api/v1/events/device-stream"
    private const val SERVICE_CHANNEL_ID = "max_background_connection"
    private const val EVENT_CHANNEL_ID = "max_updates"
    private const val SERVICE_NOTIFICATION_ID = 7401
    private const val CURSOR_PREFS = "max_ai_notification_cursor"
    private const val CONNECT_TIMEOUT_MS = 15_000
    private const val READ_TIMEOUT_MS = 45_000
    private const val INITIAL_RETRY_MS = 2_000L
    private const val MAX_RETRY_MS = 60_000L
    private val DISPLAYABLE_EVENT_TYPES = setOf(
      "NOTIFICATION",
      "SECURITY_ALERT",
      "ANNOUNCEMENT",
      "BROADCAST",
      "AUTOMATION_EVENT",
      "DEVICE_CHANGED",
      "ACCOUNT_UPDATED",
      "SUBSCRIPTION_UPDATED"
    )
  }
}
