package com.clinics.shared;

import java.io.IOException;
import java.io.InputStream;
import org.springframework.http.HttpStatus;

/** A small uploaded picture: an account's photo or a clinic's logo. The type comes from the bytes, not from the client. */
public record Picture(String mediaType, byte[] content) {
    public static final int MAX_BYTES = 1024 * 1024;

    /** Reads at most one byte over the limit, so a large upload is refused without being held. */
    public static Picture read(InputStream stream) throws IOException {
        byte[] content = stream.readNBytes(MAX_BYTES + 1);
        if (content.length == 0) throw ApiException.invalid("Choose a non-empty file.");
        if (content.length > MAX_BYTES) {
            throw new ApiException(HttpStatus.CONTENT_TOO_LARGE, "PHOTO_TOO_LARGE", "Photo exceeds 1 MiB.");
        }
        return new Picture(mediaType(content), content);
    }

    private static String mediaType(byte[] bytes) {
        if (has(bytes, 0, 0xff, 0xd8, 0xff)) return "image/jpeg";
        if (has(bytes, 0, 0x89, 'P', 'N', 'G', 13, 10, 26, 10)) return "image/png";
        if (has(bytes, 0, 'R', 'I', 'F', 'F') && has(bytes, 8, 'W', 'E', 'B', 'P')) return "image/webp";
        throw new ApiException(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "UNSUPPORTED_PHOTO_TYPE",
                "Choose a JPEG, PNG, or WebP picture.");
    }

    private static boolean has(byte[] bytes, int from, int... signature) {
        if (bytes.length < from + signature.length) return false;
        for (int i = 0; i < signature.length; i++) {
            if (Byte.toUnsignedInt(bytes[from + i]) != signature[i]) return false;
        }
        return true;
    }
}
