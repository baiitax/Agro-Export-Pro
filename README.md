# AgroExport Finder Pro

A single-repository Next.js + Supabase application for agro-export market intelligence, importer lead discovery, compliance risk and lead-to-customer partnership CRM. It uses Supabase Auth, PostgreSQL 17 tenant RLS, private Storage, dedicated Gmail OAuth mailboxes, RFC 2822 threaded outreach, two-way Gmail reply sync, approval-gated sequences, and pg_cron-backed workers.

## Repository map

```text
agro-export-finder/
├── src/
│   ├── app/(dashboard)/         Markets, Discover, Leads, 9-stage Pipeline, Accounts, Outreach, Gmail Settings
│   ├── app/api/                 Authenticated Node.js Route Handlers + OAuth/webhook/queue endpoints
│   ├── actions/                 Zod-validated lead conversion and CRM Server Actions
│   ├── lib/gmail/               OAuth, AES-GCM token crypto, MIME threading, sync, policy and templates
│   ├── lib/crm/                 Lead lifecycle and downloadable quote PDF generation
│   ├── lib/connectors/          Comtrade, USDA, ImportYeti, discovery, verification, compliance
│   ├── lib/supabase/            Browser, SSR and server-only service clients
│   ├── proxy.ts                 Supabase session refresh and route protection
│   └── types/database.types.ts  Supabase database types
├── supabase/
│   ├── migrations/              PostgreSQL schema, RLS, Storage and cron schedules
│   ├── functions/               Trade/FDA sync, dork harvesting, outreach queue, Gmail history and watch renewal
│   ├── config.toml
│   └── seed.sql                 Commodity and country reference fixtures
└── tests/                       Vitest connector, MIME, merge-tag, throttling and CRM lifecycle tests
```

## Local Supabase development

Requirements: Node.js 20.9+, npm, and Docker Desktop/Engine (the Supabase CLI runs its services in containers).

```bash
cp .env.local.example .env.local
npx supabase start
npx supabase status -o env
```

Copy the local Supabase API URL, anon key, and service-role key from the status output into `.env.local` as `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `SUPABASE_URL`, and `SUPABASE_SERVICE_ROLE_KEY`. Keep the service-role key server-only. The checked-in local cron default is `local-cron-secret-change-me`; use the same value for local Edge Function serving, or update the Vault secret and `.env.local` together.

Then run:

```bash
npx supabase db reset       # applies migrations and seed.sql
npm install
npm run dev
```

Open `http://localhost:3000`. Local Auth email confirmations are disabled for a quick local sign-up; magic-link sign-in uses the configured callback route. Supabase Studio is normally at `http://127.0.0.1:54323`.

### Local Edge Functions and generated types

In a separate terminal:

```bash
npx supabase functions serve --env-file .env.local
```

Refresh the checked-in TypeScript schema types after changing migrations:

```bash
npm run types:db
```

Run verification:

```bash
npm test
npx tsc --noEmit
npm run build
```

## Supabase schema and security

The migrations create the shared reference and market tables, tenant-scoped buyers/shipments/contacts/checklists, shared compliance alerts, a service-only JSONB TTL cache, Vault-backed connector references and an API usage ledger. RLS is enabled on every public table. User-owned rows are constrained by `auth.uid() = user_id`; service-role-only connectors update shared data and read secrets. The `exhibitor-uploads` bucket is private and Storage policies confine each user to their `{auth.uid()}/` prefix.

Connector secrets entered in Settings are written through a server-only service-role RPC into `supabase_vault`; the browser only receives an enabled/configured status and a vault reference. Gmail access and refresh tokens use AES-256-GCM envelope encryption with `TOKEN_ENCRYPTION_KEY`, and authenticated roles have no SQL column grants for token ciphertext. Daily send reservations are transactionally serialized per mailbox to enforce rolling 24-hour caps. The `crm-documents` bucket is private with per-user path policies. Do not expose `SUPABASE_SERVICE_ROLE_KEY`, OAuth secrets, token keys, or connector keys through `NEXT_PUBLIC_*` variables.

## Keyless and keyed data modes

The app requires Supabase locally, but no third-party API keys are required for a useful first run. Comtrade uses the public preview endpoint and clearly labels demo seed values as illustrative when the endpoint is unavailable. Wayback CDX and manual Google/Bing links are keyless. USDA, ImportYeti, Serper, OpenCorporates and FDA DDAPI use live connectors when credentials are configured and return explicit fallback states when not.

Third-party environment variables are optional:

| Variable | Connector |
|---|---|
| `COMTRADE_API_KEY` | UN Comtrade keyed endpoint |
| `USDA_FAS_API_KEY` | USDA FAS OpenData |
| `IMPORTYETI_API_KEY` | ImportYeti metered search/details |
| `SERPER_API_KEY` | Automated 12-query Dork Engine |
| `OPENCORPORATES_API_TOKEN` | Corporate registry enrichment |
| `FDA_AUTH_EMAIL`, `FDA_AUTH_KEY` | FDA DDAPI refusal sync |
| `CRON_WEBHOOK_SECRET` | Authenticates scheduled Edge Function requests |
| `COMMODITY_ADMIN_USER_IDS` | Optional comma-separated Auth user UUID allowlist for shared HS6 additions |

Workspace-specific connector credentials are encrypted in Supabase Vault through `connector_settings`; environment keys provide deployment-wide defaults. ImportYeti usage is checked against the workspace daily credit limit and metered calls are logged. PDF extraction uses `unpdf`, CSV uses `papaparse`, and XLSX workbooks are read from ZIP/XML with `fflate` plus `fast-xml-parser` (rather than the currently vulnerable legacy SheetJS npm bundle).

## Scheduled Edge Functions / pg_cron

The functions are:

- `sync-trade-flows`: refreshes Comtrade mirrors and USDA release/forecast cache data.
- `sync-fda-refusals`: pages FDA DDAPI results and upserts the shared refusal feed.
- `harvest-dork-leads`: runs the 12 Serper queries, deduplicates tenant leads and inspects Wayback CDX captures.
- `process-outreach-queue`: invokes the claim/lease-based Node.js sender every five minutes; it enforces mailbox caps, contact suppression, recipient time zones, jitter, MIME threading and sequence progression.
- `sync-gmail-replies`: runs Gmail `history.list` fallback/catch-up every ten minutes; it also closes gaps if Pub/Sub notifications are delayed.
- `renew-gmail-watches`: renews active `users.watch` registrations on a five-day cron cadence.

The cron migration installs weekly trade sync, daily FDA refusal sync and dork/Wayback harvest, five-minute queue processing, ten-minute Gmail history sync, five-day watch renewal, and nightly cache/cron-run cleanup. The Deno functions authenticate the Vault webhook secret before invoking the server-only Node.js handlers at `APP_BASE_URL`. It seeds a **local-only** Edge Function URL and shared-secret value in Vault so `supabase db reset` is deterministic. Before enabling production schedules, replace both secrets in Supabase Vault and set the matching Edge Function secret, for example:

```bash
npx supabase secrets set CRON_WEBHOOK_SECRET="<same-secret-as-Vault>" \
  APP_BASE_URL="https://<your-vercel-app>" COMTRADE_API_KEY="..." \
  USDA_FAS_API_KEY="..." FDA_AUTH_EMAIL="..." FDA_AUTH_KEY="..."
```

Set Vault `agroexport-edge-base-url` to `https://<project-ref>.supabase.co/functions/v1` and `agroexport-cron-webhook-secret` to the same strong secret. Local URL is `http://kong:8000/functions/v1`. Do not use the local seed secret in a hosted project. You can invoke the jobs manually from Connector Health once functions are served/deployed.

## Vercel + hosted Supabase

1. Create a Supabase project (PostgreSQL 17) and link the repository using the Supabase CLI: `npx supabase login`, then `npx supabase link --project-ref <project-ref>`.
2. Apply the schema and fixtures: `npx supabase db push` (review the SQL changes before applying).
3. Deploy functions: `npx supabase functions deploy sync-trade-flows`, `sync-fda-refusals`, `harvest-dork-leads`, `process-outreach-queue`, `sync-gmail-replies`, and `renew-gmail-watches`.
4. Configure Vercel Environment Variables: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `NEXT_PUBLIC_APP_URL`, `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET`, `GOOGLE_OAUTH_REDIRECT_URI`, `GMAIL_OAUTH_STATE_SECRET`, `TOKEN_ENCRYPTION_KEY`, `CRON_WEBHOOK_SECRET`, `GMAIL_PUBSUB_TOPIC` and its audience/service-account values, plus optional connector keys. Secrets must not use `NEXT_PUBLIC_`.
5. Add the Vercel production/preview URLs to Supabase Auth redirect URLs. Set `site_url` to the production app URL.
6. Set Edge Function secrets, rotate the Vault cron secrets, then confirm cron runs from Supabase Dashboard.
7. Deploy the Next.js app to Vercel using the default Next.js framework preset and `npm run build`.

## Google Cloud Console: Dedicated Gmail OAuth and Pub/Sub

1. **Create/select a Google Cloud project.** Enable **Gmail API**. For full-sync push notifications, create the Pub/Sub topic in this same Google Cloud project.
2. **Configure OAuth consent.** In Google Auth Platform, set the app name, support email, audience, authorized domains and privacy-policy links. Add test-user Gmail accounts while the app is in Testing. Request only the scopes used by the selected mailbox mode: `gmail.send` plus `openid email profile` for send-only; `gmail.modify` plus identity scopes for two-way CRM sync. Gmail scopes are sensitive/restricted; complete Google's verification and any required security review before broad external production use.
3. **Create the OAuth Web Client.** Add the exact redirect URI `https://<app-host>/api/integrations/gmail/callback` (and `http://localhost:3000/api/integrations/gmail/callback` for local). Add the app origins to Authorized JavaScript origins only if needed; the OAuth exchange is server-side. Put the Web Client ID/secret in Vercel as `GOOGLE_OAUTH_CLIENT_ID` and `GOOGLE_OAUTH_CLIENT_SECRET`; set `GOOGLE_OAUTH_REDIRECT_URI` to the exact registered callback URL.
4. **Set server-only crypto and state secrets.** Generate distinct high-entropy values for `TOKEN_ENCRYPTION_KEY`, `GMAIL_OAUTH_STATE_SECRET`, and `UNSUBSCRIBE_TOKEN_SECRET`. Configure them only in Vercel server environment variables (not `NEXT_PUBLIC_*`). The token key encrypts access/refresh tokens with AES-256-GCM; losing it means mailbox reauthorization.
5. **Configure Pub/Sub for full sync (optional).** Grant `gmail-api-push@system.gserviceaccount.com` the Pub/Sub Publisher role on the topic. Create a push subscription pointing to `https://<app-host>/api/webhooks/gmail-pubsub`; enable authenticated push with a dedicated service account. Set `GMAIL_PUBSUB_TOPIC` to `projects/<project-id>/topics/<topic>`, `GMAIL_PUBSUB_AUDIENCE` to the exact push audience URL, `GMAIL_PUBSUB_SERVICE_ACCOUNT` to the push service-account email, and optionally `GMAIL_PUBSUB_SUBSCRIPTION` to the exact subscription resource/name. The webhook validates the Google OIDC JWT signature, issuer, audience and service-account identity. `users.watch` expires after seven days; the scheduled five-day renewal protects the lease. Without Pub/Sub, `sync-gmail-replies` polls Gmail history every ten minutes.
6. **Configure Supabase Edge secrets and schedules.** Deploy the three CRM/Gmail functions listed above. Set `APP_BASE_URL` to the deployed Vercel origin and set Edge `CRON_WEBHOOK_SECRET` to the same strong value stored in Vault as `agroexport-cron-webhook-secret`. For local Supabase, use a URL reachable from its function container (commonly `http://host.docker.internal:3000`) and run `npx supabase functions serve --env-file .env.local`.
7. **Connect and verify.** Sign in to AgroExport, open **Gmail Mailboxes**, choose Send Mode or Full Two-Way Sync, and authorize the dedicated outreach mailbox. Use **Send Test Email** and confirm the mailbox status/watch expiry. Sequence step one stays in manual approval until explicitly approved; account/contact suppression and rolling caps continue to apply.

## API routes

All application APIs are Next.js Route Handlers under `/api` and require a Supabase Auth session unless noted by an internal Edge Function:

- `/api/commodities`, `/api/markets/analyze`, `/api/markets/usda/[dataset]`
- `/api/buyers` CRUD, `/api/buyers/[id]/dossier`, `/api/buyers/[id]/verify`
- `/api/buyers/discover/importyeti`, `/dorks`, `/wayback`, `/api/buyers/import-file`
- `/api/compliance/risks`, `/api/compliance/eudr-validate`, `/api/compliance/checklist`, `/api/compliance/rasff/import|upload`
- `/api/crm/pipeline`, `/api/crm/accounts/[id]`, `/api/crm/samples`, `/api/crm/quotes`
- `/api/outreach`, `/api/outreach/enroll`, `/api/outreach/approval`, `/api/outreach/send`
- `/api/integrations/gmail/connect|callback`, `/api/webhooks/gmail-pubsub`, `/api/unsubscribe/[token]`
- `/api/crm/export`, `/api/settings/connectors`, `/api/settings/sync`

## Global Trade Terminal and export offer costing

The `/markets` workspace combines UN Comtrade reporter/partner flows, a stylized route/hotspot map, ranked markets, and value/volume charts. Mirror imports and direct exports show the selected origin corridor; global-demand mode shows importer hotspots and does not imply a specific source corridor. Map pins are available for a curated set of frequent markets; the full market set remains in the ranking table.

The offer builder accepts editable per-MT product, processing, packaging, inland, port, freight, insurance, duty, delivery, contingency, and target gross-margin inputs. FOB includes origin-side costs; CFR adds ocean freight; CIF adds insurance calculated against 110% of the freight-inclusive basis; DDP adds modeled destination duty and delivery costs. Contingency is applied to covered costs and the offer price is solved as `estimated_cost / (1 - target_gross_margin)`—not a markup. Cost assumptions and the estimate are saved with the private CRM quote record, while customer-facing PDFs show the offer price and commercial terms, not internal cost or margin. Estimates are planning aids only; users must verify quotes, tariff bases, taxes, specifications, and Incoterms before issuing an offer.

## Data-use caveats

No-key market fallback figures are intentionally labeled illustrative, not official trade statistics. Public preview coverage and provider API response schemas/quotas can change. GeoJSON validation checks polygon structure, closure, coordinate bounds/precision, and self-intersection; it does not prove land rights or deforestation-free status. Confirm current regulatory requirements and primary-source records before commercial, customs or legal decisions.
