package com.clinics.assistant;

/** Used when no provider is configured. Manual screens keep working. */
final class DisabledAssistantModel implements AssistantModel {
    @Override
    public boolean available() {
        return false;
    }

    @Override
    public boolean acceptsAudio() {
        return false;
    }

    @Override
    public Decision decide(Request request) {
        throw AssistantErrors.unavailable();
    }
}
