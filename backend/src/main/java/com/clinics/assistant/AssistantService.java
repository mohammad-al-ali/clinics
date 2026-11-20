package com.clinics.assistant;

import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.stream.StreamSupport;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import com.clinics.assistant.AssistantDtos.Capabilities;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Context;
import com.clinics.assistant.AssistantDtos.Reason;
import com.clinics.assistant.AssistantDtos.Result;
import com.clinics.assistant.AssistantDtos.Status;
import com.clinics.identity.ClinicContext;
import com.clinics.patients.PatientLookup;
import com.clinics.patients.PatientService;
import com.clinics.shared.ApiException;
import com.fasterxml.jackson.databind.JsonNode;

/**
 * Interprets one request: one model call that picks a registered action, then read-only
 * resolution against the doctor's clinic. Returns a draft; never writes, stores, or logs
 * the request content.
 */
@Service
public class AssistantService {
    static final int MAX_TRANSCRIPT = 500;
    private static final Logger log = LoggerFactory.getLogger(AssistantService.class);

    private final AssistantCatalog catalog;
    private final AssistantModel model;
    private final AssistantLimits limits;
    private final DraftResolver resolver;
    private final PatientLookup patients;

    public AssistantService(AssistantCatalog catalog, AssistantModel model, AssistantLimits limits,
                            DraftResolver resolver, PatientLookup patients) {
        this.catalog = catalog;
        this.model = model;
        this.limits = limits;
        this.resolver = resolver;
        this.patients = patients;
    }

    public Capabilities capabilities() {
        boolean enabled = model.available();
        return new Capabilities(enabled, enabled && model.acceptsAudio(), WavClip.MAX_SECONDS, WavClip.MAX_BYTES,
                MAX_TRANSCRIPT);
    }

    public Result fromText(ClinicContext.Clinic clinic, AssistantDtos.TextRequest request) {
        return interpret(clinic, request.requestId(), request.context(), request.action(), request.transcript().strip(), null);
    }

    public Result fromAudio(ClinicContext.Clinic clinic, AssistantDtos.AudioRequest request, byte[] audio) {
        if (!model.available() || !model.acceptsAudio()) throw AssistantErrors.unavailable();
        WavClip clip = WavClip.parse(audio);
        if (clip.tooShort()) {
            return new Result(request.requestId(), Status.UNSUPPORTED, "", Reason.NO_SPEECH, null, null);
        }
        return interpret(clinic, request.requestId(), request.context(), request.action(), null, clip.bytes());
    }

    private Result interpret(ClinicContext.Clinic clinic, UUID requestId, Context context, String hint,
                             String transcript, byte[] wav) {
        if (!model.available()) throw AssistantErrors.unavailable();
        PatientService.Patient current = context.patientId() == null ? null
                : patients.get(clinic.id(), context.patientId().toString());
        List<AssistantModel.Tool> tools = hint == null ? catalog.allTools()
                : catalog.toolsFor(catalog.action(hint).orElseThrow(() -> ApiException.invalid("Unknown assistant action.")));
        ZonedDateTime now = ZonedDateTime.now(ZoneId.of(clinic.timezone()));
        String system = AssistantPrompt.system(now, context, current != null);

        long started = System.nanoTime();
        AssistantModel.Decision decision;
        try (var permit = limits.acquire(clinic.doctorId())) {
            decision = model.decide(new AssistantModel.Request(system, tools, transcript, wav));
        }
        String heard = transcript != null ? transcript : Slots.display(decision.arguments(), "heard", MAX_TRANSCRIPT);
        Outcome outcome = outcome(decision, new Resolution(clinic, now.toLocalDate(), context, current));
        Result result = switch (outcome) {
            case Outcome.Ready ready -> new Result(requestId, Status.DRAFT, heard, ready.note(), ready.draft(), null);
            case Outcome.Choose choose ->
                    new Result(requestId, Status.NEEDS_CLARIFICATION, heard, choose.reason(), choose.partial(), choose.choices());
            case Outcome.Refused refused -> new Result(requestId, Status.UNSUPPORTED, heard, refused.reason(), null, null);
        };
        // Metadata only: never the transcript, the heard text, or any field value.
        log.info("Assistant request mode={} function={} status={} reason={} ms={}", wav == null ? "text" : "audio",
                catalog.known(decision.function()) ? decision.function() : "other", result.status(), result.reason(),
                (System.nanoTime() - started) / 1_000_000);
        return result;
    }

    private Outcome outcome(AssistantModel.Decision decision, Resolution resolution) {
        if (decision.function() == null) return new Outcome.Refused(Reason.NOT_UNDERSTOOD);
        if (decision.multiple()) return new Outcome.Refused(Reason.MULTIPLE_REQUESTS);
        JsonNode arguments = decision.arguments();
        if (AssistantCatalog.CANNOT_PREPARE.equals(decision.function())) {
            String reason = arguments.path("reason").asText("");
            return new Outcome.Refused(AssistantCatalog.REFUSALS.stream().filter(value -> value.name().equals(reason))
                    .findFirst().orElse(Reason.NOT_UNDERSTOOD));
        }
        if (AssistantCatalog.ASK_CLARIFICATION.equals(decision.function())) {
            List<Choice> choices = StreamSupport.stream(arguments.path("options").spliterator(), false)
                    .map(option -> catalog.action(option.asText(null))).flatMap(Optional::stream).distinct()
                    .limit(3).map(action -> Choice.action(action.name(), action.label())).toList();
            return choices.size() < 2 ? new Outcome.Refused(Reason.NOT_UNDERSTOOD)
                    : Outcome.choose(Reason.INTENT_AMBIGUOUS, null, choices);
        }
        return catalog.action(decision.function())
                .map(action -> resolver.resolve(action, resolution, arguments))
                .orElse(new Outcome.Refused(Reason.NOT_UNDERSTOOD));
    }
}
