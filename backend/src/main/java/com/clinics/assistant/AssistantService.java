package com.clinics.assistant;

import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import java.util.stream.StreamSupport;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import com.clinics.assistant.AssistantCatalog.ReplyKind;
import com.clinics.assistant.AssistantDtos.Answer;
import com.clinics.assistant.AssistantDtos.AnswerItem;
import com.clinics.assistant.AssistantDtos.Capabilities;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Context;
import com.clinics.assistant.AssistantDtos.FollowUp;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.assistant.AssistantDtos.Result;
import com.clinics.assistant.AssistantDtos.Status;
import com.clinics.assistant.AssistantModel.Call;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.patients.PatientLookup;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;

/**
 * Interprets one request: a fixed rule or one model call picks registered functions, then
 * read-only resolution against the caller's clinic. Returns a draft, a question for the doctor, or
 * an answer written by the server. Never writes, stores, or logs the request content.
 *
 * <p>Using it needs ASSISTANT_USE, and it obeys the caller's other permissions
 * (docs/STAFF_ACCESS.md): a function the caller may not use is not offered to the model, and a
 * request for one, whoever read it, gets the fixed "cannot do this" reply instead of a draft.
 */
@Service
public class AssistantService {
    static final int MAX_TRANSCRIPT = 500;
    private static final Logger log = LoggerFactory.getLogger(AssistantService.class);

    private final AssistantCatalog catalog;
    private final ToolSelector selector;
    private final AssistantModel model;
    private final AssistantLimits limits;
    private final DraftResolver resolver;
    private final PatientLookup patients;
    private final ClinicQuestions questions;

    public AssistantService(AssistantCatalog catalog, ToolSelector selector, AssistantModel model,
                            AssistantLimits limits, DraftResolver resolver, PatientLookup patients,
                            ClinicQuestions questions) {
        this.catalog = catalog;
        this.selector = selector;
        this.model = model;
        this.limits = limits;
        this.resolver = resolver;
        this.patients = patients;
        this.questions = questions;
    }

    /** The list of what the assistant can do holds only what this caller may do. */
    public Capabilities capabilities(Actor actor) {
        actor.require(Permission.ASSISTANT_USE);
        boolean enabled = model.available();
        return new Capabilities(enabled, enabled && model.acceptsAudio(), WavClip.MAX_SECONDS, WavClip.MAX_BYTES,
                MAX_TRANSCRIPT, catalog.help(actor.permissions()));
    }

    public Result fromText(Actor actor, AssistantDtos.TextRequest request) {
        actor.require(Permission.ASSISTANT_USE);
        return interpret(actor, request.requestId(), request.context(), request.action(), request.transcript().strip(), null);
    }

    public Result fromAudio(Actor actor, AssistantDtos.AudioRequest request, byte[] audio) {
        actor.require(Permission.ASSISTANT_USE);
        if (!model.available() || !model.acceptsAudio()) throw AssistantErrors.unavailable();
        WavClip clip = WavClip.parse(audio);
        if (clip.tooShort()) return Result.answered(request.requestId(), "", AssistantAnswers.noSpeech());
        return interpret(actor, request.requestId(), request.context(), request.action(), null, clip.bytes());
    }

    /** Answers a question again for the patient the doctor picked. No model call and no quota. */
    public Result answer(Actor actor, AssistantDtos.AnswerRequest request) {
        actor.require(Permission.ASSISTANT_USE);
        PatientService.Patient patient = patients.get(actor, request.patientId().toString());
        ZonedDateTime now = ZonedDateTime.now(ZoneId.of(actor.clinic().timezone()));
        var resolution = new Resolution(actor, now.toLocalDate(), new Context(AssistantScreen.TODAY, null, null, null), null);
        List<AnswerItem> help = catalog.help(actor.permissions());
        Answer answer = resolver.read(() -> questions.answer(resolution, request.question(), patient, help));
        log.info("Assistant answer metric={} kind={}", request.question().metric(), answer.kind());
        return Result.answered(request.requestId(), "", answer);
    }

    private Result interpret(Actor actor, UUID requestId, Context context, String hint,
                             String transcript, byte[] wav) {
        if (!model.available()) throw AssistantErrors.unavailable();
        Set<Permission> held = actor.permissions();
        PatientService.Patient current = context.patientId() == null ? null
                : patients.get(actor, context.patientId().toString());
        ZonedDateTime now = ZonedDateTime.now(ZoneId.of(actor.clinic().timezone()));
        var resolution = new Resolution(actor, now.toLocalDate(), context, current);
        long started = System.nanoTime();
        // A pinned function the caller may not use is refused here, before any model call or quota.
        if (hint != null && catalog.toolsFor(hint).isPresent() && !catalog.allowed(hint, held)) {
            log.info("Assistant request mode=refused function={}", hint);
            return Result.answered(requestId, transcript == null ? "" : transcript,
                    AssistantAnswers.notPermitted(catalog.help(held)));
        }
        // Words that a fixed rule reads with certainty need no model call and no model quota (D45).
        // A pinned action and audio always go to the model. The rule's call is then run exactly as
        // a model's call is, below.
        Optional<Call> rule = hint == null && transcript != null
                ? RuleRouter.route(transcript, resolution.today()).filter(call -> catalog.known(call.function()))
                : Optional.empty();
        List<Call> calls;
        Object offeredCount = "none";
        AssistantModel.Usage usage = AssistantModel.Usage.UNKNOWN;
        if (rule.isPresent()) {
            calls = List.of(rule.get());
        } else {
            // A pinned action is offered alone. Otherwise the words decide which functions are worth
            // offering; audio has no words yet, so it gets them all. Either way only functions the
            // caller may use are offered.
            List<AssistantModel.Tool> tools = hint == null ? selector.select(transcript, context.screen(), held)
                    : catalog.toolsFor(hint, held).orElseThrow(() -> ApiException.invalid("Unknown assistant action."));
            Set<String> offered = tools.stream().map(AssistantModel.Tool::name).collect(Collectors.toSet());
            AssistantModel.Request request = modelRequest(tools, now, context, current != null, transcript, wav);
            AssistantModel.Decision decision;
            try (var permit = limits.acquire(actor.accountId())) {
                decision = model.decide(request);
            }
            // Functions that were not offered are dropped: the model cannot reach anything else. A
            // registered function the caller may not use is kept only so that it is refused below
            // with the "cannot do this" reply rather than as not understood.
            calls = decision.calls().stream().filter(call -> offered.contains(call.function())
                    || catalog.known(call.function()) && !catalog.allowed(call.function(), held)).toList();
            offeredCount = tools.size();
            usage = decision.usage();
        }
        String heard = transcript != null ? transcript : heard(calls);
        Result result = respond(requestId, heard, calls, resolution);
        // Metadata only: never the transcript, the heard text, or any field value. A rule offers no
        // functions and spends no tokens, so those fields say "none" and "unknown", never zero.
        log.info("Assistant request mode={} tools={} function={} status={} kind={} reason={} ms={} promptTokens={} "
                        + "completionTokens={} cachedTokens={}", rule.isPresent() ? "rule" : wav == null ? "text" : "audio",
                offeredCount, calls.isEmpty() ? "none" : calls.stream().map(Call::function).collect(Collectors.joining("+")),
                result.status(), result.answer() == null ? null : result.answer().kind(), result.reason(),
                (System.nanoTime() - started) / 1_000_000, tokens(usage, usage.promptTokens()),
                tokens(usage, usage.completionTokens()), tokens(usage, usage.cachedTokens()));
        return result;
    }

    /**
     * The model request as production sends it: the fixed instructions, the offered functions,
     * then the request's own context and words. The evaluation and size tests build theirs here
     * too, so they measure what production sends.
     */
    static AssistantModel.Request modelRequest(List<AssistantModel.Tool> tools, ZonedDateTime now, Context context,
                                               boolean patientOpen, String transcript, byte[] wav) {
        return new AssistantModel.Request(AssistantPrompt.SYSTEM, tools,
                AssistantPrompt.context(now, context, patientOpen), transcript, wav);
    }

    /** A token count for the log, or "unknown" when the provider reported none. */
    private static Object tokens(AssistantModel.Usage usage, int count) {
        return usage.known() ? count : "unknown";
    }

    /**
     * Greetings, thanks and other replies give way to real work in the same utterance. Several
     * questions are answered together; otherwise the first request is prepared and the others
     * are offered as follow-ups the doctor can run next.
     */
    private Result respond(UUID requestId, String heard, List<Call> calls, Resolution resolution) {
        Set<Permission> held = resolution.actor().permissions();
        List<AnswerItem> help = catalog.help(held);
        if (calls.isEmpty()) return Result.answered(requestId, heard, AssistantAnswers.notUnderstood(help));
        List<Call> work = calls.stream().filter(call -> !AssistantCatalog.REPLY.equals(call.function())).toList();
        if (work.isEmpty()) {
            ReplyKind kind = Slots.enumValue(calls.get(0).arguments(), "kind", ReplyKind.class).orElse(ReplyKind.NOT_UNDERSTOOD);
            return Result.answered(requestId, heard, AssistantAnswers.reply(kind, help));
        }
        var outcomes = new ArrayList<Outcome>();
        if (work.size() > 1 && work.stream().allMatch(call -> AssistantCatalog.QUESTION.equals(call.function()))) {
            work.forEach(call -> outcomes.add(run(call, resolution)));
            if (outcomes.stream().allMatch(outcome -> outcome instanceof Outcome.Answered)) {
                return Result.answered(requestId, heard, AssistantAnswers.combine(
                        outcomes.stream().map(outcome -> ((Outcome.Answered) outcome).answer()).toList()));
            }
        }
        Outcome first = outcomes.isEmpty() ? run(work.get(0), resolution) : outcomes.get(0);
        List<FollowUp> followUps = work.stream().skip(1).filter(call -> catalog.allowed(call.function(), held))
                .map(this::followUp).flatMap(Optional::stream).toList();
        return result(requestId, heard, first, followUps.isEmpty() ? null : followUps);
    }

    /** Runs one call, whoever made it: a rule, or the model. The permission check here covers both. */
    private Outcome run(Call call, Resolution resolution) {
        Set<Permission> held = resolution.actor().permissions();
        List<AnswerItem> help = catalog.help(held);
        if (AssistantCatalog.ASK_CLARIFICATION.equals(call.function())) {
            List<Choice> choices = StreamSupport.stream(call.arguments().path("options").spliterator(), false)
                    .map(option -> catalog.action(option.asString(null))).flatMap(Optional::stream).distinct()
                    .filter(action -> catalog.allowed(action.name(), held))
                    .limit(3).map(action -> Choice.action(action.name(), action.label())).toList();
            return choices.size() < 2 ? Outcome.answered(AssistantAnswers.notUnderstood(help))
                    : Outcome.choose(Reason.INTENT_AMBIGUOUS, null, choices);
        }
        if (AssistantCatalog.QUESTION.equals(call.function())) {
            return resolver.read(() -> questions.answer(resolution, call.arguments(), help));
        }
        return catalog.action(call.function())
                .map(action -> catalog.allowed(action.name(), held)
                        ? resolver.read(() -> action.resolve(resolution, call.arguments()))
                        : Outcome.answered(AssistantAnswers.notPermitted(help)))
                .orElseGet(() -> Outcome.answered(AssistantAnswers.notUnderstood(help)));
    }

    private Optional<FollowUp> followUp(Call call) {
        String heard = Slots.display(call.arguments(), "heard", MAX_TRANSCRIPT);
        if (heard.isBlank()) return Optional.empty();
        return catalog.label(call.function()).map(label -> new FollowUp(call.function(), label, heard));
    }

    private static Result result(UUID requestId, String heard, Outcome outcome, List<FollowUp> followUps) {
        return switch (outcome) {
            case Outcome.Ready ready -> new Result(requestId, Status.DRAFT, heard, ready.note(), ready.draft(), null,
                    null, null, followUps);
            case Outcome.Choose choose -> new Result(requestId, Status.NEEDS_CLARIFICATION, heard, choose.reason(),
                    choose.partial(), choose.choices(), null, null, followUps);
            case Outcome.AskPatient ask -> new Result(requestId, Status.NEEDS_CLARIFICATION, heard,
                    Reason.PATIENT_AMBIGUOUS, null, ask.choices(), null, ask.question(), followUps);
            case Outcome.Answered answered -> new Result(requestId, Status.ANSWER, heard, null, null, null,
                    answered.answer(), null, followUps);
        };
    }

    /** What the model understood, request by request, when the dentist spoke. */
    private static String heard(List<Call> calls) {
        return calls.stream().map(call -> Slots.display(call.arguments(), "heard", MAX_TRANSCRIPT))
                .filter(text -> !text.isBlank()).distinct().collect(Collectors.joining("، "));
    }
}
