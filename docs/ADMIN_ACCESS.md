# Administrators and trusted phones (D92)

Status: **decided by the owner on 2026-12-22. Increment 1 (server) is written and committed locally (not compiled, not run: nothing is pushed, so no CI has seen it); increment 2 (the admin app screens and Dart client, a prototype on demo data with a demo fingerprint) is written and committed locally on the same terms; increment 3 (the Android native side) is not built.** Work is on the branch `feature/device-trust-biometric`, not pushed
until the owner says so. It covers the administration app only (the doctors' app keeps its eight-digit PIN, D60 and D61).

## What the eight codes are
When an administrator links an authenticator app, the server issues **eight single-use recovery codes**, shown once
(`AdminAccounts.RECOVERY_CODES`). Each works once in place of the six-digit authenticator code if the phone or the authenticator is lost.
They are unrelated to the doctors' eight-digit PIN.

## Several administrators (owner: "like me, exactly")
Today the first administrator is made at start-up from `CLINICS_ADMIN_USERNAME` and `CLINICS_ADMIN_PASSWORD`, only when there is none; no
other way to add one exists, and all administrators have equal power.
- A signed-in administrator can **add an administrator** from the app: a username and a temporary password the server generates and shows once
  (the new person changes it at the first sign-in), a status of ACTIVE or DISABLED, and the same powers as every administrator.
- The new administrator signs in with the temporary password, links an authenticator, saves the recovery codes, and then may enable the
  fingerprint on a phone. Nobody else ever sees their password, authenticator secret, or recovery codes.
- An administrator can be **disabled** (not deleted: the audit keeps the name) by another one; disabling ends every session and revokes every
  trusted phone of that person. The last active administrator cannot be disabled, and nobody disables themselves.
- Adding, disabling, and re-enabling an administrator is audited in the hash-chained admin audit, and needs a recent second factor
  (the authenticator code or the fingerprint, below).

## The fingerprint on a trusted phone (owner: the code only at the first sign-in on a phone)
1. A full sign-in (password, then the six-digit code) on a phone ends with an offer «تفعيل البصمة على هذا الهاتف».
2. On accepting, the app creates an **ECDSA P-256 key in the Android Keystore** that can be used only after a strong biometric check of that
   phone, and sends the public key and a label of the phone. The server stores it as a **trusted device** of that administrator.
3. Later sign-ins on that phone ask for the fingerprint only: the app asks the server for a one-use challenge (60 seconds), signs it after the
   biometric check, and the server verifies the signature with the stored public key and issues a full session whose second factor counts as
   proven. No password and no code are typed. The private key never leaves the phone and no reusable secret is stored on it.
4. **Sensitive actions** (resetting a doctor's PIN, a licence change, adding or disabling an administrator, a mandatory release, a password
   change, new recovery codes) need a recent second factor today. The owner chose that **the fingerprint is enough for all of them**: a
   fresh signed challenge counts as the second factor for five minutes, exactly as the authenticator code does. The authenticator code still
   works, and is the only way on a phone that is not trusted.
5. **Revocation.** The app lists the trusted phones (label, added, last used) and revokes any. Changing the password, disabling the
   administrator, renewing the recovery codes, and signing out of all devices revoke every trusted phone. A phone unused for **90 days** stops
   being trusted (an engineering default for the owner to change). New biometrics enrolled on the phone invalidate the key.
6. Failures use the existing durable throttle; a wrong signature never reveals why. Every enrolment, use, and revocation is audited.

Residual risk, accepted by the owner: a stolen phone that is unlocked and enrolled with the thief's own fingerprint cannot sign in (the key is
tied to the biometrics enrolled when it was created), but a stolen phone with the owner's fingerprint under duress can do everything, as the
authenticator on the same phone could. The revoke list and the 90-day rule limit a lost phone; the owner should still revoke it at once.

## Increments
1. **Server (written, unverified):** migration V31 (`admin_device`, `admin_device_challenge`, `admin_user.must_change_password`, a
   `PASSWORD_CHANGE` session kind; the status ACTIVE or DISABLED already existed). Under `/admin/api`: `POST/GET /admins`, `POST /admins/{id}/disable|enable`;
   `POST /auth/password/initial` (the forced first password change: login answers `PASSWORD_CHANGE_REQUIRED`, then enrolment as before);
   `POST/GET /devices`, `DELETE /devices/{id}`; `POST /auth/device/challenge`, `/auth/device/login`, `/auth/device/step-up`. Tests and openapi done.
   **What the phone signs** (UTF-8, five lines joined by `\n`, no trailing newline, SHA256withECDSA, DER signature, base64): `clinics-admin-device-v1`,
   `login` or `step-up`, the device id in lower case, the admin id in lower case, the challenge exactly as issued. The purpose line stops a login
   signature being replayed as a step-up. Limits: five active phones per administrator, 20 live challenges per address, a challenge lives 60 seconds
   and is consumed by the first attempt; every refusal is the same 401 `DEVICE_PROOF_REFUSED`; the 90 days count from the last use.
2. **Admin app (written, unverified, owner review pending):** «المديرون» (list, add with the one-time password, disable and enable), «الأجهزة الموثوقة»
   (list, revoke, a switch, the 90-day note), the one-time offer «تفعيل البصمة» after a full sign-in (remembered if declined), «الدخول بالبصمة» on the
   sign-in screen with a clean fallback, the forced first password change, and the fingerprint as the proof in the existing guarded confirmations. One
   trusted record per phone. Not yet on the fingerprint: the typed-code flows for a doctor's PIN reset, a licence revoke, a password change and new
   recovery codes. The demo uses a simulated prompt. A trusted phone keeps a Keystore key plus a record of ids (no secret).
3. **Android native signing:** a small Kotlin channel using BiometricPrompt and the Keystore (or a maintained package after checking its
   licence and maintenance), with the owner's approval before any download.

## Native channel the Android side must implement (increment 3)
MethodChannel `clinics_admin/device_keys`: `isAvailable` (bool, a strong biometric enrolled), `phoneModel` (String), `createKey` (after a BiometricPrompt, a new
ECDSA P-256 key with user authentication required and invalidated by new biometrics; returns the base64 X.509 public key), `sign` ({message}; UTF-8, SHA256withECDSA
through a CryptoObject-bound BiometricPrompt; returns the base64 DER signature), `deleteKey`, `readTrusted`/`saveTrusted`/`forgetTrusted` ({deviceId, adminId,
username}, app-private storage), `offerDeclined`/`declineOffer`. Failures are a PlatformException with code `CANCELLED`, `KEY_INVALIDATED` or `UNAVAILABLE`.
It needs `androidx.biometric` (Google, Apache-2.0): ask the owner before the download.
