# KAWANI v1.0
An independent daily workspace for AO, ADAS, PDO, and other non-teaching personnel. Built as a sibling of FLOW, not a replacement or an official DepEd system.

## Start immediately (local demonstration)

1. Extract the ZIP. Open the **KAWANI** folder in VS Code.
2. Run `python -m http.server 8000` in that folder (or VS Code Live Server).
3. Visit `http://localhost:8000`. Select **Explore demo**, select a position and responsibilities, and create the workspace. Sample records can be included or omitted.
4. Demo data persists in that browser only. It is separate from a cloud account. Public links, external collaborations and private FLOW import require a dedicated configured cloud project.

The separately delivered standalone HTML is a convenient local demo; the ZIP is the deployable project.

## Features

- Role presets for AO, ADAS, PDO and Other; each responsibility and module is adjustable. Budget and allocation dependencies are included when liquidation is enabled.
- Everyday workspace: tasks with collapsible checklists, calendar, professional calling card/QR/vCard, quick notes, requests, file cabinet, reusable templates, work journal.
- Finance: fund releases, allocations, unified budget and liquidation register, expected vs actual payment, DV/PR/PO/IAR/LR, check details, date filters, sorting, row limits, CSV export, edits even after payment; procurement, check monitoring and claims.
- Records: incoming/outgoing document registry; liaison movement with incoming receipt/release and outgoing registration/collection/transit/delivery, notes and timestamped actor history; drop-off link with mandatory name, school, description, quantity and JPEG proof.
- Administration: personnel transactions and supplies/property register.
- Programs: programs/projects, milestones, partnerships, activities, reports and ideas.
- Connect: school/district workspaces, membership by verified email, record-level view/comment/edit grants, revocation, comments and an Inbox. User-selected workspaces are collaboration groups, NOT proof of official affiliation.
- Links: case-insensitive optional access code, guest checklist/form/drop-off submissions, QR/link copy, owner-only results and CSV, close/reopen, published professional calling card. Existing link codes stay unchanged if left blank on edit.
- Account: registration/email verification, sign in/out, recovery, own-data JSON export, selective private FLOW import (administrator-enabled).

## 1 — Create a NEW Supabase project

**Do not edit or run this SQL in your existing FLOW Supabase project.** Do not copy FLOW credentials into KAWANI.

1. Open Supabase and create a separate project, e.g. kawani.
2. Go to SQL Editor → New query. Paste the entire `supabase/setup.sql` and Run. It creates the KAWANI tables, constraints, functions and permission grants. Use a fresh project; do not combine with FLOW migrations.
3. In Authentication, enable email sign-up with email confirmation. Set the site URL to the Vercel URL once deployed. Add only trusted localhost/deployment redirect URLs. Configure production email delivery and anti-abuse controls.
4. In project settings, copy the Project URL and **public/anon (publishable) key**, never the service-role or secret key.
5. Open `config.js` and fill in:

```js
window.KAWANI_CONFIG = {
  supabaseUrl: "https://YOUR_PROJECT_REF.supabase.co",
  supabaseAnonKey: "YOUR_PUBLIC_ANON_KEY"
};
```

The public key is safe to bundle only with the database permission policies installed. The application uses Supabase Auth and REST calls from the browser, with no server secret. Security-sensitive writes use server-side RPC functions. If using a custom Supabase domain, update the connect-src header in vercel.json.

## 2 — Publish through GitHub / Vercel

1. Create a separate GitHub repository, such as `kawani-cloud`. Keep your existing FLOW repository untouched.
2. Upload the **contents** of the extracted KAWANI folder at the root of the new repo (index.html, config.js, assets, css, js, supabase, etc.).
3. Import the repository into Vercel as a new project. Framework preset: **Other**; leave Build Command and Output Directory blank/default (static files, no build needed).
4. Deploy. In Supabase Authentication URL Configuration, set your deployed site URL and exact approved redirect URL.
5. Register with an email, verify it, then sign in. Configure your actual position, school, district and duties.
6. Follow the pre-launch test checklist in TESTING.md before sending links to real users.

The initial package has no live Supabase credentials and is not publicly deployed yet. The demo can still run locally without any account.

## 3 — Private FLOW Bridge (Jesrel only)

After signing up with your own verified email in the new KAWANI project, use Supabase SQL Editor to run the following once (replace the email):

```sql
insert into public.k_import_admins(user_id)
select id from auth.users
where lower(email)=lower('YOUR_VERIFIED_EMAIL')
  and email_confirmed_at is not null
on conflict do nothing;
```

No client-side role, email label or hidden menu can grant access. The administrator table and import RPC control it. Then sign in again and check Profile → FLOW Bridge.

In FLOW, use its JSON backup/export. Select the backup file in KAWANI. This is a one-way private copy: it never writes to or reads FLOW's database directly. Matching FLOW IDs are skipped on later imports. Imported linked expense references from the V6.3 liquidation register are combined into their corresponding transaction; standalone liquidation documents are mapped to Document Registry. Tasks/checklists, projects, ideas, journals, funds, allocations, expense rows and eligible small attachments are mapped. Imports do not carry permissions, accounts, contact directory, KRA weights, focus records, project cover images, separate payment events, trash or shared links. Large attachments are omitted; retained original FLOW backups remain authoritative. Reconcile the totals with FLOW and inspect every imported reference before use. If you intentionally wish to re-import an edited source record, edit the KAWANI copy or remove it safely first. There is no automatic bidirectional sync.

## Interface

Forest green, orange and white. White bordered cards on a light green-gray canvas. No emoji icons. Module titles, relevant labels, formal line icons and a floating bottom navigation dock similar to FLOW. Every subpage has a Go Back arrow. Long dialogs have a separately scrolling body with a persistent X and footer actions. On small screens, tables scroll horizontally within their own containers.

## Limitations and responsible operation

- This is a functional initial implementation and not an official accounting, HR, or records system. The budget wallet is a supporting ledger, not a certification of legally available funds.
- School/district groups rely on invitation by verified account email and owner review. A position, school name, or group name alone has no privileged status. There is no institutional verification or district-wide user discovery service.
- The budget register tracks expected amounts and aggregate actual payments; it does not reproduce every FLOW expense/payment event or implement double-entry accounting, formal approval signatures, or payroll calculations.
- Inbox and shares update when refreshing or signing in. No push or email notifications, realtime chat, automated payroll, live spreadsheet sync, or two-way FLOW sync.
- Attachments are limited to 1 MB and JPEG proof is resized to a maximum 700 KB encoded. Avoid learner information, personal identifiers and confidential documents in shared links or sample data. Public link holders may submit but cannot see other submissions. Close a link to revoke guest access. A published calling card intentionally exposes its selected contact details.
- Photos and small attachments are stored in private records behind the same access checks; this first version is intended for pilot-sized volumes. A production high-volume deployment should use private object storage, retention and deletion policies, monitoring, rate limiting, backup/recovery and a security review.
- Access-code entry relies on a high-entropy link token and optional case-insensitive code. Limit public distribution, use strong codes, set abuse protection at deployment, and close unused links. Do not use a public link as an official custody confirmation.
- Guest checklist responses are individual submissions; they do not expose other guests' checklist state or provide shared live co-editing. Signed-in colleagues can share normal task records for collaborative checklist updates.
- Cloud migration and live multi-account permission behavior require testing against your own Supabase project. The local model smoke test passed; full browser UI and database integration tests could not run here because Chromium's executable and PostgreSQL were unavailable. TESTING.md gives an explicit test procedure.

## Source layout

- `index.html` app entry, `config.js` public cloud configuration
- `css/app.css` design and responsive layout
- `js/icons.js` formal vector icon set from FLOW, extended for KAWANI
- `js/model.js` module registry, data validations, backup converter
- `js/backend.js` local demo adapter / Supabase client
- `js/app.js` views and interactive actions
- `js/qr.js` bundled QR encoder with license
- `supabase/setup.sql` database and security functions
- `tests/model.test.cjs` executable local logic/routing tests
- `tests/smoke.py` browser smoke-test script (Playwright required)
- `vercel.json` static hosting security headers

## License notes

FLOW's user-provided source was used as reference and its custom outline icon paths were reused. The bundled QR encoder retains its original license in js/QR-LICENSE.txt. No FLOW cloud credentials or data are included.
