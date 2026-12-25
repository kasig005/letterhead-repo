#!/usr/bin/env bash
# Letterhead one-command setup (Mac / Linux).
#
#   ./setup.sh
#
# Walks you through wiring your own copy of Letterhead to your own Supabase
# project: applies the database migrations, deploys the Edge Functions, sets
# the server secrets, and writes config.js for the frontend. The only steps it
# can't do for you are the Google OAuth client (console.cloud.google.com) and
# picking a static host — it prints exact instructions for both at the end.
#
# Requires the Supabase CLI: https://supabase.com/docs/guides/cli
#   brew install supabase/tap/supabase   (or: npm install -g supabase)

set -euo pipefail
cd "$(dirname "$0")"

step() { printf '\n\033[36m==> %s\033[0m\n' "$1"; }
note() { printf '    \033[90m%s\033[0m\n' "$1"; }

# --- 0. Supabase CLI present? -------------------------------------------------
step "Checking for the Supabase CLI"
if ! command -v supabase >/dev/null 2>&1; then
  echo "The Supabase CLI isn't installed. Install it first, then re-run this script:"
  echo "  brew install supabase/tap/supabase"
  echo "  npm install -g supabase"
  echo "  or download: https://github.com/supabase/cli/releases"
  exit 1
fi
note "Found: $(command -v supabase)"

# --- 1. Logged in? --------------------------------------------------------------
step "Checking Supabase login"
if ! supabase projects list >/dev/null 2>&1; then
  note "Not logged in yet — opening the browser login flow."
  supabase login
fi
note "Logged in."

# --- 2. Which project? ----------------------------------------------------------
step "Linking your Supabase project"
echo "If you don't have a project yet: create one (free tier is fine) at https://database.new"
echo "Your project ref is the 20-character id in its dashboard URL:"
echo "  https://supabase.com/dashboard/project/<PROJECT-REF>"
read -r -p "Project ref: " PROJECT_REF
PROJECT_REF="$(echo "$PROJECT_REF" | tr -d '[:space:]')"
if ! echo "$PROJECT_REF" | grep -Eq '^[a-z0-9]{15,30}$'; then
  echo "That doesn't look like a project ref." >&2; exit 1
fi
supabase link --project-ref "$PROJECT_REF"

# --- 3. Database schema ---------------------------------------------------------
step "Applying database migrations (tables, RLS policies, storage bucket)"
supabase db push

# --- 4. Edge Functions ----------------------------------------------------------
step "Deploying the five Edge Functions"
for fn in create-draft generate-draft extract-contact suggest-research run-research; do
  note "deploying $fn…"
  supabase functions deploy "$fn"
done

# --- 5. Server secrets ----------------------------------------------------------
step "Server secrets"
echo "Google OAuth credentials (needed for Gmail drafts). If you haven't made"
echo "them yet, press Enter to skip — the script prints how at the end, and you"
echo "can set them later with: supabase secrets set GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=..."
read -r -p "GOOGLE_CLIENT_ID (blank to skip): " GOOGLE_ID
if [ -n "$GOOGLE_ID" ]; then
  read -r -p "GOOGLE_CLIENT_SECRET: " GOOGLE_SECRET
  supabase secrets set "GOOGLE_CLIENT_ID=$GOOGLE_ID" "GOOGLE_CLIENT_SECRET=$GOOGLE_SECRET"
fi

echo
echo "Anthropic API key (optional — powers AI draft writing, Quick Add extraction,"
echo "and research). Without it the app still works with plain {{token}} templates."
read -r -p "ANTHROPIC_API_KEY (blank to skip): " ANTHROPIC_KEY
if [ -n "$ANTHROPIC_KEY" ]; then
  supabase secrets set "ANTHROPIC_API_KEY=$ANTHROPIC_KEY"
  read -r -p "ANTHROPIC_WORKSPACE_ID (only if your key is identity-linked; blank to skip): " WS_ID
  if [ -n "$WS_ID" ]; then
    supabase secrets set "ANTHROPIC_WORKSPACE_ID=$WS_ID"
  fi
fi

# --- 6. Frontend config ---------------------------------------------------------
step "Writing config.js"
echo "Paste your project's publishable (anon) API key — Dashboard → Project"
echo "Settings → API keys. It's a public, RLS-protected value."
read -r -p "Publishable/anon key: " ANON_KEY
ANON_KEY="$(echo "$ANON_KEY" | tr -d '[:space:]')"
if [ -z "$ANON_KEY" ]; then
  echo "No key given — copy config.example.js to config.js and fill it in yourself."
else
  cat > config.js <<EOF
// Letterhead instance configuration — written by setup.sh.
// Both values are PUBLIC, RLS-protected credentials — safe to commit and serve.
window.LETTERHEAD_CONFIG = {
  supabaseUrl: "https://$PROJECT_REF.supabase.co",
  supabaseKey: "$ANON_KEY",
  // Optional: the Quick Add browser extension's ID (see extension/README.md).
  quickAddExtensionId: ""
};
EOF
  note "config.js written."
fi

# --- 7. What's left (the parts only you can do) ---------------------------------
step "Done with the automated part. Three manual steps remain:"
cat <<EOF

1. GOOGLE OAUTH CLIENT  (console.cloud.google.com, ~10 minutes)
   - Create a project, enable the Gmail API.
   - OAuth consent screen: External + Testing mode; add each user's email
     under Test users; add the scope
     https://www.googleapis.com/auth/gmail.compose under Data access.
   - Credentials → Create OAuth client → Web application:
       Authorized JavaScript origin:  your static host URL (step 3)
       Authorized redirect URI:       https://$PROJECT_REF.supabase.co/auth/v1/callback
   - Then wire it into Supabase (dashboard):
       Authentication → Providers → Google: paste Client ID + Secret.
   - And (if you skipped it above):
       supabase secrets set GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=...

2. SUPABASE AUTH URLS  (dashboard → Authentication → URL Configuration)
   - Site URL: your static host URL.
   - Add the same URL to Redirect URLs.

3. HOST THE FRONTEND
   - Serve this folder's index.html + config.js from any static host
     (Cloudflare Pages, Netlify, GitHub Pages, S3…), or locally to try it:
       npx serve .
   - The host URL must match the OAuth origin and the Supabase Site URL.

Open the site, sign in with a Google account you listed as a test user, and
you're in business. Re-run this script any time — every step is idempotent.
EOF
