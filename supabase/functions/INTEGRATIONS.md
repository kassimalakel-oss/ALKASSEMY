# Integration Webhook Runtime

The integration runtime is company-scoped and uses Supabase Vault for signing credentials.

## Inbound provider webhooks

1. In the Integrations screen, open a company integration and choose Set up Webhook.
2. Select Receive from external provider, provide the provider's shared signing secret (minimum 32 characters), and enable it.
3. Configure the provider to send POST requests to the returned URL.
4. Sign the exact raw request body with HMAC-SHA256 using this message:

   <unix_timestamp_seconds>.<raw_http_body>

5. Send these headers:
   - x-integration-timestamp: <unix seconds>
   - x-integration-signature: v1=<lowercase hex HMAC-SHA256>
   - x-integration-event-id: <provider's stable unique event id>
   - x-integration-event-type: <event type>

The receiver rejects stale timestamps, invalid signatures, non-object JSON, oversized payloads, and duplicate provider event IDs. A valid first delivery verifies the endpoint. Events are stored for later provider-specific processing; this generic receiver does not transform them into accounting documents.

## Outbound webhooks

1. Choose Send to external system.
2. Provide an HTTPS destination, a shared signing secret, and event subscriptions.
3. The destination hostname is explicitly approved for that company before activation.
4. The dispatcher resolves DNS and rejects private/reserved addresses, IP-literal hosts, redirects, unapproved hosts, and non-HTTPS targets.
5. Each delivery is signed with HMAC-SHA256 over <unix_timestamp_seconds>.<exact request body>. The receiver gets the same signature headers plus Idempotency-Key.

Only HTTP 2xx responses count as delivered. Failures retry with bounded exponential backoff and eventually move to dead_letter.

## Automatic dispatcher schedule

A user with integrations.manage activates the scheduler automatically when opening the Integrations screen. A bootstrap function creates a dedicated random worker token in Supabase Vault and schedules integration-webhook-dispatcher every minute using pg_cron + pg_net. The project service-role key remains only in the Edge Function runtime environment; neither key is returned to Flutter or written to the repository.

## Deployed Edge Functions

- integration-webhook: public ingress; JWT verification is disabled because providers sign requests with HMAC. The handler performs the HMAC and replay checks itself.
- integration-dispatcher: the gateway JWT check is disabled for pg_net compatibility, but every request must present the high-entropy Vault worker token; the function then uses the server-only Supabase key for database operations.
- integration-scheduler-setup: authenticated manager only; bootstraps the Vault credential and cron job.

No provider-specific API adapter is enabled by this foundation.