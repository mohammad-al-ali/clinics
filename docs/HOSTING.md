# Hosting

Status on 2026-11-30: AWS is no longer the plan. The owner chose free services first (Render for the server) and paid hosting before real patient data (D52). The database host is pending, and nothing is provisioned. The AWS notes below are kept as history only.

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
