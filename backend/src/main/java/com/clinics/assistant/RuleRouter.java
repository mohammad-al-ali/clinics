package com.clinics.assistant;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import com.clinics.appointments.AppointmentService.ArrivalStatus;
import com.clinics.assistant.AssistantCatalog.ReplyKind;
import com.clinics.assistant.AssistantModel.Call;
import com.clinics.shared.ArabicText;
import tools.jackson.databind.node.JsonNodeFactory;
import tools.jackson.databind.node.ObjectNode;

/**
 * Understands the few requests that fixed rules can read with certainty, so they need no model
 * call (D45). It only reads the words: no database, no network, no clock. A match is one function
 * call, shaped exactly as the model would return it, and the service runs it down the same path.
 *
 * <p>A rule never guesses. The whole utterance, folded with {@link ArabicText} and with leading or
 * trailing politeness removed, must be one pattern from its first word to its last. Anything else
 * returns empty and goes to the model: more than {@link #MAX_WORDS} words, a lone «و», a word
 * from a {@link ToolSelector} group the rule does not own (so a second intent, a payment or a
 * medical word), and for the rules that carry a name, a question mark or a word that cannot be
 * part of a name.
 *
 * <p>Every phrase below comes from this repository's own material: the prompt's glossary and
 * examples, the actions' descriptions and help examples, the evaluation cases, and the selector's
 * trigger words. Add a phrase only with the same evidence, and add it to {@code RuleRouterTest}.
 */
final class RuleRouter {
    /** A longer utterance never matches a rule. */
    static final int MAX_WORDS = 8;
    private static final int MAX_NAME_WORDS = 3;
    private static final int MAX_HELP_CHARS = 60;
    private static final JsonNodeFactory JSON = JsonNodeFactory.instance;

    /**
     * Removed from either end before matching. «رجاءً» is deliberately absent: without its
     * diacritic it is the name رجاء, so «رجاء حسن وصلت» would lose the patient's first name.
     */
    private static final List<List<String>> POLITE = phrases("لو سمحت", "من فضلك", "يا دكتور");

    // ---- Help: the phrases and fillers of the former HelpShortcut. ----
    private static final List<String> HELP_FILLERS = Arrays.stream(new String[] {"يا مساعد", "يا مساعدي", "لو سمحت",
            "من فضلك", "طيب", "هلا", "مرحبا", "اهلا", "انت", "حضرتك"}).map(ArabicText::foldWords).toList();
    static final List<String> HELP_PHRASES = List.of(
            "بماذا تستطيع مساعدتي", "بماذا تستطيع ان تساعدني", "بماذا يمكنك مساعدتي", "بماذا يمكنك ان تساعدني",
            "كيف تستطيع مساعدتي", "كيف يمكنك مساعدتي", "كيف تساعدني", "ماذا تستطيع", "ماذا تستطيع ان تفعل",
            "ماذا يمكنك ان تفعل", "ماذا تفعل", "ما الذي تستطيع فعله", "ما الذي يمكنك فعله", "ما هي قدراتك",
            "ما قدراتك", "ما هي ميزاتك", "ما هي خدماتك", "شو بتقدر تعمل", "شو بتقدر تساعدني", "بشو بتقدر تساعدني",
            "شو بتعرف تعمل", "شو فيك تعمل", "شو بتعمل", "شو بتساعدني", "كيف بتقدر تساعدني", "شنو تكدر تسوي",
            "شنو تقدر تسوي", "شنو تسوي", "بشنو تكدر تساعدني", "شلون تكدر تساعدني", "شلون تساعدني", "ايش تقدر تسوي",
            "وش تقدر تسوي", "مساعدة", "المساعدة", "help", "what can you do");
    private static final Set<String> HELP = HELP_PHRASES.stream().map(ArabicText::foldWords)
            .collect(Collectors.toUnmodifiableSet());

    // ---- Social: a greeting alone or thanks alone. ----
    private static final String DOCTOR = "(?: (?:يا )?" + any("دكتور") + ")?";
    private static final String HOW_ARE_YOU = any("كيفك اليوم", "كيفك", "شلونك");
    private static final Pattern GREETING = Pattern.compile(any("مرحبا", "هلا", "أهلا") + DOCTOR
            + "(?: " + HOW_ARE_YOU + ")?" + DOCTOR + "|" + HOW_ARE_YOU + DOCTOR);
    private static final Pattern THANKS = Pattern.compile(any("شكرًا") + "(?: " + any("عيني") + ")?" + DOCTOR);

    // ---- Open a day: today, tomorrow or yesterday only. ----
    private static final Map<String, AssistantPeriod> DAYS = folded(Map.of(
            "اليوم", AssistantPeriod.TODAY,
            "بكرا", AssistantPeriod.TOMORROW, "بكرة", AssistantPeriod.TOMORROW, "باچر", AssistantPeriod.TOMORROW,
            "باكر", AssistantPeriod.TOMORROW, "غدًا", AssistantPeriod.TOMORROW,
            "مبارح", AssistantPeriod.YESTERDAY, "البارحة", AssistantPeriod.YESTERDAY, "أمس", AssistantPeriod.YESTERDAY));
    private static final String[] SHOW = {"فرجيني", "راويني", "اعرض", "شوف", "شوفلي"};
    private static final Pattern OPEN_DAY = Pattern.compile("(?:"
            // «مواعيد اليوم», «جدول بكرا», «فرجيني مواعيد اليوم»
            + "(?:" + any(SHOW) + " )?" + any("مواعيد", "جدول")
            // «شنو المواعيد مال باچر», «مواعيد مال اليوم»
            + "|(?:" + any(with(SHOW, "شنو")) + " )?" + any("المواعيد مال", "مواعيد مال")
            // «شو عندي بكرا», «شو عندي مواعيد بكرا»
            + "|" + any("شو عندي مواعيد", "شو عندي")
            + ") (?<day>" + any(DAYS.keySet().toArray(String[]::new)) + ")");

    // ---- Statistics: alone, or with one of the four periods the action accepts. ----
    private static final Map<String, AssistantPeriod> PERIODS = folded(Map.of(
            "اليوم", AssistantPeriod.TODAY,
            "هذا الأسبوع", AssistantPeriod.THIS_WEEK, "هالأسبوع", AssistantPeriod.THIS_WEEK,
            "هذا الشهر", AssistantPeriod.THIS_MONTH, "هالشهر", AssistantPeriod.THIS_MONTH,
            "الشهر الماضي", AssistantPeriod.LAST_MONTH));
    private static final Pattern STATISTICS = Pattern.compile("(?:" + any(with(SHOW, "افتح", "افتحلي")) + " )?"
            + any("الإحصاءات", "الإحصائيات", "إحصاءات", "إحصائيات")
            + "(?: (?<period>" + any(PERIODS.keySet().toArray(String[]::new)) + "))?");

    // ---- Rules that carry a patient's name. ----
    private static final List<List<String>> FIND = phrases("ابحث عن", "دوّر على", "دوّرلي على");
    private static final List<List<String>> OPEN = phrases("افتح ملف", "افتحلي ملف", "ملف");
    private static final List<List<String>> ARRIVED = phrases("وصل", "وصلت");
    private static final List<List<String>> NO_SHOW = phrases("ما إجا", "ما إجت", "ما إجه", "ما جا", "ما حضر",
            "ما حضرت", "لم يحضر", "لم تحضر", "غاب", "غابت");

    /**
     * Words that are never part of a patient's name here: numbers, time words, question words,
     * negations, pronouns, particles, greetings, and the general nouns and verbs of a request. A
     * word wrongly listed only costs a model call; a word wrongly missing could turn a sentence
     * into a name, so the list errs on the long side. Some entries are also given names (ست،
     * خميس، جمعة، هلا); those requests go to the model.
     */
    private static final Set<String> NOT_NAMES = Arrays.stream("""
            صفر واحد واحدة وحدة اثنين اتنين ثنين تنين ثلاثة ثلاث تلاتة تلات أربعة أربع خمسة خمس ستة ست سبعة سبع
            ثمانية ثمان تمانية تمان تسعة تسع عشرة عشر عشرين ثلاثين تلاتين أربعين خمسين ستين سبعين ثمانين تمانين
            تسعين مية مئة ميتين مئتين ألف ألفين آلاف مليون نص نصف ربع ثلث تلت إلا أول ثاني تاني ثالث تالت آخر
            اليوم يوم بكرا بكرة باچر باكر غدا غد مبارح امبارح البارحة أمس هلق هلأ هسه هسا الآن الحين حاليا
            الصبح صبح الظهر ظهر العصر عصر المسا مسا المساء مساء الليل ليل بالليل الساعة ساعة دقيقة دقايق
            أسبوع الأسبوع هالأسبوع شهر الشهر هالشهر سنة السنة بعد قبل بعدين قبلين الجاي الجاية القادم القادمة
            الماضي الماضية السبت سبت الأحد أحد الاثنين اثنين الإثنين التنين الثلاثاء ثلاثاء التلاتا الأربعاء
            أربعاء الأربعا الخميس خميس الجمعة جمعة هالجمعة متأخر متأخرة بكير بدري
            مين منو من كم قديش شقد شكد اشكد متى ايمتى إمتى شوكت وين أين ليش لماذا شو شنو ماذا ايش وش كيف شلون هل
            ما مو مش لا لأ لم لن ليس ماكو مافي أنا انت انتي أنتم هو هي هم هن احنا نحنا نحن هني هدول هذا هذه
            هاد هاي هذي هذاك هداك اللي الذي التي في عن عند عندي عندك عنده عندها عندنا عدنا مع إلى حتى بس لكن ثم
            أو يا كل كلهم الكل حدا واحد شي شيء كمان أيضا برضو لسا لسه لساته لساتها لهلق لهسه للحين بعده بعدو
            بعدها قد لقد راح رح كان كانت صار صارت يمكن بلكي بيجوز أكيد طبعا تقريبا خلص خلصت تمام أوكي نعم إي
            ايوه إذا لو لما مال مالت تبع تبعه تبعها اسم اسمه اسمها رقم رقمه رقمها تلفون هاتف موبايل جديد جديدة
            قديم قديمة القديم مريض مريضة مرضى المرضى مريضي مريضتي المريض المريضة هالمريض هالمريضة مراجع
            مراجعة المراجع دكتور دكتورة الدكتور عيادة العيادة موظف سكرتيرة مساعد مساعدة له لها إله إلها كلشي نفس
            قال قالت قالتلي قلتلي حكى حكت شكله شكلها
            مرحبا هلا أهلا سلام شكرا كيفك شلونك عيني طيب يلا يعني لك ولك
            سجل سجلي افتح افتحلي ضيف أضف شوف شوفلي فرجيني راويني اعرض احذف امسح اطبع ابعت ابعتلي أرسل دز دزلي
            اتصل ذكر بدي أريد لازم ممكن خلي خليني عطيني أعطيني قلي قول جيب جيبلي هات روح تعال اعمل اعملي سوي
            سويلي طلع طلعلي اكتب اكتبلي حط خذ خد إجا أجا إجت إجه جا جت حضر حضرت وصل وصلت واصل واصلة غاب غابت
            """.strip().split("\\s+")).map(ArabicText::foldName).collect(Collectors.toUnmodifiableSet());

    /** A rule owns the selector groups its own fixed words belong to; hearing any other group means no match. */
    private record Rule(String name, Set<String> groups, Reader reader) {}

    private interface Reader {
        Optional<Call> read(Said said, LocalDate today);
    }

    /** The rules, each with the only groups its words may be heard in. No two match one sentence. */
    private static final List<Rule> RULES = List.of(
            new Rule("help", Set.of(), (said, today) -> help(said)),
            new Rule("greeting", Set.of(), (said, today) -> social(said, GREETING, ReplyKind.GREETING)),
            new Rule("thanks", Set.of(), (said, today) -> social(said, THANKS, ReplyKind.THANKS)),
            new Rule("open-day", Set.of("appointment"), RuleRouter::openDay),
            new Rule("statistics", Set.of("statistics"), (said, today) -> statistics(said)),
            // «دوّر» is also heard as the appointment word «دور» (a turn).
            new Rule("find-patient", Set.of("search", "appointment"), (said, today) -> named(said, FIND, true)
                    .map(name -> said.call("find_patients", arguments().put("query", name)))),
            new Rule("open-patient", Set.of("record"), (said, today) -> named(said, OPEN, true)
                    .map(name -> said.call("open_patient", arguments().put("patient_name", name)))),
            new Rule("no-show", Set.of("status"), (said, today) -> status(said, NO_SHOW, ArrivalStatus.NO_SHOW)),
            new Rule("arrived", Set.of("status"), (said, today) -> status(said, ARRIVED, ArrivalStatus.ARRIVED)));

    /** One rule's reading of a request. */
    record Match(String rule, Call call) {}

    /**
     * The request after folding and trimming. {@code words} keeps the spelling used and {@code folded}
     * is the same words folded; {@code text} is {@code folded} joined by spaces.
     */
    private record Said(String transcript, List<String> words, List<String> folded, String text, boolean question) {
        /** The call as the model would return it; {@code heard} is the dentist's own words. */
        Call call(String function, ObjectNode arguments) {
            return new Call(function, arguments.put("heard", transcript));
        }
    }

    private RuleRouter() {}

    /**
     * The one call the rules read in {@code transcript}, or empty when no rule matches it exactly.
     * {@code today} is the clinic's local date, which «بكرا» and «مبارح» are counted from.
     */
    static Optional<Call> route(String transcript, LocalDate today) {
        return matches(transcript, today).stream().findFirst().map(Match::call);
    }

    /** Every rule that matches. The rules are disjoint, so tests expect at most one. */
    static List<Match> matches(String transcript, LocalDate today) {
        List<String> words = ArabicText.words(transcript);
        if (words.isEmpty() || words.size() > MAX_WORDS) return List.of();
        List<String> folded = words.stream().map(ArabicText::foldName).toList();
        // A lone «و» joins two requests or two names; either way it is more than one rule can read.
        if (folded.contains("و")) return List.of();
        int from = 0;
        int to = folded.size();
        boolean trimmed = true;
        while (trimmed) {
            trimmed = false;
            for (List<String> polite : POLITE) {
                int size = polite.size();
                if (to - from <= size) continue;
                if (folded.subList(from, from + size).equals(polite)) {
                    from += size;
                    trimmed = true;
                } else if (folded.subList(to - size, to).equals(polite)) {
                    to -= size;
                    trimmed = true;
                }
            }
        }
        var said = new Said(transcript.strip(), words.subList(from, to), folded.subList(from, to),
                String.join(" ", folded.subList(from, to)), transcript.indexOf('؟') >= 0 || transcript.indexOf('?') >= 0);
        Set<String> heard = Set.copyOf(ToolSelector.groupsHeard(transcript));
        var found = new ArrayList<Match>();
        for (Rule rule : RULES) {
            if (!rule.groups().containsAll(heard)) continue;
            rule.reader().read(said, today).ifPresent(call -> found.add(new Match(rule.name(), call)));
        }
        return found;
    }

    /** "What can you do?" as a whole short phrase, so «ساعدني احجز موعد» still goes to the model. */
    private static Optional<Call> help(Said said) {
        String text = said.text();
        if (text.length() > MAX_HELP_CHARS) return Optional.empty();
        boolean trimmed = true;
        while (trimmed) {
            trimmed = false;
            for (String filler : HELP_FILLERS) {
                if (text.startsWith(filler + " ")) {
                    text = text.substring(filler.length() + 1);
                    trimmed = true;
                } else if (text.endsWith(" " + filler)) {
                    text = text.substring(0, text.length() - filler.length() - 1);
                    trimmed = true;
                }
            }
        }
        return HELP.contains(text) ? Optional.of(reply(said, ReplyKind.HELP)) : Optional.empty();
    }

    private static Optional<Call> social(Said said, Pattern pattern, ReplyKind kind) {
        return pattern.matcher(said.text()).matches() ? Optional.of(reply(said, kind)) : Optional.empty();
    }

    private static Call reply(Said said, ReplyKind kind) {
        return said.call(AssistantCatalog.REPLY, arguments().put("kind", kind.name()));
    }

    /** The date comes from the same calendar helper the questions use; no date is computed here. */
    private static Optional<Call> openDay(Said said, LocalDate today) {
        Matcher matcher = OPEN_DAY.matcher(said.text());
        if (!matcher.matches()) return Optional.empty();
        LocalDate day = DAYS.get(matcher.group("day")).range(today, null).from();
        return Optional.of(said.call("open_day", arguments().put("date", day.toString())));
    }

    private static Optional<Call> statistics(Said said) {
        Matcher matcher = STATISTICS.matcher(said.text());
        if (!matcher.matches()) return Optional.empty();
        ObjectNode arguments = arguments();
        if (matcher.group("period") != null) arguments.put("period", PERIODS.get(matcher.group("period")).name());
        return Optional.of(said.call("open_statistics", arguments));
    }

    /** {@code <name> <verb>}: the verb ends the sentence, so «ليلى وصلت متأخرة» is not read here. */
    private static Optional<Call> status(Said said, List<List<String>> verbs, ArrivalStatus status) {
        return named(said, verbs, false).map(name -> said.call("change_appointment_status",
                arguments().put("status", status.name()).put("patient_name", name)));
    }

    /**
     * The name beside one of the fixed {@code phrases}, which open the sentence ({@code leading}) or
     * close it, when everything else in the sentence is a name. A question is never read: «ليلى
     * وصلت؟» asks, it does not tell.
     */
    private static Optional<String> named(Said said, List<List<String>> phrases, boolean leading) {
        if (said.question()) return Optional.empty();
        List<String> folded = said.folded();
        for (List<String> phrase : phrases) {
            int size = phrase.size();
            if (folded.size() <= size) continue;
            int from = leading ? size : 0;
            int to = leading ? folded.size() : folded.size() - size;
            List<String> fixed = leading ? folded.subList(0, size) : folded.subList(to, folded.size());
            if (fixed.equals(phrase)) return name(said, from, to);
        }
        return Optional.empty();
    }

    /**
     * One to three words that can only be a name: letters only, none a number, a time word or
     * another word of {@link #NOT_NAMES}, none a trigger word of any selector group, the first not
     * starting with «ال» (الدفعة، المريض) and no later one starting with «و» («ليلى وسامر»). A
     * word that starts with «لل» is a preposition joined to its noun («لليلى», «للمريض»).
     */
    private static Optional<String> name(Said said, int from, int to) {
        if (to - from < 1 || to - from > MAX_NAME_WORDS) return Optional.empty();
        for (int index = from; index < to; index++) {
            String word = said.folded().get(index);
            if (word.length() < 2 || !word.chars().allMatch(Character::isLetter) || NOT_NAMES.contains(word)
                    || word.startsWith("لل") || word.startsWith(index == from ? "ال" : "و")) {
                return Optional.empty();
            }
        }
        String name = String.join(" ", said.words().subList(from, to));
        return ToolSelector.groupsHeard(name).isEmpty() ? Optional.of(name) : Optional.empty();
    }

    private static ObjectNode arguments() {
        return JSON.objectNode();
    }

    /** A non-capturing group of the phrases, folded as requests are folded. */
    private static String any(String... phrases) {
        return Arrays.stream(phrases).map(ArabicText::foldWords).map(Pattern::quote)
                .collect(Collectors.joining("|", "(?:", ")"));
    }

    private static String[] with(String[] words, String... more) {
        String[] all = Arrays.copyOf(words, words.length + more.length);
        System.arraycopy(more, 0, all, words.length, more.length);
        return all;
    }

    private static List<List<String>> phrases(String... phrases) {
        return Arrays.stream(phrases).map(phrase -> List.of(ArabicText.foldWords(phrase).split(" "))).toList();
    }

    private static Map<String, AssistantPeriod> folded(Map<String, AssistantPeriod> periods) {
        var folded = new LinkedHashMap<String, AssistantPeriod>();
        periods.forEach((phrase, period) -> folded.put(ArabicText.foldWords(phrase), period));
        return Map.copyOf(folded);
    }
}
