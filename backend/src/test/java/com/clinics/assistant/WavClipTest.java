package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.Test;
import com.clinics.shared.ApiException;

class WavClipTest {
    @Test
    void acceptsMonoPcmAndMeasuresDuration() {
        WavClip clip = WavClip.parse(wav(16_000, 1, 16, 2.0, false));
        assertThat(clip.sampleRate()).isEqualTo(16_000);
        assertThat(clip.seconds()).isEqualTo(2.0);
        assertThat(clip.tooShort()).isFalse();
        assertThat(WavClip.parse(wav(16_000, 1, 16, 0.1, false)).tooShort()).isTrue();
    }

    @Test
    void skipsChunksBeforeTheDataAndToleratesStreamingSizes() {
        assertThat(WavClip.parse(wav(48_000, 1, 16, 1.0, true)).seconds()).isEqualTo(1.0);
        byte[] streamed = wav(16_000, 1, 16, 1.0, false);
        ByteBuffer.wrap(streamed).order(ByteOrder.LITTLE_ENDIAN).putInt(40, 0);
        assertThat(WavClip.parse(streamed).seconds()).isEqualTo(1.0);
    }

    @Test
    void rejectsOtherFormatsAndLongClips() {
        assertCode(() -> WavClip.parse("not audio at all, just some bytes padding to 44+".getBytes()), "UNSUPPORTED_AUDIO");
        assertCode(() -> WavClip.parse(wav(16_000, 2, 16, 1.0, false)), "UNSUPPORTED_AUDIO");
        assertCode(() -> WavClip.parse(wav(16_000, 1, 8, 1.0, false)), "UNSUPPORTED_AUDIO");
        assertCode(() -> WavClip.parse(wav(16_000, 1, 16, 16.0, false)), "AUDIO_TOO_LARGE");
        assertCode(() -> WavClip.parse(new byte[WavClip.MAX_BYTES + 1]), "AUDIO_TOO_LARGE");
    }

    private static void assertCode(Runnable parse, String code) {
        assertThatThrownBy(parse::run).isInstanceOf(ApiException.class)
                .satisfies(error -> assertThat(((ApiException) error).code()).isEqualTo(code));
    }

    static byte[] wav(int rate, int channels, int bits, double seconds, boolean listChunk) {
        int data = (int) (rate * seconds) * channels * (bits / 8);
        int extra = listChunk ? 8 + 6 : 0;
        ByteBuffer buffer = ByteBuffer.allocate(44 + extra + data).order(ByteOrder.LITTLE_ENDIAN);
        buffer.put("RIFF".getBytes(StandardCharsets.US_ASCII)).putInt(36 + extra + data)
                .put("WAVE".getBytes(StandardCharsets.US_ASCII))
                .put("fmt ".getBytes(StandardCharsets.US_ASCII)).putInt(16).putShort((short) 1)
                .putShort((short) channels).putInt(rate).putInt(rate * channels * bits / 8)
                .putShort((short) (channels * bits / 8)).putShort((short) bits);
        if (listChunk) buffer.put("LIST".getBytes(StandardCharsets.US_ASCII)).putInt(6).put(new byte[6]);
        buffer.put("data".getBytes(StandardCharsets.US_ASCII)).putInt(data);
        return buffer.array();
    }
}
