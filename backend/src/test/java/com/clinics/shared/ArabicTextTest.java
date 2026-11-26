package com.clinics.shared;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class ArabicTextTest {
    @Test
    void foldsSpellingVariantsThatSpeechRecognitionProduces() {
        assertThat(ArabicText.foldName("فاطمة على")).isEqualTo(ArabicText.foldName("فاطمه علي"));
        assertThat(ArabicText.foldName("أحمد  إبراهيم")).isEqualTo(ArabicText.foldName("احمد ابراهيم"));
        assertThat(ArabicText.foldName("مُحَمَّد")).isEqualTo("محمد");
        assertThat(ArabicText.foldName("نـــور")).isEqualTo("نور");
        assertThat(ArabicText.foldName("نور سالم")).isNotEqualTo(ArabicText.foldName("نور سليم"));
    }

    @Test
    void splitsASentenceIntoWordsThatLineUpWithTheirFoldedForms() {
        String said = "افتحْلي ملفّ «فاطمة  على»، لو سمحت!";
        assertThat(ArabicText.words(said)).containsExactly("افتحلي", "ملف", "فاطمة", "على", "لو", "سمحت");
        assertThat(String.join(" ", ArabicText.words(said).stream().map(ArabicText::foldName).toList()))
                .isEqualTo(ArabicText.foldWords(said)).isEqualTo("افتحلي ملف فاطمه علي لو سمحت");
        assertThat(ArabicText.words(" ؟… ")).isEmpty();
        assertThat(ArabicText.words(null)).isEmpty();
    }

    @Test
    void comparesPhonesByDigitsAcrossScriptsAndPrefixes() {
        assertThat(ArabicText.digits("٠٩٤٤-١٢٣ ٤٥٦")).isEqualTo("0944123456");
        assertThat(ArabicText.digits("۰۹۴۴")).isEqualTo("0944");
        assertThat(ArabicText.samePhone("+963 944 123 456", "0944123456")).isTrue();
        assertThat(ArabicText.samePhone("٠٩٤٤١٢٣٤٥٦", "0944-123-456")).isTrue();
        assertThat(ArabicText.samePhone("0944123456", "0944123457")).isFalse();
        assertThat(ArabicText.samePhone("12345", "012345")).isFalse();
        assertThat(ArabicText.arabicIndic("0944")).isEqualTo("٠٩٤٤");
    }
}
