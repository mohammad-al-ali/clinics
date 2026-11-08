# Patient attachments

The owner requested a module for uploading and retrieving attachments. The
backend groups it under the attachments package in the existing Spring Boot
application. The module reuses the authenticated clinic context and patient
lookup, and owns its V2 Flyway migration. Spring Modulith is not installed.

## HTTP behavior

- POST /api/patients/{id}/attachments: multipart field file, one attachment per
  operation, 5 MiB maximum per file and 6 MiB maximum per request. Returns metadata.
- GET /api/patients/{id}/attachments: paged metadata, newest first.
- GET /api/patients/{id}/attachments/{attachmentId}: returns the original bytes
  as a download with no-store. There are no anonymous or public file URLs.

The contract is [OpenAPI](../backend/openapi.yaml). The session needs ROLE_DOCTOR;
uploads also require CSRF. Ownership is enforced by patient/clinic queries
and a composite foreign key. A file ID from a different patient or clinic returns
404. The original name is reduced to a display basename and stripped of control
characters. Accepted signatures are PDF, JPEG, and PNG; client-provided MIME type
is not trusted. Signature checking is not a full file validation or malware scan.

## Storage and scope

For local synthetic-data development, the file and its metadata are inserted
together in a MySQL row. Listings do not load file bytes. This avoids provisioning
an object store and allows a single atomic insert. Before using real patient data,
decide storage, retention/deletion, malware handling, and backup/restore policy.
No cloud storage is provisioned. Files attach to the patient; linking an
attachment to a specific dental visit is a separate workflow.
