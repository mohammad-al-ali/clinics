package com.clinics.legal;

import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.shared.ApiException;

/**
 * The terms of use and the privacy policy (D103). The owner publishes each as numbered versions; the current one of a
 * kind is the highest version. An account (the doctor and each member of the staff, each for themselves) accepts a
 * version by its number, and only the current number is accepted, so nobody agrees to a text they were not shown.
 * Nothing is cached: every answer is read from the database, so a new version applies to the very next request.
 */
@Service
public class LegalDocuments {
    /** The longest text of one document, in characters after trimming. */
    public static final int MAX_BODY = 60_000;

    public enum Kind {
        TERMS, PRIVACY;

        /** The kind as the administrator's path names it: {@code terms} or {@code privacy}, in lower case only. */
        public static Optional<Kind> ofPath(String segment) {
            for (Kind kind : values()) {
                if (kind.name().toLowerCase(Locale.ROOT).equals(segment)) return Optional.of(kind);
            }
            return Optional.empty();
        }
    }

    /** One published version. {@code publishedAt} is UTC. */
    public record Doc(int version, Instant publishedAt, String body) {}

    /** A document of each kind, or null where there is none to show. */
    public record Pair(Doc terms, Doc privacy) {}

    /** A version of a kind that an account is about to be recorded as having accepted. */
    public record Acceptance(Kind kind, int version) {}

    private final JdbcClient jdbc;

    public LegalDocuments(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** The current version of each kind; null for a kind that was never published. */
    public Pair current() {
        return new Pair(current(Kind.TERMS).orElse(null), current(Kind.PRIVACY).orElse(null));
    }

    public Optional<Doc> current(Kind kind) {
        return jdbc.sql("SELECT version, published_at, body FROM legal_documents WHERE kind = :kind ORDER BY version DESC LIMIT 1")
                .param("kind", kind.name())
                .query((rs, row) -> new Doc(rs.getInt("version"),
                        rs.getObject("published_at", LocalDateTime.class).toInstant(ZoneOffset.UTC), rs.getString("body")))
                .optional();
    }

    /** For each kind, the current document when this account has not accepted that exact version; otherwise null. */
    public Pair pending(String accountId) {
        return new Pair(pending(accountId, Kind.TERMS), pending(accountId, Kind.PRIVACY));
    }

    private Doc pending(String accountId, Kind kind) {
        Optional<Doc> current = current(kind);
        if (current.isEmpty()) return null;
        boolean accepted = jdbc.sql("SELECT COUNT(*) FROM legal_acceptances WHERE account_id = :account AND kind = :kind AND version = :version")
                .param("account", accountId).param("kind", kind.name()).param("version", current.get().version())
                .query(Long.class).single() > 0;
        return accepted ? null : current.get();
    }

    /**
     * A signed-in person accepts what the app showed them. Every number given must be that kind's current version,
     * otherwise 409 LEGAL_VERSION_STALE and nothing at all is recorded, not even the kind that was right: the app
     * reads the pending documents again and shows the new text. Accepting a version twice keeps the first time.
     */
    @Transactional
    public void accept(String accountId, Integer terms, Integer privacy) {
        if (terms == null && privacy == null) throw ApiException.invalid("Name the version of at least one document.");
        var accepted = new ArrayList<Acceptance>();
        accepted.addAll(matching(Kind.TERMS, terms));
        accepted.addAll(matching(Kind.PRIVACY, privacy));
        record(accountId, accepted);
    }

    private List<Acceptance> matching(Kind kind, Integer version) {
        if (version == null) return List.of();
        Optional<Doc> current = current(kind);
        if (current.isEmpty() || current.get().version() != version) {
            throw new ApiException(HttpStatus.CONFLICT, "LEGAL_VERSION_STALE",
                    "The document changed or is not published. Read the current version and accept it.");
        }
        return List.of(new Acceptance(kind, version));
    }

    /**
     * What a doctor registering a clinic must have accepted: for each kind that has a published document, its current
     * version, otherwise 400 LEGAL_ACCEPTANCE_REQUIRED. A kind with no published document asks nothing and its number is
     * ignored. Returns what to {@link #record} for the new account, in the transaction that creates it.
     */
    public List<Acceptance> requireCurrent(Integer acceptedTerms, Integer acceptedPrivacy) {
        var accepted = new ArrayList<Acceptance>();
        required(Kind.TERMS, acceptedTerms).ifPresent(accepted::add);
        required(Kind.PRIVACY, acceptedPrivacy).ifPresent(accepted::add);
        return accepted;
    }

    private Optional<Acceptance> required(Kind kind, Integer accepted) {
        Optional<Doc> current = current(kind);
        if (current.isEmpty()) return Optional.empty();
        if (accepted == null || accepted != current.get().version()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "LEGAL_ACCEPTANCE_REQUIRED",
                    "Accept the current terms of use and privacy policy to register.");
        }
        return Optional.of(new Acceptance(kind, accepted));
    }

    /** Stores the acceptances of an account. Call it inside the caller's transaction. */
    public void record(String accountId, List<Acceptance> accepted) {
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
        for (Acceptance acceptance : accepted) {
            // The same version again keeps the row as it is: the first time is the one that counts.
            jdbc.sql("""
                    INSERT INTO legal_acceptances (account_id, kind, version, accepted_at)
                    VALUES (:account, :kind, :version, :now)
                    ON DUPLICATE KEY UPDATE version = version
                    """).param("account", accountId).param("kind", acceptance.kind().name())
                    .param("version", acceptance.version()).param("now", now).update();
        }
    }

    /**
     * The owner publishes a new version: the trimmed text, 1 to {@link #MAX_BODY} characters. Text identical to the
     * current version answers 409 DATA_CONFLICT and makes no version, so nobody is asked to accept the same words again.
     * Two publications at once cannot both take the same number: the primary key refuses the second (409 DATA_CONFLICT).
     */
    @Transactional
    public Doc publish(Kind kind, String body, String adminId) {
        String text = body == null ? "" : body.strip();
        if (text.isEmpty() || text.length() > MAX_BODY) {
            throw ApiException.invalid("The text is required, at most " + MAX_BODY + " characters.");
        }
        Optional<Doc> current = current(kind);
        if (current.isPresent() && current.get().body().equals(text)) {
            throw ApiException.conflict("DATA_CONFLICT", "Nothing changed: the text is the current version.");
        }
        int version = current.map(Doc::version).orElse(0) + 1;
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
        jdbc.sql("""
                INSERT INTO legal_documents (kind, version, body, published_at, published_by)
                VALUES (:kind, :version, :body, :now, :admin)
                """).param("kind", kind.name()).param("version", version).param("body", text).param("now", now)
                .param("admin", adminId).update();
        return new Doc(version, now.toInstant(ZoneOffset.UTC), text);
    }
}
