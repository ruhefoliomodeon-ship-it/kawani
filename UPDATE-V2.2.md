# KAWANI V2.2 — Learn with KAWANI
A separate original HTML/CSS/JavaScript animated guided demo. A fictional female host has animated eyes, mouth and gestures, illustrated sample screens, a step-by-step bilingual narration script, and accessible player controls. No third-party images or video assets are used. The guide does not read, write or display any real workspace or account records.

## Update the existing V2.1 project
1. Back up the current project or create a Git branch before applying the update.
2. Extract the ZIP into the existing KAWANI V2.1 folder. Copy:
   - guide.html (new, at the same level as index.html)
   - css/guide.css (new)
   - js/guide-content.js (new)
   - js/guide.js (new)
   - js/app.js (replace)
   - js/backend.js (replace)
   - css/app.css (replace)
   Leave all other existing files and folders unchanged, especially config.js, index.html, the V2 scripts, assets, and Supabase setup/migration files.
3. Preview from a local web server. The existing login page now links to Watch Guided Demo, and Profile → Help & demo → Guided Demo links to the same page.
4. Push the changed files to your existing GitHub repository and let Vercel redeploy. Do not create another Supabase project or run any SQL. The guide works independently of cloud authentication.

## How the guide works
- Click Play to begin. A browser speech-synthesis voice reads each script segment, advancing through animated cards after each segment.
- Narration settings offer Taglish or English, selectable device voices and 0.85×/1×/1.15× speed. Automatic voice selection prefers a Filipino voice for Taglish or an English voice for English, and natural/enhanced voice names if the device provides them. Voice availability, language pronunciation and quality depend on browser/OS; the package does not contain studio-recorded audio. A speech failure or no device voice automatically uses timed captions.
- Pause, previous/next step, restart chapter, seek using the step slider, mute, or jump to any of 16 chapters. Pausing and resuming restarts the current narration segment to avoid browser speech-resume issues. The 48-step course is approximately 11 minutes at typical narration pace; actual time varies.
- Progress, language and voice preferences are kept in browser-local storage only and do not sync with your account. Playback never starts speaking automatically when opening the page.
- The stage uses original CSS character animation and animated illustrated sample interface states, not captured real records. The scene controls shown inside the illustration are visual examples, not actual app transactions. Captions and lesson points remain readable without speech; prefers-reduced-motion disables character and screen animations.
- The chapters cover registration, customizing roles, Home/Workspace, tasks/calendar, budget and liquidation/check payments, procurement/claims, document registry, district liaison, shared links, stock/property, programs/projects, everyday office tools, sharing and calling cards, and practice. Role descriptions are configuration guidance, not official position requirements.

## Practice workspace
The learner may choose Practice workspace inside the guide. The explicit practice link opens the existing local browser-only demo and sample record setup. It never creates or modifies actual cloud records. Returning to the guide or exiting practice preserves any saved KAWANI cloud session. Actual public sharing and guest submissions require a configured cloud account. A signed-in user who accesses the guide via Profile can return directly to their profile.

## Tests
All previous V2.0 and V2.1 Node tests passed, together with two new tests for guide playback and integration. The tests cover all 16 chapters and 48 steps, speech selection with mocked device voices, pause/restart, stale event handling, captions fallback, chapter/step navigation, language, completion, guide links, practice routing and cloud-session preservation. JavaScript syntax checks pass.
Actual device speech, visual browser rendering, audio quality, mobile gestures and deployed route behavior were not verified here because the Chromium browser binary is unavailable. Test guide.html on your own phone and desktop using speaker or headphones, try Taglish and English, and check navigation back to Profile and into practice before public launch.
