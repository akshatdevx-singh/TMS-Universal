# TMS Universal

Universal Tenant and Property Management System for Indian landlords.

- **Current Backend Baseline:** V1.2.6 (patch 2)
- **Planned Architecture Direction:** React + Vite + TypeScript frontend, Supabase backend, Cloudflare hosting *(planned, not yet deployed)*

---

## Project Structure

```text
TMS/
├── README.md
├── .gitignore
├── docs/                  # Architecture, changelog, Supabase checklist, and local test results
├── backend-reference/     # Read-only V1.2.6 PostgreSQL/Supabase SQL reference scripts
└── frontend/              # Frontend discovery and planning (no application code yet)
```

- **`docs/`** — Design specification, V1.2.6 changelog, Supabase verification checklist, and local PostgreSQL/Deno/Node test results.
- **`backend-reference/`** — Approved V1.2.6 SQL reference files (`01_schema.sql`, `02_logic.sql`, `03_security.sql`, `04_decisions.sql`) covering schema, business logic, RLS/storage security, and V1.2.1–V1.2.6 patch 2 decisions.
- **`frontend/`** — Currently holds the provisional frontend discovery and planning document; frontend application implementation has not started.

---

## Current Development Status

- **Backend & Local Tests:** Backend source-level SQL references and local test results (run on local PostgreSQL 16 with stubbed auth/storage, Node 22, and Deno) are documented in `docs/`.
- **Supabase Staging:** Real Supabase project verification is still pending; nothing has been run or verified on a live Supabase project yet.
- **Frontend:** Currently in the discovery and planning stage (`PROVISIONAL FRONTEND PLAN`). No frontend application code has been written, and no production implementation or deployment exists.

---

## Key Documentation

- [Design Specification (V1.2.6)](docs/DESIGN_V1.2.6.md)
- [Changelog (V1.2.6)](docs/CHANGELOG_V1.2.6.md)
- [Supabase Verification Checklist](docs/SUPABASE_CHECKLIST.md)
- [Local Test Results](docs/TEST_RESULTS.md)
- [Frontend Discovery & Planning (Provisional)](frontend/FRONTEND_DISCOVERY.md)

### Backend SQL Reference

- [01_schema.sql](backend-reference/01_schema.sql)
- [02_logic.sql](backend-reference/02_logic.sql)
- [03_security.sql](backend-reference/03_security.sql)
- [04_decisions.sql](backend-reference/04_decisions.sql)

---

## Security Note

Never commit `.env` files, Supabase `service_role` keys, or other private credentials to this repository.
