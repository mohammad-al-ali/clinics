package com.clinics.assistant;

import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import com.fasterxml.jackson.databind.ObjectMapper;

@Configuration
@EnableConfigurationProperties(AssistantProperties.class)
class AssistantConfiguration {
    /** Without ASSISTANT_ENABLED=true and an API key the assistant reports itself unavailable. */
    @Bean
    AssistantModel assistantModel(AssistantProperties properties, ObjectMapper json) {
        return properties.configured() ? new OpenAiCompatibleModel(properties, json) : new DisabledAssistantModel();
    }
}
