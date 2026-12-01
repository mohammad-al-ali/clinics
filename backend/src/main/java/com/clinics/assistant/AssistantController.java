package com.clinics.assistant;

import java.io.IOException;
import org.springframework.http.MediaType;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import com.clinics.identity.ClinicContext;
import jakarta.validation.Valid;

@RestController
@RequestMapping("/api/assistant")
public class AssistantController {
    private final ClinicContext clinics;
    private final AssistantService assistant;

    public AssistantController(ClinicContext clinics, AssistantService assistant) {
        this.clinics = clinics;
        this.assistant = assistant;
    }

    @GetMapping("/capabilities")
    public AssistantDtos.Capabilities capabilities(Authentication auth) {
        return assistant.capabilities(clinics.current(auth));
    }

    @PostMapping(path = "/drafts", consumes = MediaType.APPLICATION_JSON_VALUE)
    public AssistantDtos.Result fromText(Authentication auth, @Valid @RequestBody AssistantDtos.TextRequest request) {
        return assistant.fromText(clinics.current(auth), request);
    }

    @PostMapping(path = "/answers", consumes = MediaType.APPLICATION_JSON_VALUE)
    public AssistantDtos.Result answer(Authentication auth, @Valid @RequestBody AssistantDtos.AnswerRequest request) {
        return assistant.answer(clinics.current(auth), request);
    }

    @PostMapping(path = "/drafts/audio", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public AssistantDtos.Result fromAudio(Authentication auth, @RequestPart("audio") MultipartFile audio,
                                          @Valid @RequestPart("request") AssistantDtos.AudioRequest request)
            throws IOException {
        if (audio.getSize() > WavClip.MAX_BYTES) throw AssistantErrors.audioTooLarge();
        return assistant.fromAudio(clinics.current(auth), request, audio.getBytes());
    }
}
