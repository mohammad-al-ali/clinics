package com.clinics.assistant;

import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import com.clinics.shared.ArabicText;

/**
 * Recognizes "what can you do?" in typed or device-transcribed text, so the capability list
 * appears at once, without a model call or quota. Only whole short phrases match, so a task
 * such as «ساعدني احجز موعد» still goes to the model.
 */
final class HelpShortcut {
    private static final Pattern NOT_LETTERS = Pattern.compile("[^\\p{L}\\p{N} ]+");
    private static final List<String> FILLERS = List.of("يا مساعد", "يا مساعدي", "لو سمحت", "من فضلك", "طيب",
            "هلا", "مرحبا", "اهلا", "انت", "حضرتك");
    private static final Set<String> PHRASES = List.of(
                    "بماذا تستطيع مساعدتي", "بماذا تستطيع ان تساعدني", "بماذا يمكنك مساعدتي", "بماذا يمكنك ان تساعدني",
                    "كيف تستطيع مساعدتي", "كيف يمكنك مساعدتي", "كيف تساعدني", "ماذا تستطيع", "ماذا تستطيع ان تفعل",
                    "ماذا يمكنك ان تفعل", "ماذا تفعل", "ما الذي تستطيع فعله", "ما الذي يمكنك فعله", "ما هي قدراتك",
                    "ما قدراتك", "ما هي ميزاتك", "ما هي خدماتك", "شو بتقدر تعمل", "شو بتقدر تساعدني", "بشو بتقدر تساعدني",
                    "شو بتعرف تعمل", "شو فيك تعمل", "شو بتعمل", "شو بتساعدني", "كيف بتقدر تساعدني", "شنو تكدر تسوي",
                    "شنو تقدر تسوي", "شنو تسوي", "بشنو تكدر تساعدني", "شلون تكدر تساعدني", "شلون تساعدني", "ايش تقدر تسوي",
                    "وش تقدر تسوي", "مساعدة", "المساعدة", "help", "what can you do")
            .stream().map(HelpShortcut::fold).collect(Collectors.toUnmodifiableSet());

    private HelpShortcut() {}

    static boolean matches(String transcript) {
        String text = fold(transcript);
        if (text.isEmpty() || text.length() > 60) return false;
        boolean trimmed = true;
        while (trimmed) {
            trimmed = false;
            for (String filler : FILLERS) {
                String folded = fold(filler);
                if (text.startsWith(folded + " ")) {
                    text = text.substring(folded.length() + 1);
                    trimmed = true;
                } else if (text.endsWith(" " + folded)) {
                    text = text.substring(0, text.length() - folded.length() - 1);
                    trimmed = true;
                }
            }
        }
        return PHRASES.contains(text);
    }

    private static String fold(String value) {
        return ArabicText.foldName(NOT_LETTERS.matcher(value == null ? "" : value).replaceAll(" "))
                .replaceAll("\\s+", " ").strip();
    }
}
