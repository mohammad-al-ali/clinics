package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;
import com.clinics.assistant.AssistantField;
import com.clinics.assistant.AssistantScreen;
import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.constructor.SafeConstructor;

class ContractTest {
    @Test
    @SuppressWarnings("unchecked")
    void contractParsesHasUniqueOperationsAndResolvesItsLocalReferences() throws Exception {
        var options = new LoaderOptions();
        options.setAllowDuplicateKeys(false);
        Map<String, Object> specification;
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            specification = new Yaml(new SafeConstructor(options)).load(input);
        }
        assertThat(specification.get("openapi")).isEqualTo("3.0.3");
        var paths = (Map<String, Map<String, Object>>) specification.get("paths");
        Set<String> operationIds = new HashSet<>();
        paths.forEach((path, operations) -> operations.forEach((method, value) -> {
            if (Set.of("get", "post", "put", "patch", "delete").contains(method)) {
                var operation = (Map<String, Object>) value;
                assertThat(operationIds.add((String) operation.get("operationId"))).isTrue();
                assertThat((Map<?, ?>) operation.get("responses")).isNotEmpty();
            }
        }));
        assertThat(operationIds).hasSize(23);
        resolveReferences(specification, specification);
    }

    @Test
    @SuppressWarnings("unchecked")
    void assistantEnumsMatchTheJavaTypes() throws Exception {
        Map<String, Object> specification;
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            specification = new Yaml(new SafeConstructor(new LoaderOptions())).load(input);
        }
        var schemas = (Map<String, Map<String, Object>>) ((Map<String, Object>) specification.get("components")).get("schemas");
        assertThat((List<String>) schemas.get("AssistantScreen").get("enum"))
                .containsExactly(Arrays.stream(AssistantScreen.values()).map(Enum::name).toArray(String[]::new));
        assertThat((List<String>) schemas.get("AssistantField").get("enum"))
                .containsExactly(Arrays.stream(AssistantField.values()).map(Enum::name).toArray(String[]::new));
    }

    private void resolveReferences(Object node, Map<String, Object> root) {
        if (node instanceof Map<?, ?> map) {
            if (map.get("$ref") instanceof String reference) {
                assertThat(reference).startsWith("#/");
                Object target = root;
                for (String part : reference.substring(2).split("/")) {
                    assertThat(target).isInstanceOf(Map.class);
                    target = ((Map<?, ?>) target).get(part);
                    assertThat(target).as("Reference %s", reference).isNotNull();
                }
            }
            map.values().forEach(child -> resolveReferences(child, root));
        } else if (node instanceof Iterable<?> children) {
            children.forEach(child -> resolveReferences(child, root));
        }
    }
}
