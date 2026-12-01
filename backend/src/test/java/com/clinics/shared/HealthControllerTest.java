package com.clinics.shared;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import org.junit.jupiter.api.Test;
import org.springframework.jdbc.CannotGetJdbcConnectionException;
import org.springframework.jdbc.core.simple.JdbcClient;

/** The DOWN answer, which needs a database that is not there. The UP answer is tested with a real one. */
class HealthControllerTest {
    @Test
    void anUnreachableDatabaseAnswers503DownAndRevealsNothingElse() {
        JdbcClient jdbc = mock(JdbcClient.class);
        when(jdbc.sql("SELECT 1")).thenThrow(new CannotGetJdbcConnectionException("jdbc:mysql://secret-host/clinics refused"));

        var response = new HealthController(jdbc).health();

        assertThat(response.getStatusCode().value()).isEqualTo(503);
        assertThat(response.getBody()).containsExactlyEntriesOf(java.util.Map.of("status", "DOWN"));
        assertThat(response.getHeaders().getCacheControl()).contains("no-store");
    }
}
