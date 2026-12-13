# ADR-0006: Sidekiq instead of Solid Queue for background jobs

- Status: Accepted
- Date: 2026-11-17 (decided in PR #5, the development setup); written down on 2026-12-13

## Context

The AI pre-visit summary (F-05) must not run inside the web request: an LLM call can take many seconds, fail, or be
refused by the free tier's quota (BR-050, BR-052). It runs as a background job through Active Job
(`perform_later`). Rails 8 ships with **Solid Queue**, which keeps jobs in a database table. This project chose
**Sidekiq**, which keeps jobs in Redis, and removed Solid Queue on the first day. The choice was in the stack list
from the start (`CLAUDE.md`) but its reasons were never written down; this ADR records them, and what the choice has
cost since.

## Decision

Sidekiq (with Redis) is the Active Job adapter in development and production
(`config.active_job.queue_adapter = :sidekiq`; specs use Active Job's test adapter).
Jobs use the Active Job API, never Sidekiq's own `Sidekiq::Job`. Active Job's `retry_on` handles retries; Sidekiq's
own retries are off (`sidekiq_options retry: false`, the one Sidekiq line in a job), so only one layer retries
(ADR-0007). Apart from that line, the job code does not depend on the adapter.

Why:

1. **What Rails teams run.** This is a portfolio project. Sidekiq is the job backend most Rails job listings and
   existing Rails code bases use; Solid Queue is new (Rails 8, 2024). Knowing how Sidekiq behaves (Redis, at-least-once
   delivery, idempotent jobs) is the more useful skill to show.
2. **Mature and well known.** Many years in production, clear documentation for embedding it in Puma
   (`Sidekiq.configure_embed`), which the free host later needed (ADR-0008).
3. **Redis earns its place.** Redis now also holds the cache and the rate-limit counters (ADR-0008), so the extra
   service is not there for jobs alone.

## Consequences

- **One more service.** Redis runs in Docker Compose for development and CI, and as Render Key Value in production.
- **A job is not part of the database transaction.** A job written to Redis inside a transaction that later rolls
  back would run for a row that does not exist. Jobs are enqueued **after the commit**
  (`enqueue_after_transaction_commit`, with a rollback spec; PR #49). With Solid Queue in the same database the job
  row could be written in the same transaction.
- **Jobs can be lost.** Render Key Value Free keeps no data across a restart (ADR-0008). A lost summary job is
  recovered: `VisitSummary.requeue_stale!` enqueues again, at boot, every summary still `pending` after 10 minutes,
  and the doctor's "Try again" does the same (BR-052). Every job is idempotent (BR-057), so running one twice is safe.
- **No dashboard on the demo.** `/sidekiq` stays unmounted: "Try as a doctor" makes any visitor a doctor (PRD
  "Later").

## Alternatives

- **Solid Queue** (Rails 8 default): no Redis, jobs in PostgreSQL, enqueued inside the transaction, Mission Control
  as a dashboard. Not chosen for reason 1. On Neon Free it would also poll the database all the time the app is awake
  (by default every 0.1 s per worker and every 1 s for the dispatcher), which keeps Neon's compute from scaling to zero and spends its monthly compute hours.
- **GoodJob**: mature, also in PostgreSQL. Same trade-off as Solid Queue, and less common than Sidekiq.

**When to look again:** if Redis is no longer needed for the cache and rate limits, Solid Queue in the same database
would remove one service. The job code would not change (Active Job API only).
