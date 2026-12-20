package com.clinics.updates;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.BeforeEach;
import org.mockito.AdditionalAnswers;
import org.mockito.Mockito;
import org.springframework.dao.DataAccessResourceFailureException;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.simple.JdbcClient;

/**
 * The server keeps the owner's policy in memory so that a request does not read the database, on real MySQL: a change made
 * behind its back is not seen until the time to live passes or the cache is dropped, and a change that commits through the
 * application drops it at once.
 */
@SpringBootTest(properties = "server.servlet.session.cookie.secure=false")
class UpdatePoliciesCacheTest {
    @Autowired JdbcTemplate jdbc;
    @Autowired JdbcClient client;

    private final AtomicLong clock = new AtomicLong();

    @BeforeEach
    void cleanPolicy() {
        assertThat(jdbc.queryForObject("SELECT DATABASE()", String.class)).startsWith("clinics_test_");
        jdbc.update("DELETE FROM app_release");
        jdbc.update("UPDATE app_policy SET min_build = 0, maintenance_message = NULL, maintenance_until = NULL");
    }

    @Test
    void theCopyServesForItsTimeToLiveThenIsReadAgainAndADroppedCopyIsReadAtOnce() {
        UpdatePolicies policies = new UpdatePolicies(client, Duration.ofSeconds(30), clock::get);
        assertThat(policies.state(AppId.DOCTOR).minBuild()).isZero();

        jdbc.update("UPDATE app_policy SET min_build = 7 WHERE app = 'DOCTOR'");
        clock.addAndGet(Duration.ofSeconds(29).toNanos());
        assertThat(policies.state(AppId.DOCTOR).minBuild()).as("still the copy inside the time to live").isZero();

        clock.addAndGet(Duration.ofSeconds(2).toNanos());
        assertThat(policies.state(AppId.DOCTOR).minBuild()).as("read again once it passed").isEqualTo(7);

        jdbc.update("UPDATE app_policy SET min_build = 9 WHERE app = 'DOCTOR'");
        assertThat(policies.state(AppId.DOCTOR).minBuild()).as("fresh copy").isEqualTo(7);
        policies.invalidate();
        assertThat(policies.state(AppId.DOCTOR).minBuild()).as("dropped, so read at once").isEqualTo(9);
    }

    @Test
    void aFreshReadForAnAdministratorNeverUsesTheCopy() {
        UpdatePolicies policies = new UpdatePolicies(client, Duration.ofSeconds(30), clock::get);
        policies.state(AppId.DOCTOR);
        jdbc.update("UPDATE app_policy SET min_build = 4 WHERE app = 'DOCTOR'");
        assertThat(policies.state(AppId.DOCTOR).minBuild()).isZero();
        assertThat(policies.load(AppId.DOCTOR).minBuild()).isEqualTo(4);
    }

    @Test
    void anUnreadableDatabaseKeepsServingTheLastCopyAndNeverThrows() {
        JdbcClient flaky = Mockito.mock(JdbcClient.class, AdditionalAnswers.delegatesTo(client));
        UpdatePolicies policies = new UpdatePolicies(flaky, Duration.ofSeconds(30), clock::get);
        jdbc.update("UPDATE app_policy SET min_build = 3 WHERE app = 'DOCTOR'");
        assertThat(policies.state(AppId.DOCTOR).minBuild()).isEqualTo(3);

        Mockito.when(flaky.sql(Mockito.anyString())).thenThrow(new DataAccessResourceFailureException("down"));
        clock.addAndGet(Duration.ofSeconds(60).toNanos());
        assertThat(policies.state(AppId.DOCTOR).minBuild()).as("the last good copy, past its time to live").isEqualTo(3);

        UpdatePolicies never = new UpdatePolicies(flaky, Duration.ofSeconds(30), clock::get);
        assertThat(never.state(AppId.DOCTOR)).as("nothing read yet: enforce nothing").isEqualTo(UpdatePolicy.AppState.EMPTY);
    }
}
