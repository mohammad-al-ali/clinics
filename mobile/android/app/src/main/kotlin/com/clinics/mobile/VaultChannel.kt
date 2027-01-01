package com.clinics.mobile

import android.annotation.TargetApi
import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import java.security.SecureRandom
import java.util.Date
import java.util.concurrent.Executors
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Keeps the key of the phone's copy of the clinic (docs/OFFLINE_SYNC.md). The key is random and is stored only wrapped:
 * by the account's PIN together with a key that never leaves the phone's key store, by a fingerprint when the person
 * turned that on, and for the time the app may stay unlocked. The key and the PIN are never written or logged.
 */
class VaultChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val store: SharedPreferences =
        activity.applicationContext.getSharedPreferences("vault", Context.MODE_PRIVATE)
    private val work = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "clinics/vault")
    private var prompt: CancellationSignal? = null

    private class Refused(val code: String, val details: Any? = null) : Exception()

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "biometricOn" -> biometricOn(call, result)
                "openBiometric" -> openBiometric(call, result)
                "stopBiometric" -> { prompt?.cancel(); result.success(null) }
                else -> run(result) { answer(call) }
            }
        }
    }

    fun close() {
        prompt?.cancel()
        channel.setMethodCallHandler(null)
        work.shutdown()
    }

    /** Deriving a key from a PIN takes a moment on purpose, so none of this runs on the screen's thread. */
    private fun run(result: MethodChannel.Result, block: () -> Any?) {
        work.execute {
            val reply: () -> Unit = try {
                val value = block()
                ({ if (value === MISSING) result.notImplemented() else result.success(value) })
            } catch (refused: Refused) {
                ({ result.error(refused.code, null, refused.details) })
            } catch (_: Exception) {
                ({ result.error("vault", null, null) })
            }
            main.post(reply)
        }
    }

    private fun answer(call: MethodCall): Any? = when (call.method) {
        "status" -> status()
        "create" -> create(call.argument<String>("pin")!!, call.argument<String>("owner")!!)
        "changePin" -> { wrap(bytes(call.argument<String>("key")!!), call.argument<String>("pin")!!); null }
        "open" -> open(call.argument<String>("pin")!!, call.argument<Boolean>("trusted") == true)
        "hold" -> { hold(call.argument<String>("key"), (call.argument<Number>("minutes") ?: 0).toLong()); null }
        "openHeld" -> openHeld()
        // How many changes exist only here, so nothing erases them unasked while the copy is closed. Not a secret.
        "note" -> { store.edit().putInt("unsent", (call.argument<Number>("unsent") ?: 0).toInt()).commit(); null }
        "biometricOff" -> { dropBiometric(); null }
        "wipe" -> { wipe(); null }
        else -> MISSING
    }

    private fun status(): Map<String, Any?> {
        val owner = try {
            sealed("owner")?.let { String(plain(key(OWN), it), Charsets.UTF_8) }
        } catch (_: Exception) {
            // The phone lost its own key, so nothing can open the copy again: the next sign-in makes another.
            wipe()
            null
        }
        return mapOf(
            // Older phones cannot derive a strong key from the PIN, so they keep no copy.
            "supported" to (Build.VERSION.SDK_INT >= 26),
            "exists" to store.contains("pin"),
            "owner" to owner,
            "biometric" to (store.contains("finger") && canUseBiometric()),
            "canBiometric" to canUseBiometric(),
            "wait" to waiting(),
            "wrong" to store.getInt("wrong", 0),
            "unsent" to store.getInt("unsent", 0),
        )
    }

    // The PIN.

    private fun create(pin: String, owner: String): String {
        wipe()
        val fresh = ByteArray(32).also { SecureRandom().nextBytes(it) }
        wrap(fresh, pin)
        if (!store.edit().putString("owner", seal(key(OWN), owner.toByteArray(Charsets.UTF_8))).commit()) {
            throw Refused("vault")
        }
        return hex(fresh)
    }

    /** Puts the key behind [pin], in place of the PIN before it. */
    private fun wrap(open: ByteArray, pin: String) {
        val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
        val inner = seal(derived(pin, salt), open)
        val kept = store.edit()
            .putString("salt", encode(salt))
            .putString("pin", seal(key(OWN), inner.toByteArray(Charsets.UTF_8)))
            .commit()
        if (!kept) throw Refused("vault")
    }

    /** [trusted] is set once the server has accepted this PIN: a wrong one is then a changed PIN, not a guess. */
    private fun open(pin: String, trusted: Boolean): String {
        val kept = sealed("pin") ?: throw Refused("missing")
        val salt = decode(store.getString("salt", null) ?: throw Refused("missing"))
        val wrong = store.getInt("wrong", 0)
        if (!trusted) {
            val wait = waiting()
            if (wait > 0) throw Refused("wait", mapOf("wait" to wait, "wrong" to wrong))
            // Counted before it is checked, so closing the app in between does not give a free guess.
            if (!store.edit().putInt("wrong", wrong + 1).putLong("wrongAt", System.currentTimeMillis()).commit()) {
                throw Refused("vault")
            }
        }
        val opened = try {
            plain(derived(pin, salt), String(plain(key(OWN), kept), Charsets.UTF_8))
        } catch (_: AEADBadTagException) {
            if (trusted) throw Refused("wrong", mapOf("wait" to 0L, "wrong" to wrong))
            if (wrong + 1 >= MOST) {
                wipe()
                throw Refused("wiped")
            }
            throw Refused("wrong", mapOf("wait" to waiting(), "wrong" to wrong + 1))
        }
        store.edit().remove("wrong").remove("wrongAt").commit()
        return hex(opened)
    }

    /** Seconds until another PIN may be tried. A clock set back starts the wait again. */
    private fun waiting(): Long {
        val delay = when (val wrong = store.getInt("wrong", 0)) {
            in 0..2 -> return 0
            3, 4 -> 30L
            5 -> 60L
            6 -> 300L
            7 -> 900L
            else -> if (wrong < MOST) 1800L else return 0
        }
        val since = (System.currentTimeMillis() - store.getLong("wrongAt", 0)) / 1000
        return if (since < 0) {
            store.edit().putLong("wrongAt", System.currentTimeMillis()).commit()
            delay
        } else maxOf(0, delay - since)
    }

    private fun derived(pin: String, salt: ByteArray): SecretKey {
        val spec = PBEKeySpec(pin.toCharArray(), salt, ROUNDS, 256)
        try {
            return SecretKeySpec(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded, "AES")
        } finally {
            spec.clearPassword()
        }
    }

    // The time the app may be left without the code being asked again (D106).

    private fun hold(open: String?, minutes: Long) {
        store.edit().remove("held").remove("heldAt").remove("heldUntil").commit()
        keys().deleteEntry(HELD)
        if (open == null || minutes <= 0) return
        val now = System.currentTimeMillis()
        val until = now + minutes * 60_000
        val held = make(HELD) { setKeyValidityEnd(Date(until)) }
        store.edit().putString("held", seal(held, bytes(open))).putLong("heldAt", now).putLong("heldUntil", until).commit()
    }

    private fun openHeld(): String? {
        val kept = store.getString("held", null) ?: return null
        val now = System.currentTimeMillis()
        val live = now in store.getLong("heldAt", 0)..store.getLong("heldUntil", 0)
        val opened: String? = try {
            if (live) (keys().getKey(HELD, null) as SecretKey?)?.let { hex(plain(it, kept)) } else null
        } catch (_: Exception) {
            null
        }
        if (opened == null) hold(null, 0)
        return opened
    }

    // The fingerprint or face, through Android's own window. The key it opens is lost when a new one is enrolled.

    private fun canUseBiometric(): Boolean = when {
        Build.VERSION.SDK_INT >= 30 -> activity.getSystemService(BiometricManager::class.java)
            ?.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS
        Build.VERSION.SDK_INT == 29 -> @Suppress("DEPRECATION")
            (activity.getSystemService(BiometricManager::class.java)?.canAuthenticate() == BiometricManager.BIOMETRIC_SUCCESS)
        // Android 9 does not say whether a finger is enrolled; turning it on fails when none is.
        Build.VERSION.SDK_INT == 28 -> activity.packageManager.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT) &&
            activity.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true
        else -> false
    }

    private fun biometricOn(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 28) return result.error("unavailable", null, null)
        val open = call.argument<String>("key")!!
        val cipher = try {
            dropBiometric()
            val key = make(FINGER) {
                setUserAuthenticationRequired(true)
                setInvalidatedByBiometricEnrollment(true)
                if (Build.VERSION.SDK_INT >= 30) {
                    setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                }
            }
            Cipher.getInstance(FORM).apply { init(Cipher.ENCRYPT_MODE, key) }
        } catch (_: Exception) {
            return result.error("unavailable", null, null)
        }
        ask(call, cipher, result) { ready ->
            val sealed = "${encode(ready.iv)}.${encode(ready.doFinal(bytes(open)))}"
            if (!store.edit().putString("finger", sealed).commit()) throw Refused("vault")
            null
        }
    }

    private fun openBiometric(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 28) return result.error("unavailable", null, null)
        val parts = store.getString("finger", null)?.split('.') ?: return result.error("unavailable", null, null)
        val cipher = try {
            Cipher.getInstance(FORM).apply {
                init(Cipher.DECRYPT_MODE, keys().getKey(FINGER, null), GCMParameterSpec(128, decode(parts[0])))
            }
        } catch (_: KeyPermanentlyInvalidatedException) {
            dropBiometric()
            return result.error("changed", null, null)
        } catch (_: Exception) {
            dropBiometric()
            return result.error("changed", null, null)
        }
        ask(call, cipher, result) { ready ->
            val opened = hex(ready.doFinal(decode(parts[1])))
            store.edit().remove("wrong").remove("wrongAt").commit()
            opened
        }
    }

    @TargetApi(28)
    private fun ask(call: MethodCall, cipher: Cipher, result: MethodChannel.Result, then: (Cipher) -> Any?) {
        prompt?.cancel()
        val signal = CancellationSignal()
        prompt = signal
        var answered = false
        fun once(reply: () -> Unit) {
            if (answered) return
            answered = true
            if (prompt === signal) prompt = null
            reply()
        }
        val executor = activity.mainExecutor
        val window = BiometricPrompt.Builder(activity)
            .setTitle(call.argument<String>("title")!!)
            .setNegativeButton(call.argument<String>("cancel")!!, executor) { _, _ ->
                once { result.error("cancelled", null, null) }
            }
        if (Build.VERSION.SDK_INT >= 30) {
            window.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
        }
        try {
            window.build().authenticate(BiometricPrompt.CryptoObject(cipher), signal, executor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(found: BiometricPrompt.AuthenticationResult) = once {
                        try {
                            result.success(then(found.cryptoObject!!.cipher!!))
                        } catch (_: Exception) {
                            result.error("vault", null, null)
                        }
                    }

                    override fun onAuthenticationError(code: Int, message: CharSequence?) = once {
                        result.error(when (code) {
                            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT,
                            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT -> "locked"
                            BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS,
                            BiometricPrompt.BIOMETRIC_ERROR_HW_NOT_PRESENT,
                            BiometricPrompt.BIOMETRIC_ERROR_HW_UNAVAILABLE -> "unavailable"
                            else -> "cancelled"
                        }, null, null)
                    }
                })
        } catch (_: RuntimeException) {
            once { result.error("unavailable", null, null) }
        }
    }

    private fun dropBiometric() {
        store.edit().remove("finger").commit()
        keys().deleteEntry(FINGER)
    }

    private fun wipe() {
        store.edit().clear().commit()
        for (alias in listOf(OWN, HELD, FINGER)) keys().deleteEntry(alias)
    }

    // Sealing.

    private fun keys(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun key(alias: String): SecretKey = keys().getKey(alias, null) as SecretKey? ?: make(alias) {}

    private fun make(alias: String, more: KeyGenParameterSpec.Builder.() -> Unit): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .apply(more)
                .build())
        }.generateKey()

    private fun seal(key: SecretKey, value: ByteArray): String {
        val cipher = Cipher.getInstance(FORM).apply { init(Cipher.ENCRYPT_MODE, key) }
        val sealed = cipher.doFinal(value)
        return "${encode(cipher.iv)}.${encode(sealed)}"
    }

    private fun plain(key: SecretKey, value: String): ByteArray {
        val parts = value.split('.')
        return Cipher.getInstance(FORM).apply { init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, decode(parts[0]))) }
            .doFinal(decode(parts[1]))
    }

    private fun sealed(name: String): String? = store.getString(name, null)

    private fun encode(value: ByteArray): String = Base64.encodeToString(value, Base64.NO_WRAP)

    private fun decode(value: String): ByteArray = Base64.decode(value, Base64.NO_WRAP)

    private fun hex(value: ByteArray): String = value.joinToString("") { "%02x".format(java.util.Locale.ROOT, it) }

    private fun bytes(value: String): ByteArray = value.chunked(2).map { it.toInt(16).toByte() }.toByteArray()

    private companion object {
        val MISSING = Any()
        const val OWN = "clinics.vault"
        const val HELD = "clinics.vault.held"
        const val FINGER = "clinics.vault.finger"
        const val FORM = "AES/GCM/NoPadding"
        const val ROUNDS = 600_000

        /** The wrong PIN that erases the copy. */
        const val MOST = 10
    }
}
