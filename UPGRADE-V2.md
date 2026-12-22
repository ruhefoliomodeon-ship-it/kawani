# KAWANI 2.0 — Daily Operations
This is an in-place upgrade for the original KAWANI v1.0 static web application. It is not another Supabase project and does not replace FLOW. Its green, orange and white interface retains the original account, roles, records, sharing and navigation.

## 1. Back up first
- Make a copy of your existing KAWANI GitHub repository (or create a new branch called `kawani-v2-test`).
- Copy your working `config.js` somewhere safe. Never replace it with FLOW's credentials or a secret/service-role key.
- Use **Profile → Export my workspace** to export your visible records and keep a database backup of your KAWANI project using your available Supabase backup options. The workspace JSON is not a complete backup of Auth users, shares, guest submissions, or membership.
- Ideally, test on a separate KAWANI staging database with the original v1 schema and test accounts before migrating your production database.

## 2. Apply the additive database migration
1. Open Supabase Dashboard and select the **KAWANI** project, not FLOW.
2. Navigate to **SQL Editor → New query**.
3. Open `supabase/upgrade-v2.sql` from this package in VS Code.
4. Copy the entire SQL file, paste it into SQL Editor, and select **Run**.
5. Wait for successful completion. This migration uses a transaction, creates operational ledger state, adds submission review fields, and updates RPCs. It does not remove existing records or accounts.
6. If there is any error, stop and send the exact error; don't redeploy the frontend or rerun the original setup SQL. The transaction should roll back on failure. The migration expects the original KAWANI V1 table/function names.
7. Do not run `setup.sql` again on the live project.

## 3. Replace frontend files without losing configuration
1. Extract the upgrade ZIP.
2. Open your existing KAWANI project in VS Code.
3. Copy the package's **index.html**, **js/** and **css/** into the corresponding locations in your project, allowing replacement of matching files.
4. Keep the existing **config.js**, **assets/**, **manifest.json**, and **vercel.json**. The package deliberately excludes them.
5. The new `js/backend.js` includes the correct API-key headers for both legacy anon JWT and newer `sb_publishable_...` public keys.
6. Open `index.html` through VS Code Live Server or run `python -m http.server 8000` in the existing website directory. Visit `http://localhost:8000`. Use Explore demo first or test against your staging cloud database.
7. Commit and push the changed files to your GitHub repository connected to Vercel. Wait for a successful Vercel deployment and hard-refresh the deployed site. Existing Cloud accounts and browser demo data use their original storage keys.

## 4. What is new
### Finance
- Fund releases and allocations retain budget guards. Liquidation has a payment ledger for multiple check, cash, ADA or other payments against one transaction. Expected, pending/reserved and confirmed amounts are independent. Check stages: Prepared → Released → Confirmed; void or reverse with a reason. A prepared/released check reserves its amount but does not count as actual paid.
- Finalize liquidation after all requirements are complete, a payment is confirmed, and no payment is pending. A difference between expected and actual requires an explanatory note. Reopen with a reason; finalized documentary checklist and amount become locked until reopened.
- Older payment totals are opening paid balances, not fabricated payment events. Do not record them again. Existing legacy records can still be edited before their operational ledger starts; use the ledger to record new movements.
- Checks & Payments gathers ledger payment records across the visible liquidation transactions and retains existing standalone check records; avoid double-counting a standalone check and its ledger counterpart. Duplicate DV warning is advisory (duplicate numbers may be intentional).
- Convert a procurement or claim into one linked liquidation transaction; select the allocation, payee and amount.

### Records and district liaison
- Incoming: Received → Ready for collection → Released → Acknowledged. Outgoing: Registered → Collected → In transit → Delivered → Acknowledged. Exception stages record a reason. Partial movement records the moved quantity; complete the remainder before advancing the whole bundle. Record the handler/recipient. Partial movements cannot be switched to another stage midway.
- Update up to 100 documents in one atomic cloud batch if all selected documents can move to the selected target. If any is invalid, all changes roll back. Transmittal CSV respects active filters. Record QR points to the authorized detail page; users still need an existing grant and sign-in.
- Document drop-off remains a guest link with required photo proof, names, school and quantity. Guest can track their own receipt (no other submission data). Owners review submissions, request correction and create linked tasks, documents or requests.

### Inventory
- Consumable receipt and issuance ledger, stock balance, reorder threshold and low-stock state. Insufficient stock is rejected.
- Individual property (quantity = 1) can record assign, transfer, return and condition. One record per item/property number, not a bulk asset class.
- Operations and corresponding quantities are kept in timestamped history; operational records aren't deletable. History is limited to 500 actions per record in this release; export it for continuity.

### Shared links
- Request, attendance, survey, file collection and monitoring form variants in addition to checklist, drop-off and professional card. Deadline (Manila calendar date), private expected respondent list, required custom questions for survey/monitoring, optional photo proof, receipt look-up, acceptance/review notes, pending expected names and CSV export.
- Expected names are matched as written, case-insensitively; this is not verified attendance or identity. Use access codes and share only to intended recipients. Do not submit learner-sensitive or restricted personnel information through public links. Link review notes are visible to the receipt holder.
- Files are capped at 400 KB and photos compressed; the total submission payload is capped. Do not attach large or confidential documents. A closed link cannot be used for receipt lookup until reopened.
- Demo has no public guest hosting, real sharing, or submissions; these require cloud mode.

### Daily work and projects
- Action Center brings due/overdue tasks, pending payments where enabled, and low stock where enabled into the homepage. Recurring task completion via checklist toggle creates one successor (daily, weekly, monthly) with its own reset checklist. The new task stays private until explicitly shared.
- Link tasks, allocations, procurements, transactions, documents, requests, journal entries, activities, partners, reports and files to a project. Open the project to see related visible records, completion count and linked commitments. Shared projects do not automatically share all underlying records.
- Requests and document records can create linked tasks; completed activities can create a journal entry. One linked target per source and target type.
- Calendar displays applicable target/due dates. Reports & Insights includes date filters, open/closed module summaries, overdue records, CSV and print views.
- Other existing V1 modules (personnel, notes, calling cards, templates, files, activities, etc.) are retained.

## 5. Authentication is not SMTP
This upgrade fixes the public-key header compatibility but does not change Supabase authentication or email delivery settings. If registration previously reported "error sending confirmation email," review Supabase Authentication logs and configure a production SMTP sender with a verified sending domain. Keep email confirmation enabled for public registration. Set Site URL to the actual Vercel deployment and trusted redirect URLs only. Review Auth rate limits and CAPTCHA/anti-abuse configuration. Never make email confirmation optional merely to work around a production delivery error.

## 6. Acceptance test before public rollout
- In two separate browser sessions, create two test accounts, complete sign-up confirmation, choose different responsibilities, and create records. Confirm the second account cannot see, edit, or track the first account's private record. Share one record with view-only and then edit access; verify boundaries and revocation.
- Create a sample fund ₱10,000 → allocation ₱5,000 → expected liquidation ₱3,000. Prepare a check for ₱2,000 (reserved, not paid), release, confirm, add a ₱1,000 cash payment. Complete checklist and finalize. Reopen and reverse a payment. Attempt an overspend and verify rejection. Verify actual and protected data persist after refresh. Test the same transaction concurrently from two authorized sessions.
- Receive a bundle of five incoming documents; move two and then three to Ready for collection. Release and acknowledge. Try invalid stage, excessive quantity, invalid batch. Check history and QR as authorized/unauthorized user.
- Stock sample: receive five, issue two, attempt issue beyond balance. Property: assign one item, transfer then return.
- Create code-protected guest forms, submit from an incognito window with photo/file, track receipt, review it, promote into a task and verify the link. Try incorrect code, fake receipt and expired deadline.
- Create recurring weekly task, complete twice with reopen between, verify only one successor. Create project + related task and conversion. Check reports and exports.
- Check layout and keyboard navigation on your phone and desktop, sign out, sign in, refresh, repeat. Only publish broadly after these tests pass with the deployed database.

## Verification performed for this package
`node tests/model.test.cjs` and `node tests/workflows.test.cjs` passed in a Node VM with mocked DOM/storage. JS syntax checks passed. Cloud SQL execution, email delivery, real two-account sharing, and visual browser testing were not performed in the current environment. The SQL is a proposed migration to test in staging, not a verified production database change. 
This independent work organizer does not replace official DepEd financial, property, procurement, personnel, audit, or records systems. Account-selected roles configure the workspace, not official proof of position. No automatic government reporting, fund disbursement, email notification or verified receipt delivery is performed. FLOW import stays restricted by the original V1 server allowlist; keep FLOW separate.
