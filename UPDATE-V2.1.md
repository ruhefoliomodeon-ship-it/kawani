# KAWANI V2.1 — Home, authentication and calling card
This frontend-only patch is for an existing KAWANI V2.0 installation. All V2 workflows, accounts, records, roles and FLOW Bridge permissions remain in place. No new Supabase SQL is required because the existing profile and shared-link data are JSON fields.

## Apply
1. Make a backup/commit of your current KAWANI project.
2. Extract the ZIP. Copy the contents of its **js/** and **css/** folders to the corresponding folders of your current KAWANI V2.0 project, replacing only the matching files: js/app.js, js/model.js, js/icons.js, css/app.css.
3. Leave your working config.js, index.html, js/backend.js, js/v2.js, js/v2-model.js, js/qr.js and all other files in place. Do not replace your credentials or rerun a SQL migration.
4. Test in Live Server or your staging deployment. Push the changes to GitHub and allow Vercel to redeploy. Hard-refresh the site when finished.

## Changes
- Homepage: Your Workspace now appears before Action Center. Existing overview and task sections are unchanged.
- Login, registration and password recovery reset: eye/eye-off control toggles the existing input's visibility without clearing its value, submitting the form or saving the password. Password is hidden by default.
- Profile: Mobile number (existing phone field) and a new optional Facebook name or profile URL field. Add your professional email, mobile and Facebook in Edit Profile. Blank contact details are omitted from the card. A supported HTTPS Facebook URL is clickable; a plain name is displayed as text. Email/mobile links open the user's mail/phone app.
- Calling Card: a white, green and orange landscape-style business card with the QR in the actual card. The unpublished card uses an embedded vCard QR for direct contact scanning without a server. Tap the QR to enlarge it. Download the contact as .vcf or use Print / Save PDF. The print style targets 3.5 × 2 inches; very long contact details may require additional height. Enable background graphics in the print dialog if needed.
- Public card: only the approved contact snapshot is sent to the existing public calling-card link when the user publishes/updates it. A live online card uses its public URL as its QR; when a profile has changed but hasn't been republished, the current private preview uses a contact QR and displays Changes not published. Select Update public card and Save link to refresh the existing public link, keeping the same QR URL. Select Close public card to revoke the hosted online route. Closing a public card cannot revoke a previously printed or saved contact QR or contact file.
- On the guest/public page, the same business-card design presents the published contact snapshot, embedded URL QR, clickable contact methods and download/print actions. Contacts are opt-in; do not publish your confidential contact details.

## Testing
Syntax checked, V2 model and operational-workflow tests and the new UI/QR-generation tests pass in Node. The UI test uses mock DOM storage, the actual bundled QR encoder, simulated login/signup states, card HTML, vCard content, contact URL validation, and published/edited/guest rendering. Live deployment, actual mobile visual rendering, print pagination and camera scanning were not verified in this environment (Chromium's executable is missing). Check at least two screen sizes and scan both unpublished/contact and published/link QR codes with an actual phone before distributing the card. Use test data for public publishing/closing. 
