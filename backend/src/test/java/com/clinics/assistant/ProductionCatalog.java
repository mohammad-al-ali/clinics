package com.clinics.assistant;

import java.lang.reflect.Constructor;
import java.util.ArrayList;
import org.springframework.context.annotation.ClassPathScanningCandidateComponentProvider;
import org.springframework.core.type.filter.AssignableTypeFilter;
import org.springframework.stereotype.Component;
import tools.jackson.databind.ObjectMapper;

/**
 * Builds the catalogue production builds, without Spring or a database: every {@code @Component}
 * that implements {@link AssistantAction}, found on the classpath as component scanning finds
 * them. Collaborators are null, so only names, descriptions, schemas and help may be used; never
 * call {@code resolve} on these actions.
 */
final class ProductionCatalog {
    private ProductionCatalog() {}

    static AssistantCatalog build(ObjectMapper json) {
        var scanner = new ClassPathScanningCandidateComponentProvider(false);
        scanner.addIncludeFilter(new AssignableTypeFilter(AssistantAction.class));
        var actions = new ArrayList<AssistantAction>();
        for (var candidate : scanner.findCandidateComponents("com.clinics")) {
            try {
                Class<?> type = Class.forName(candidate.getBeanClassName());
                if (!type.isAnnotationPresent(Component.class)) continue;
                Constructor<?> constructor = type.getDeclaredConstructors()[0];
                constructor.setAccessible(true);
                actions.add((AssistantAction) constructor.newInstance(new Object[constructor.getParameterCount()]));
            } catch (ReflectiveOperationException error) {
                throw new IllegalStateException("Cannot build " + candidate.getBeanClassName(), error);
            }
        }
        return new AssistantCatalog(actions, json);
    }
}
