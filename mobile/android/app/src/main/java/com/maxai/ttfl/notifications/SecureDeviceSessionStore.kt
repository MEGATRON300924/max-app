package com.maxai.ttfl.notifications

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

object SecureDeviceSessionStore {
  private const val SESSION_PREFS = "max_ai_notification_secure"
  private const val RUNTIME_PREFS = "max_ai_notification_runtime"
  private const val KEY_ALIAS = "com.maxai.ttfl.max-notification-session.v1"
  private const val IV_KEY = "session_iv"
  private const val DATA_KEY = "session_ciphertext"

  fun save(context: Context, deviceId: String, sessionKey: String, expiresAt: String) {
    val value = JSONObject()
      .put("deviceId", deviceId)
      .put("sessionKey", sessionKey)
      .put("expiresAt", expiresAt)
    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
    cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
    val ciphertext = cipher.doFinal(value.toString().toByteArray(StandardCharsets.UTF_8))
    context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
      .edit()
      .putString(IV_KEY, Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
      .putString(DATA_KEY, Base64.encodeToString(ciphertext, Base64.NO_WRAP))
      .apply()
  }

  fun read(context: Context): JSONObject? {
    val prefs = context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
    val encodedIv = prefs.getString(IV_KEY, null) ?: return null
    val encodedData = prefs.getString(DATA_KEY, null) ?: return null
    return try {
      val cipher = Cipher.getInstance("AES/GCM/NoPadding")
      val iv = Base64.decode(encodedIv, Base64.NO_WRAP)
      val ciphertext = Base64.decode(encodedData, Base64.NO_WRAP)
      cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(128, iv))
      JSONObject(String(cipher.doFinal(ciphertext), StandardCharsets.UTF_8))
    } catch (_: Exception) {
      clear(context)
      null
    }
  }

  fun clear(context: Context) {
    context.getSharedPreferences(SESSION_PREFS, Context.MODE_PRIVATE)
      .edit()
      .clear()
      .apply()
  }

  fun runtimePreferences(context: Context) =
    context.getSharedPreferences(RUNTIME_PREFS, Context.MODE_PRIVATE)

  private fun getOrCreateKey(): SecretKey {
    val keyStore = KeyStore.getInstance("AndroidKeyStore")
    keyStore.load(null)
    val existing = keyStore.getKey(KEY_ALIAS, null) as? SecretKey
    if (existing != null) return existing

    val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
    generator.init(
      KeyGenParameterSpec.Builder(
        KEY_ALIAS,
        KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
      )
        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
        .setRandomizedEncryptionRequired(true)
        .build()
    )
    return generator.generateKey()
  }
}
