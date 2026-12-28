package com.clinics.mobile

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Keeps the one secret of the app, the token that remembers this phone (D106), encrypted with an AES key that is
 * made in the Android key store and never leaves it. Backups are off for the app (AndroidManifest.xml).
 */
class SecretChannel(context: Context, messenger: BinaryMessenger) {
    private val store = context.applicationContext.getSharedPreferences("secret", Context.MODE_PRIVATE)

    init {
        MethodChannel(messenger, "clinics/secret").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "read" -> result.success(read())
                    "write" -> { write(call.arguments as String?); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                // A key lost with the phone's lock settings, or damaged data: forget it and ask for the code.
                store.edit().clear().apply()
                result.error("secret", null, null)
            }
        }
    }

    private fun key(): SecretKey {
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keys.getKey(ALIAS, null) as SecretKey?)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build())
        }.generateKey()
    }

    private fun write(value: String?) {
        if (value == null) {
            store.edit().clear().apply()
            return
        }
        val cipher = Cipher.getInstance(FORM).apply { init(Cipher.ENCRYPT_MODE, key()) }
        val sealed = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        store.edit()
            .putString("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .putString("value", Base64.encodeToString(sealed, Base64.NO_WRAP))
            .apply()
    }

    private fun read(): String? {
        val iv = store.getString("iv", null) ?: return null
        val value = store.getString("value", null) ?: return null
        val cipher = Cipher.getInstance(FORM).apply {
            init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, Base64.decode(iv, Base64.NO_WRAP)))
        }
        return String(cipher.doFinal(Base64.decode(value, Base64.NO_WRAP)), Charsets.UTF_8)
    }

    private companion object {
        const val ALIAS = "clinics.remember"
        const val FORM = "AES/GCM/NoPadding"
    }
}
