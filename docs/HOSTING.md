# Hosting

Status on 2026-11-30: AWS is no longer the plan. The owner chose free services first (Render for the server) and paid hosting before real patient data (D52). The database host is pending, and nothing is provisioned. The AWS notes below are kept as history only.

## Free options checked on 2026-11-30

Facts read from each provider's own pages on that date. Prices and terms change; re-check before acting. Whether sign-up or payment works from Syria was not stated anywhere and is untested.

| Service | What the page says |
| --- | --- |
| Render free web service | 0.1 CPU and 512 MB. Sleeps after 15 minutes without traffic and takes about a minute to wake. 750 free hours a month. Custom domain and TLS included. No persistent disk. Paid from USD 7 a month. |
| **Render terms, section 1.7** | **The user must not be a citizen or resident of, or located in, Cuba, Iran, North Korea, or Syria. A breach ends the account at once.** |
| Aiven free MySQL | Retired. No new free MySQL services since 2026-11-06. MySQL from USD 5 a month. |
| TiDB Cloud Starter | Free: 5 GiB and 50 million request units a month, no card. MySQL-compatible, with differences: CHECK constraints off by default, no triggers or `SKIP LOCKED`, default collation `utf8mb4_bin`, non-sequential AUTO_INCREMENT. TLS required. Daily backup kept one day. Terms name no country. |
| Supabase free | PostgreSQL only. 500 MB, paused after a week without use, no backups. Paid from USD 25 a month. Terms name no country. |
| Hostinger VPS (KVM 1) | Not free: 1 vCPU, 4 GB RAM, 50 GB disk, Docker supported. USD 6.49 a month with 24 months prepaid, renewing at USD 11.99. Its sanctions clause does not name Syria. |

The owner chose Render on 2026-12-01 while confirming he is in Syria, which section 1.7 forbids. Nothing is deployed there. See D57.

Open points:
- 512 MB is small for Spring Boot. It needs a small heap and will start slowly on 0.1 CPU. Not measured.
- TiDB has not been tried with this schema or with Flyway. The migrations use CHECK constraints, and the booking code uses `SELECT ... FOR UPDATE`.
- No free option keeps backups worth relying on. Free hosting is for demonstration with fictional data only.

## Earlier AWS notes (superseded)

Earlier status: AWS selected; free-plan balance and remaining days observed in an owner-supplied screenshot. Services remain unverified.
Sources checked: 2026-11-03.

## Account snapshot supplied by owner
Recorded on 2026-11-03 from a screenshot, not a live account inspection:
- Free plan status.
- Credits remaining: USD 140.
- Days remaining: 181.

These are observed values, not a guaranteed future balance or allowance. The
screenshot does not establish account creation date, exact expiration timestamp,
credit eligibility for individual services, selected region, or current resources.
Do not derive a precise expiration date from this relative-day display alone.

## What is decided
Use AWS for hosting. Target zero out-of-pocket operating cost during the initial
experiment. Do not interpret AWS Free Tier as permanent, unlimited hosting or
free Bedrock/transcription/model usage. No cloud resources have been provisioned.

## Verified program facts
For eligible new accounts, AWS describes an initial USD 100 credit and up to
USD 100 additional earned credits. The Free account plan ends after six months
or credit exhaustion, whichever comes first. AWS says the account then closes
and access to resources/data is lost unless upgraded; its documentation describes
a 90-day content retention period. Older accounts follow different eligibility
rules. Actual account details must be checked before relying on any allowance.

A Paid account plan can charge beyond allowances/credits. Budget alerts are
notifications, not a universal spending cap. Check features that trigger a plan
upgrade before enabling them. Do not upgrade or accept billable services as an
implicit consequence of the hosting decision.

## Before selecting services
Record account creation date, plan, remaining credits, expiration, available
services, region, and projected usage. Do not record secrets/account credentials.
Verify account/service access for the actual operating countries. Compare compute,
database, storage, transfer, logs, authentication, backups, and AI costs together.
Include DNS/domains and networking charges if applicable.

Select the smallest viable architecture only after that review. Document expiry
alerts, backup/restore validation, data export, and what happens when free
resources end. No blanket zero-charge guarantee is established. Do not launch
real patient operations on an expiring plan without a continuity approach.

## Official references
- [Free Tier FAQ](https://aws.amazon.com/free/free-tier-faqs/)
- [Account plans and expiration](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html)
- [AWS Budgets FAQ](https://aws.amazon.com/aws-cost-management/aws-budgets/faqs/)

## Open items
The free-plan snapshot is available above. Account creation date, precise expiry,
service/credit eligibility, service selection, region, limits, and real-data
hosting arrangements remain unknown. Verify through authorized
read-only account inspection if access is available; otherwise ask the owner for
non-secret plan/credit information. Do not request root credentials or access keys
in chat.

## Container image (2026-12-17)
A `Dockerfile` at the repository root builds one image with the server and the web client on one origin;
`scripts/Build-Image.ps1` builds both, and `deploy/image/README.md` lists the variables. It is written and has
not been built: Docker is not installed on the development machine. It does not choose a host. Render and
Supabase were read on 2026-12-17: Render's terms (modified 2026-07-10) list Syria among regions whose users may not
use the service, and bar health records; Supabase has a similar sanctions clause and needs a business associate
agreement for health data, and its free plan pauses after a week and has no backups. D57 stands: no deployment may
rely on a false statement of location.

