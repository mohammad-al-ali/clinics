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

## App screen (D29)
- The patient record has a «الملفات» card: the files newest first, with name, date, and size, and «إضافة ملف».
- «إضافة ملف» offers the camera («للأشعة وصور الفم»), the gallery, or the device's files. Photos are scaled to at most 2400 px and re-encoded at 85% quality, so a phone photo stays under 5 MiB.
- The app checks the type from the file's first bytes (PDF, JPEG, or PNG) and the size (5 MiB) before uploading, and says why a file is refused. The server checks again.
- Images open in a viewer that zooms and pans. PDFs open in a new browser tab on the web. Opening a PDF on Android is not built yet and says so; sharing arrives with the Android release.
- Not built: linking a file to a visit, renaming, or deleting (the API has none).
