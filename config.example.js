// Copy this file to config.js and fill in your own Supabase project's values,
// or just run setup.ps1 / setup.sh — it writes config.js for you.
//
// Both values are PUBLIC, RLS-protected credentials — safe to commit and serve.
window.LETTERHEAD_CONFIG = {
  // Your Supabase project URL (Dashboard → Project Settings → API).
  supabaseUrl: "https://YOUR-PROJECT-REF.supabase.co",
  // Your Supabase publishable (anon) API key — same settings page.
  supabaseKey: "YOUR_PUBLISHABLE_KEY",
  // Optional: the Quick Add browser extension's ID, from chrome://extensions
  // after "Load unpacked" (see extension/README.md). Leave "" to disable the
  // one-click extension handoff — the manual paste box always works.
  quickAddExtensionId: ""
};
