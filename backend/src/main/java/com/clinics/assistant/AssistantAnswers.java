package com.clinics.assistant;

import java.util.ArrayList;
import java.util.List;
import com.clinics.assistant.AssistantCatalog.ReplyKind;
import com.clinics.assistant.AssistantDtos.Answer;
import com.clinics.assistant.AssistantDtos.AnswerAction;
import com.clinics.assistant.AssistantDtos.AnswerItem;
import com.clinics.assistant.AssistantDtos.AnswerKind;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;

/**
 * Every sentence the assistant shows that is not data. The model only picks a kind; it never
 * writes text the doctor sees, so it cannot give medical advice or promise features.
 */
final class AssistantAnswers {
    static final String MEDICAL =
            "عذرًا، لا أجيب عن الأسئلة الطبية ولا أقدّم نصائح علاجية حاليًا. أستطيع مساعدتك في أعمال العيادة:";

    private AssistantAnswers() {}

    static Answer help(List<AnswerItem> help) {
        return new Answer(AnswerKind.HELP, "ماذا أستطيع أن أفعل؟",
                "أجهّز لك الشاشة المطلوبة وتراجعها أنت وتحفظ، وأجيب عن أسئلة عن بيانات عيادتك. اضغط مثالًا لتجربته:",
                help, null);
    }

    static Answer reply(ReplyKind kind, List<AnswerItem> help) {
        return switch (kind) {
            case HELP -> help(help);
            case GREETING -> new Answer(AnswerKind.GREETING, "أهلًا بك", "أهلًا وسهلًا! كيف أساعدك؟ أستطيع:", help, null);
            case THANKS -> new Answer(AnswerKind.THANKS, "العفو", "العفو! أنا هنا متى احتجتني.", List.of(), null);
            case MEDICAL_QUESTION -> new Answer(AnswerKind.MEDICAL_DECLINED, "سؤال طبي", MEDICAL, help, null);
            case OUT_OF_SCOPE -> new Answer(AnswerKind.OUT_OF_SCOPE, "خارج ما أستطيعه",
                    "هذا خارج ما أستطيع فعله الآن. أستطيع:", help, null);
            case NOT_UNDERSTOOD -> notUnderstood(help);
            case NO_SPEECH -> noSpeech();
        };
    }

    /**
     * The fixed "cannot do this" reply, for something the caller has no permission for
     * (docs/STAFF_ACCESS.md). {@code help} lists what the caller can do.
     */
    static Answer notPermitted(List<AnswerItem> help) {
        return reply(ReplyKind.OUT_OF_SCOPE, help);
    }

    static Answer notUnderstood(List<AnswerItem> help) {
        var examples = new ArrayList<String>();
        for (AnswerItem item : help) {
            if (item.examples() != null && !item.examples().isEmpty() && examples.size() < 4) {
                examples.add(item.examples().get(0));
            }
        }
        return new Answer(AnswerKind.NOT_UNDERSTOOD, "لم أفهم",
                "لم أفهم الطلب. جرّب صياغة أقصر أو اختر مثالًا:", List.of(new AnswerItem("أمثلة", null, examples)), null);
    }

    static Answer noSpeech() {
        return new Answer(AnswerKind.NO_SPEECH, "لم أسمع",
                "لم أسمع طلبًا واضحًا. اضغط على الميكروفون مطوّلًا وتكلّم، أو اكتب طلبك.", List.of(), null);
    }

    static Answer patientNotFound(String said) {
        return new Answer(AnswerKind.PATIENT_NOT_FOUND, "لم أجد المريض", "لم أجد مريضًا باسم أو رقم «" + said + "».",
                List.of(), new AnswerAction("ابحث عن «" + said + "»",
                        Draft.of(AssistantScreen.PATIENT_SEARCH, Fields.NONE.withQuery(said))));
    }

    static Answer data(String title, String text, List<AnswerItem> items, AnswerAction action) {
        return new Answer(AnswerKind.DATA, title, text, items, action);
    }

    /** Several data answers from one utterance, shown together. */
    static Answer combine(List<Answer> answers) {
        if (answers.size() == 1) return answers.get(0);
        var text = new StringBuilder();
        var items = new ArrayList<AnswerItem>();
        AnswerAction action = null;
        for (Answer answer : answers) {
            if (!text.isEmpty()) text.append("\n\n");
            text.append(answer.title()).append(": ").append(answer.text());
            items.addAll(answer.items());
            if (action == null) action = answer.action();
        }
        return new Answer(AnswerKind.DATA, "إجاباتك", text.toString(), items, action);
    }
}
