# Hosting

Status on 2026-12-20: the owner opened an AWS free-plan account and started a **fictional-data pilot** there (D82, last section). Real patient data still needs paid hosting (D52). Status on 2026-11-30: AWS is no longer the plan. The owner chose free services first (Render for the server) and paid hosting before real patient data (D52). The database host is pending, and nothing is provisioned. The AWS notes below are kept as history only.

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

## Pilot on AWS (2026-12-20, D82)

What happened, from the owner's session. Nothing here is a credential, and account numbers are left out.

- **Account.** A new AWS account, "advanced" sign-up, root user with an authenticator-app code (MFA) and no access
  keys. The account's contact address is the owner's real address in Syria and AWS accepted it, so D57 holds.
  The owner states the plan is the Free plan; the plan and the remaining credit were not read from the console
  (the Free Tier page would not load in the embedded browser). A zero-spend budget alert exists. **It only warns.**
  The protection against being charged is the Free plan itself: AWS says a Free-plan account incurs no charges
  unless it is upgraded to the Paid plan or a paid-only service is activated. Do not upgrade.
- **Why not "new" sign-up.** AWS's own comparison says it fixes the Region from the contact details, offers fewer
  services, and is not for regulated (HIPAA) workloads.
- **Region.** Two measurements of connection time (TCP connect) from the owner's network: Frankfurt, Milan and the
  UAE came out within noise of each other (median 86 to 113 ms), Mumbai 107 and 123, Stockholm 163 and 169 with
  spikes to one second. The connection is unstable, so this is a hint and not a verdict. Frankfurt (`eu-central-1`)
  was chosen because it is enabled by default and not worse than the best.
- **Resources.** One `t3.micro` (about USD 0.012 an hour in Frankfurt), Ubuntu Server 26.04 LTS, 8 GiB `gp3`
  disk not encrypted, one Elastic IP (billed from the credits, also while the instance is stopped), a security group
  with 80, 443 and 22 open to anyone (SSH by key only because the owner's address changes). Estimated at
  USD 9 to 13 a month while running; an estimate from list prices, not a bill. Check Bills after the first day.
- **Deployment.** `deploy/pilot` and `scripts/Package-Pilot.ps1`. The compose memory limits are untested estimates for a
  1 GiB host. Deployed on 2026-12-20 by the GitHub Actions pipeline (`.github/workflows/pilot.yml`): health 200 over HTTPS, so the `sslip.io` certificate and the Ubuntu 26.04 Docker packages are confirmed. Memory under load is still unmeasured.
- **Open.** Whether the stack runs well in 1 GiB; the host name for the long run (a domain
  the owner owns).
