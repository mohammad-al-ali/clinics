package com.clinics.assistant;

import java.util.ArrayList;
import java.util.EnumSet;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;
import org.springframework.stereotype.Component;
import com.clinics.identity.Permission;
import com.clinics.shared.ArabicText;

/**
 * Picks the functions worth offering for a typed or transcribed request, from its words alone and
 * without a model call, so a short request does not carry every function's description.
 *
 * <p>It is built to keep the right function, not to be clever. Each group below lists every
 * function its words could mean, so groups overlap: «تنظيف» is a procedure in a visit and also a
 * reason for a booking. The selector never guesses: it offers every function when the request is
 * audio, when no group's words are heard, or when more than half of the groups are heard. The
 * question, clarification and reply functions are always offered, and so is the function that
 * fills the open screen, because words said on a form usually continue that form.
 *
 * <p>General words (سجّل، افتح، ضيف، فرجيني، مريض، مراجع، رقم، اسم، إجا، باقي) are deliberately
 * not triggers: they go with any task, and a request narrowed on one of them could lose the
 * function its other words ask for. A registered action that no group names is offered with every
 * request, so a new feature works before anyone gives it trigger words.
 *
 * <p>What remains possible: a request whose telling word is in no list, said beside a word that
 * is in one, is narrowed to the wrong functions. Only the model evaluation shows how often.
 */
@Component
public final class ToolSelector {
    /**
     * Trigger words are folded like the request ({@link ArabicText#foldWords}) and matched as
     * parts of words, so «حجز» finds «احجزله» and «للحجز». A leading or trailing space in a
     * trigger pins it to the start or the end of a word, for short stems that hide inside other
     * words («وصل» inside «الموصل»). A leading و of a word is also tried removed («ووصلت»).
     */
    private static final List<Group> GROUPS = List.of(
            new Group("status", Set.of("change_appointment_status"),
                    " وصل", " واصل", " ما إج", " ما جا", " ما حضر", " لم يحضر", " لم تحضر", " غاب ", " غابت ",
                    "غايب", "غياب", "لغي", " ألغ ", "إلغاء", "كنسل"),
            new Group("appointment", Set.of("book_arrival", "reschedule_appointment", "change_appointment_status",
                    "open_day", "open_patient"),
                    "حجز", "موعد", "مواعيد", "جدول", "تقويم", " أجل", " نأجل", "تأجيل", " قدم", "تقديم", " دور"),
            new Group("search", Set.of("find_patients", "open_patient"),
                    " دور", " أدور", " بدور", " ندور", "بحث", "فتش"),
            new Group("record", Set.of("open_patient", "find_patients", "create_patient", "edit_patient"),
                    "ملف", "إضبار", "طبلة", "مريض جديد", "مريضة جديدة", "مراجع جديد", "مراجعة جديدة", "إنشاء",
                    " أنشئ "),
            new Group("change", Set.of("edit_patient", "reschedule_appointment"),
                    " غير", " نغير", " يغير", " تغير", " أغير", "تغيير", " عدل", " نعدل", " يعدل", " تعدل", " أعدل",
                    "تعديل", "صحح", "تصحيح", " بدل", " نبدل", " يبدل", " تبدل", " أبدل", "تبديل"),
            new Group("visit", Set.of("record_visit", "book_arrival", "open_patient"),
                    // «مراجعة» is also a female patient («مراجعة جديدة»), so only its phrases about visits count.
                    "زيار", "مراجعات", "سجل مراجعة ل", "آخر مراجعة", "كم مراجعة", "جلسة", "جلسات", "فحص", "كشف", "تنظيف", "نظف", "تقليح", "قلح", "حشو", "حشي", "عصب",
                    " قلع", " القلع ", " لقلع ", " للقلع ", " بقلع ", "خلع", " تاج", " التاج", "تلبيس", "جسر", "طقم",
                    "تقويم", "صورة", "أشعة", "استشار", "علاج", "تبييض", "زرع", "زراعة", "لثة", " سن ", " السن ",
                    "ضرس", "وجع", " ألم ", "متابعة", "أجرة", "أجور", "إجراء", "عملتل", "سويتل"),
            new Group("payment", Set.of("record_payment", "open_patient"),
                    "دفع", "قبض", "سدد", "تسديد", "لير", "دولار", "دينار", "كاش", " نقد", "حوالة", "حوالات", "مصاري",
                    "فلوس", "مبلغ", "باقي عل", "ذمة", "ذمت", "حساب", "رصيد", "استلم", "قسط", "أقساط", "تقسيط"),
            new Group("medical", Set.of("fill_medical_history", "open_patient"),
                    "سكري", " سكر ", "ضغط", "حساسي", "مميع", "قلب", " ربو ", " الربو ", "صرع", "حامل", " حمل ",
                    "مرضع", "إرضاع", "دخن", "تدخين", "غدة", "كلوي", "غسيل", "كبد", " دوا ", "دواء", "أدوي", "ياخد",
                    "تاخد", "ياخذ", "تاخذ", "وارفارين", "أسبرين", "كورتيزون", "بنسلين", "أنسولين", "أمراض", " مرض ",
                    " الطبي ", " طبي ", " الطبية ", "فقر دم", "نزف", "نزيف", "تلاسيميا", "سكتة", "جلطة", "صمام",
                    "مناعة", "كيماوي", "كيميا", "هشاشة", "إيدز", "لاتكس", "مخدر", "تخدير", "بنج"),
            new Group("statistics", Set.of("open_statistics"),
                    "إحصا", "تقرير", "تقارير"));

    private final AssistantCatalog catalog;
    /** Registered actions that no group names: nothing can rule them out, so they are always offered. */
    private final Set<String> ungrouped = new TreeSet<>();

    public ToolSelector(AssistantCatalog catalog) {
        this.catalog = catalog;
        for (AssistantAction action : catalog.actions()) {
            if (GROUPS.stream().noneMatch(group -> group.actions().contains(action.name()))) ungrouped.add(action.name());
        }
    }

    /** {@link #select(String, AssistantScreen, Set)} over the whole catalogue, as the clinic's doctor is offered it. */
    public List<AssistantModel.Tool> select(String transcript, AssistantScreen screen) {
        return select(transcript, screen, EnumSet.allOf(Permission.class));
    }

    /**
     * The functions to offer for a request made on {@code screen} by a caller holding {@code held}.
     * A null transcript is an audio request, whose words are unknown here, so it gets every
     * function. Whatever the words, a function the caller may not use is never among them.
     */
    public List<AssistantModel.Tool> select(String transcript, AssistantScreen screen, Set<Permission> held) {
        List<String> heard = transcript == null ? List.of() : groupsHeard(transcript);
        if (heard.isEmpty() || heard.size() * 2 > GROUPS.size()) return catalog.allTools(held);
        var names = new TreeSet<>(ungrouped);
        for (Group group : GROUPS) {
            if (heard.contains(group.name())) names.addAll(group.actions());
        }
        for (AssistantAction action : catalog.actions()) {
            if (action.target() == screen) names.add(action.name());
        }
        return catalog.toolsWith(names, held);
    }

    /** The names of the groups whose words are in the request, in the order declared. */
    static List<String> groupsHeard(String transcript) {
        String words = ArabicText.foldWords(transcript);
        var bare = new StringBuilder(" ");
        for (String word : words.split(" ")) {
            bare.append(word.length() > 3 && word.charAt(0) == 'و' ? word.substring(1) : word).append(' ');
        }
        // The line break keeps a phrase from matching across the two readings.
        String said = " " + words + " \n" + bare;
        var heard = new ArrayList<String>();
        for (Group group : GROUPS) {
            if (group.triggers().stream().anyMatch(said::contains)) heard.add(group.name());
        }
        return heard;
    }

    static int groupCount() {
        return GROUPS.size();
    }

    private record Group(String name, Set<String> actions, List<String> triggers) {
        Group(String name, Set<String> actions, String... words) {
            this(name, actions, List.of(words).stream().map(Group::fold).toList());
        }

        /** Folds a trigger as requests are folded, keeping the spaces that pin it to a word edge. */
        private static String fold(String word) {
            return (word.startsWith(" ") ? " " : "") + ArabicText.foldWords(word) + (word.endsWith(" ") ? " " : "");
        }
    }
}
