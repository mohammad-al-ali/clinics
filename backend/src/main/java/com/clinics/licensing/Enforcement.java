package com.clinics.licensing;

/**
 * What an unusable licence does. READ_ONLY keeps every read and refuses every write (D48); BLOCK refuses
 * everything but signing out and reading the account. Neither deletes data.
 */
public enum Enforcement {
    READ_ONLY, BLOCK
}
