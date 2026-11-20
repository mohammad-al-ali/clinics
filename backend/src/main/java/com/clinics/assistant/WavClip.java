package com.clinics.assistant;

import java.nio.charset.StandardCharsets;

/** A validated 16-bit PCM mono WAV clip. Only kept in memory for one request. */
record WavClip(byte[] bytes, int sampleRate, double seconds) {
    /** 15 seconds at 48 kHz plus headers; browsers may record at 48 kHz. */
    static final int MAX_BYTES = 1_572_864;
    static final int MAX_SECONDS = 15;
    static final double MIN_SECONDS = 0.3;

    static WavClip parse(byte[] bytes) {
        if (bytes.length > MAX_BYTES) throw AssistantErrors.audioTooLarge();
        if (bytes.length < 44 || !ascii(bytes, 0, "RIFF") || !ascii(bytes, 8, "WAVE")) {
            throw AssistantErrors.unsupportedAudio();
        }
        Integer format = null;
        Integer channels = null;
        Integer rate = null;
        Integer bits = null;
        long dataSize = -1;
        int offset = 12;
        while (offset + 8 <= bytes.length) {
            long size = Integer.toUnsignedLong(int32(bytes, offset + 4));
            int body = offset + 8;
            if (ascii(bytes, offset, "fmt ")) {
                if (size < 16 || body + 16 > bytes.length) throw AssistantErrors.unsupportedAudio();
                format = int16(bytes, body);
                channels = int16(bytes, body + 2);
                rate = int32(bytes, body + 4);
                bits = int16(bytes, body + 14);
            } else if (ascii(bytes, offset, "data")) {
                long available = bytes.length - (long) body;
                // Streaming writers can leave the size at zero or larger than the file.
                dataSize = size == 0 || size > available ? available : size;
                break;
            }
            long next = body + size + (size & 1);
            if (next > bytes.length) break;
            offset = (int) next;
        }
        if (format == null || dataSize < 0 || format != 1 || bits != 16 || channels != 1
                || rate < 8_000 || rate > 48_000) {
            throw AssistantErrors.unsupportedAudio();
        }
        double seconds = dataSize / (rate * 2.0);
        if (seconds > MAX_SECONDS + 0.5) throw AssistantErrors.audioTooLarge();
        return new WavClip(bytes, rate, seconds);
    }

    boolean tooShort() {
        return seconds < MIN_SECONDS;
    }

    private static boolean ascii(byte[] bytes, int offset, String expected) {
        return offset + 4 <= bytes.length
                && new String(bytes, offset, 4, StandardCharsets.US_ASCII).equals(expected);
    }

    private static int int16(byte[] bytes, int offset) {
        return (bytes[offset] & 0xff) | (bytes[offset + 1] & 0xff) << 8;
    }

    private static int int32(byte[] bytes, int offset) {
        return (bytes[offset] & 0xff) | (bytes[offset + 1] & 0xff) << 8
                | (bytes[offset + 2] & 0xff) << 16 | (bytes[offset + 3] & 0xff) << 24;
    }
}
