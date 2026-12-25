# Letterhead one-command setup (Windows).
#
#   .\setup.ps1
#
# Walks you through wiring your own copy of Letterhead to your own Supabase
# project: applies the database migrations, deploys the Edge Functions, sets
# the server secrets, and writes config.js for the frontend. The only steps it
# can't do for you are the Google OAuth client (console.cloud.google.com) and
# picking a static host — it prints exact instructions for both at the end.
#
# Requires the Supabase CLI: https://supabase.com/docs/guides/cli
#   scoop install supabase    (or: npm install -g supabase)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Note($msg) { Write-Host "    $msg" -ForegroundColor DarkGray }

# --- 0. Supabase CLI present? -------------------------------------------------
Step "Checking for the Supabase CLI"
$cli = Get-Command supabase -ErrorAction SilentlyContinue
if (-not $cli) {
  Write-Host "The Supabase CLI isn't installed." -ForegroundColor Yellow
  Write-Host "Install it first, then re-run this script:"
  Write-Host "  scoop install supabase        # https://scoop.sh"
  Write-Host "  npm install -g supabase       # if you have Node"
  Write-Host "  or download: https://github.com/supabase/cli/releases"
  exit 1
}
Note "Found: $($cli.Source)"

# --- 1. Logged in? --------------------------------------------------------------
Step "Checking Supabase login"
supabase projects list *> $null
if ($LASTEXITCODE -ne 0) {
  Note "Not logged in yet - opening the browser login flow."
  supabase login
  if ($LASTEXITCODE -ne 0) { Write-Host "Login failed - re-run the script once you can run 'supabase login'." -ForegroundColor Red; exit 1 }
}
Note "Logged in."

# --- 2. Which project? ----------------------------------------------------------
Step "Linking your Supabase project"
Write-Host "If you don't have a project yet: create one (free tier is fine) at https://database.new"
Write-Host "Your project ref is the 20-character id in its dashboard URL:"
Write-Host "  https://supabase.com/dashboard/project/<PROJECT-REF>"
$projectRef = (Read-Host "Project ref").Trim()
if ($projectRef -notmatch '^[a-z0-9]{15,30}$') { Write-Host "That doesn't look like a project ref." -ForegroundColor Red; exit 1 }

supabase link --project-ref $projectRef
if ($LASTEXITCODE -ne 0) { Write-Host "Linking failed - check the ref and your database password, then re-run." -ForegroundColor Red; exit 1 }

# --- 3. Database schema ---------------------------------------------------------
Step "Applying database migrations (tables, RLS policies, storage bucket)"
supabase db push
if ($LASTEXITCODE -ne 0) { Write-Host "Migration push failed - fix the error above and re-run; the script is safe to re-run." -ForegroundColor Red; exit 1 }

# --- 4. Edge Functions ----------------------------------------------------------
Step "Deploying the five Edge Functions"
$functions = @("create-draft", "generate-draft", "extract-contact", "suggest-research", "run-research")
foreach ($fn in $functions) {
  Note "deploying $fn..."
  supabase functions deploy $fn
  if ($LASTEXITCODE -ne 0) { Write-Host "Deploying $fn failed - fix the error above and re-run." -ForegroundColor Red; exit 1 }
}

# --- 5. Server secrets ----------------------------------------------------------
Step "Server secrets"
Write-Host "Google OAuth credentials (needed for Gmail drafts). If you haven't made"
Write-Host "them yet, press Enter to skip - the script prints how at the end, and you"
Write-Host "can set them later with: supabase secrets set GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=..."
$googleId = (Read-Host "GOOGLE_CLIENT_ID (blank to skip)").Trim()
if ($googleId) {
  $googleSecret = (Read-Host "GOOGLE_CLIENT_SECRET").Trim()
  supabase secrets set "GOOGLE_CLIENT_ID=$googleId" "GOOGLE_CLIENT_SECRET=$googleSecret"
}

Write-Host ""
Write-Host "Anthropic API key (optional - powers AI draft writing, Quick Add extraction,"
Write-Host "and research). Without it the app still works with plain {{token}} templates."
$anthropicKey = (Read-Host "ANTHROPIC_API_KEY (blank to skip)").Trim()
if ($anthropicKey) {
  supabase secrets set "ANTHROPIC_API_KEY=$anthropicKey"
  $wsId = (Read-Host "ANTHROPIC_WORKSPACE_ID (only if your key is identity-linked; blank to skip)").Trim()
  if ($wsId) { supabase secrets set "ANTHROPIC_WORKSPACE_ID=$wsId" }
}

# --- 6. Frontend config ---------------------------------------------------------
Step "Writing config.js"
Write-Host "Paste your project's publishable (anon) API key - Dashboard -> Project"
Write-Host "Settings -> API keys. It's a public, RLS-protected value."
$anonKey = (Read-Host "Publishable/anon key").Trim()
if (-not $anonKey) { Write-Host "No key given - copy config.example.js to config.js and fill it in yourself." -ForegroundColor Yellow }
else {
  $configJs = @"
// Letterhead instance configuration - written by setup.ps1.
// Both values are PUBLIC, RLS-protected credentials - safe to commit and serve.
window.LETTERHEAD_CONFIG = {
  supabaseUrl: "https://$projectRef.supabase.co",
  supabaseKey: "$anonKey",
  // Optional: the Quick Add browser extension's ID (see extension/README.md).
  quickAddExtensionId: ""
};
"@
  $configJs | Out-File -FilePath (Join-Path $PSScriptRoot "config.js") -Encoding utf8
  Note "config.js written."
}

# --- 7. What's left (the parts only you can do) ---------------------------------
Step "Done with the automated part. Three manual steps remain:"
Write-Host @"

1. GOOGLE OAUTH CLIENT  (console.cloud.google.com, ~10 minutes)
   - Create a project, enable the Gmail API.
   - OAuth consent screen: External + Testing mode; add each user's email
     under Test users; add the scope
     https://www.googleapis.com/auth/gmail.compose under Data access.
   - Credentials -> Create OAuth client -> Web application:
       Authorized JavaScript origin:  your static host URL (step 3)
       Authorized redirect URI:       https://$projectRef.supabase.co/auth/v1/callback
   - Then wire it into Supabase (dashboard):
       Authentication -> Providers -> Google: paste Client ID + Secret.
   - And (if you skipped it above):
       supabase secrets set GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=...

2. SUPABASE AUTH URLS  (dashboard -> Authentication -> URL Configuration)
   - Site URL: your static host URL.
   - Add the same URL to Redirect URLs.

3. HOST THE FRONTEND
   - Serve this folder's index.html + config.js from any static host
     (Cloudflare Pages, Netlify, GitHub Pages, S3...), or locally to try it:
       npx serve .
   - The host URL must match the OAuth origin and the Supabase Site URL.

Open the site, sign in with a Google account you listed as a test user, and
you're in business. Re-run this script any time - every step is idempotent.
"@
