# KAWANI pilot acceptance checklist

## Automated local checks

Run in the extracted KAWANI folder:

```sh
node --check js/model.js
node --check js/backend.js
node --check js/app.js
node tests/model.test.cjs
```

The included model test uses mock DOM/local storage to verify all module routes, module presets, sample data, local persistence, budget guards, FLOW mapping, and CSV formula protection. It does not simulate real clicks or database access.

To run the browser smoke test locally, install Python Playwright and Chromium, serve the app on port 8765, then run:

```sh
python -m pip install playwright
python -m playwright install chromium
python -m http.server 8765
# In a separate terminal
python tests/smoke.py
```

The supplied browser test covers onboarding, task creation, completed task, fund release, allocation, liquidation and paid editing, fixed close header, incoming liaison history, mobile width and local persistence. During development it could not run because the local Chromium binary was missing; the test is provided for execution on a machine with Playwright Chromium installed.

## Cloud integration — use synthetic data only

Before public launch, test on a separate Supabase project with email-confirmed test accounts A and B (and an unrelated account C). Do not use actual learner, supplier, financial, or personnel data during verification.

- [ ] Deploy the site with the new config. Both new accounts register, receive verification email and sign in separately.
- [ ] AO preset enables Finance; ADAS preset enables Records and Administration; PDO preset enables Programs and Finance. Check individual module changes.
- [ ] A creates a budget fund, allocates part, creates a liquidation record. Try exceeding fund and allocation balances; reject both.
- [ ] Record actual payment; check date and amount required, DV details editable after paid. Export CSV.
- [ ] B and C cannot see A's private record. Changing school/position does not expose it.
- [ ] Share A's selected record with B as View. B sees only that record, cannot edit or comment; C remains unable to access.
- [ ] Change B to Comment, post a comment, then change to Edit and edit the shared record. Revoking access removes it from B upon refresh.
- [ ] Create a district workspace. Add B only. Share one record with the district. C must not be able to see it, B can. Remove B and verify revoked group access. B's direct grant, if any, remains separate.
- [ ] Create a drop-off link with a code; test case-insensitive code, invalid code, required photo/name/school/description/quantity, and receipt. A sees outgoing registration and photo. B/C see nothing unless explicitly shared.
- [ ] Close guest link and verify it cannot accept more submissions. Ensure guests cannot list others' results.
- [ ] Mark collected, in transit, delivered, and acknowledge based on actual handover. Verify actor/time history and notes.
- [ ] Create an incoming document, mark received, ready for collection, released, acknowledged. History remains.
- [ ] Test shared checklist and request/form with required proof. Export submissions.
- [ ] Publish card, scan its QR, inspect contact info. Close it to remove public access.
- [ ] Verify direct REST table reads/writes attempted under anon and unrelated logged-in user are disallowed by grants/RLS. Test RPC access checks and unauthorized import.
- [ ] Enable import for A only; verify B/C do not see FLOW Bridge or call its RPC. Import a small synthetic FLOW backup, check link mapping, verify same backup does not duplicate records.
- [ ] Confirm persistent X and footer work when scrolled to bottom, on both mobile and desktop. Check navigation back arrows and table overflow at 390px.
- [ ] Test signout, password recovery, expired session, failed network, large/malformed inputs. Confirm no success message on rejected writes.
- [ ] If all checks pass, start a limited pilot with a defined retention/access plan and one or two authorized participating schools. Have a qualified administrator review security before broader public release.

## Further production readiness

Set operational rate limits for public endpoints, abuse monitoring for signup and link submission, private object storage for large-volume files, offsite backup and restore testing, privacy notices and retention routines, formal affiliation review, and an account access/removal process. Review the code and schema with a database administrator. Do not treat the initial build as an approved government system.
