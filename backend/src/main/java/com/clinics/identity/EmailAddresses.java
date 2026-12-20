package com.clinics.identity;

import java.util.Locale;

/**
 * The canonical form of an e-mail address, stored beside the address as typed ({@code accounts.email_canonical}, unique)
 * so that one person cannot register again with another spelling of the same mailbox. It lower-cases, removes a
 * {@code +tag} from the local part for every domain, and for gmail.com and googlemail.com also removes the dots and reads
 * both domains as gmail.com. It is an identity check, not a deliverability rule: sign-in still uses the address as typed.
 * Migration V26 backfills with the same rules in SQL; keep the two in step.
 */
final class EmailAddresses {
    private EmailAddresses() {}

    /** The canonical form of an address that is already trimmed and ASCII, or the lower-cased text when it has no local part. */
    static String canonical(String address) {
        String email = address.strip().toLowerCase(Locale.ROOT);
        int at = email.lastIndexOf('@');
        if (at < 1) return email;
        String local = email.substring(0, at);
        String domain = email.substring(at + 1);
        int plus = local.indexOf('+');
        if (plus > 0) local = local.substring(0, plus);
        if (domain.equals("gmail.com") || domain.equals("googlemail.com")) {
            String undotted = local.replace(".", "");
            if (!undotted.isEmpty()) local = undotted;
            domain = "gmail.com";
        }
        return local + "@" + domain;
    }
}
