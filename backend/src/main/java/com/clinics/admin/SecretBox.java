package com.clinics.admin;

import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Base64;
import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import com.clinics.shared.ApiException;

/**
 * Seals a small secret with AES-256-GCM under the server's key, so a copy of the database alone does not
 * reveal it. The output is a random 12 byte nonce followed by the ciphertext and its tag. Uses only the JDK.
 */
@Component
public class SecretBox {
    private static final int NONCE_BYTES = 12;
    private static final SecureRandom RANDOM = new SecureRandom();

    private final SecretKeySpec key;

    public SecretBox(AdminProperties properties) {
        SecretKeySpec parsed = null;
        if (!properties.secretKey().isBlank()) {
            byte[] raw = Base64.getDecoder().decode(properties.secretKey().strip());
            if (raw.length != 32) throw new IllegalStateException("CLINICS_SECRET_KEY must be the base64 of 32 bytes.");
            parsed = new SecretKeySpec(raw, "AES");
        }
        this.key = parsed;
    }

    public boolean available() {
        return key != null;
    }

    public byte[] seal(byte[] plain) {
        try {
            byte[] nonce = new byte[NONCE_BYTES];
            RANDOM.nextBytes(nonce);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE, required(), new GCMParameterSpec(128, nonce));
            byte[] sealed = cipher.doFinal(plain);
            byte[] out = Arrays.copyOf(nonce, NONCE_BYTES + sealed.length);
            System.arraycopy(sealed, 0, out, NONCE_BYTES, sealed.length);
            return out;
        } catch (GeneralSecurityException failure) {
            throw new IllegalStateException(failure);
        }
    }

    /** Throws IllegalStateException when the value was changed or sealed under another key. */
    public byte[] open(byte[] sealed) {
        try {
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE, required(), new GCMParameterSpec(128, sealed, 0, NONCE_BYTES));
            return cipher.doFinal(sealed, NONCE_BYTES, sealed.length - NONCE_BYTES);
        } catch (GeneralSecurityException failure) {
            throw new IllegalStateException("The sealed value cannot be opened.", failure);
        }
    }

    private SecretKeySpec required() {
        if (key == null) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "ADMIN_NOT_CONFIGURED", "The server key is not set.");
        }
        return key;
    }
}
