# Letterhead

Cold outreach, without the busywork — and without ever letting a robot press
Send. Letterhead keeps your CV, your message template, and your target-company
list in one place, writes a personalized, CV-attached draft for each contact,
and files it into **your own Gmail Drafts folder**. You open Gmail, read it,
and hit Send yourself. Nothing goes out automatically, ever.

![A finished draft on Letterhead's letter sheet, with its quality score](docs/screenshots/draft.png)

*Screenshots show the real app with made-up people and companies.*

What it does:

- **Per-company Gmail drafts** with your CV attached, created via the Gmail
  API in each signed-in user's own account.
- **AI-written drafts** (optional, needs an Anthropic API key): a writer →
  judge loop drafts each email, scores it against a rubric, and rewrites until
  it clears the quality bar — or flags it "needs review" instead of sending
  junk. An ⓘ button shows exactly what every draft was built from.
- **Quick Add**: paste a job posting, team page, or LinkedIn profile — or use
  the one-click browser extension — and the contact details are extracted for
  you.
- **Research before writing** (optional): proposes a few things worth looking
  up about the person and company, runs only the ones you tick, and feeds the
  findings into the draft.
- **LinkedIn mode**: per-contact toggle that writes a short DM to copy-paste
  instead of an email.
- **Multi-user by design**: everyone signs in with their own Google account;
  row-level security means each person only ever sees their own data.

## What it looks like

**Your outreach list.** Each contact shows whether its draft is ready, pending or held back for scoring too low.

![The companies list with drafted, pending and held rows](docs/screenshots/companies.png)

**How a draft was made.** Every attempt, its score and the judge's notes, alongside what the writer was given.

<img src="docs/screenshots/trace.png" alt="The trace panel with two attempts, their scores and the judge's notes" width="600">

## Using it

**If someone already runs a Letterhead instance** (for a friend group, a
course, a career service): you need zero setup. Ask them for the URL and —
while their Google app is in Testing mode — to add your Gmail address as a
test user. Sign in, upload a CV, add companies, go.

**If you're setting up your own copy**, you run the backend. One script does
almost all of it:

```
git clone https://github.com/kasig005/letterhead-repo
cd letterhead-repo
./setup.ps1        # Windows — or ./setup.sh on Mac/Linux
```

You'll need (all free):

1. A [Supabase](https://supabase.com) account with an empty project
   (create one at [database.new](https://database.new)) — the script applies
   the schema, deploys the functions, and writes `config.js` for you.
2. A **Google Cloud OAuth client** so drafts can be created in users' Gmail —
   the script prints the exact console clicks when it finishes. Ten minutes.
3. Any **static host** for `index.html` + `config.js` (Cloudflare Pages,
   Netlify, GitHub Pages, S3…). There is no build step.
4. Optional: an **Anthropic API key** for the AI features. Skip it and
   Letterhead still works as a `{{token}}` mail-merge tool.

Opening `index.html` before it's configured shows a built-in setup screen
with these same instructions — a fresh download guides you instead of
breaking.

Prefer manual setup, or can't run the script? Every step it automates is
plain Supabase CLI / dashboard work: apply `supabase/migrations/` in order,
deploy the five functions in `supabase/functions/`, set the secrets
(`GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, optionally `ANTHROPIC_API_KEY`),
and copy `config.example.js` to `config.js` with your project's URL and
publishable key.

### The Quick Add browser extension

`extension/` is an optional Manifest V3 Chrome extension that grabs the page
you're on (including full LinkedIn profiles) and drops it into Letterhead as
a pending row. Load it unpacked, put its ID into `config.js`
(`quickAddExtensionId`), and point the URL constants in
`extension/popup.js`, `extension/background.js`, and
`extension/manifest.json` at your deployed site. Details in
`extension/README.md`. Without it, the "Quick add from text" paste box does
the same job.

## Honest limits

- **Google Testing mode**: until a Google app passes verification, only
  emails listed as Test users can sign in (up to 100), and their Google
  refresh tokens expire after 7 days — users just sign in again.
  `gmail.compose` is a *restricted* scope, so full public verification
  requires Google's security review; for a personal instance or a small
  group, Testing mode is the practical path and works fine.
- The AI features cost real Anthropic API credits. Web research runs only on
  an explicit, confirmed click.

## How it's built

- **Frontend** — `index.html`, one self-contained static page, no build step.
  Instance settings live in `config.js` (`window.LETTERHEAD_CONFIG`). Uses the
  Supabase JS client from a CDN for auth, database, storage, and function
  calls.
- **Backend** — [Supabase](https://supabase.com): Postgres with row-level
  security, Google sign-in, private per-user CV storage, and five Edge
  Functions:

  | Function | Job |
  |---|---|
  | `create-draft` | The only code that touches Gmail. Exchanges the caller's stored refresh token, builds the MIME message with the CV attached, creates the draft in *their* account. |
  | `generate-draft` | Writer → judge quality loop against the Claude API; stores the best draft, its score, and a full generation trace. |
  | `extract-contact` | One Claude call that pulls company/role/contact (or a full LinkedIn profile) out of pasted text. |
  | `suggest-research` | Proposes research questions about the contact. Never runs them. |
  | `run-research` | Runs the selected questions with Claude's web-search tool, on explicit click only. |

- **`supabase/migrations/`** — the full schema in order: tables and RLS
  (`0001`), CV storage bucket (`0002`), token-storage RPC (`0003`), then the
  generated-draft, quality-gate, research, CV-text, trace, and brief columns
  (`0004`–`0009`).

### Data model

| Table | Purpose |
|---|---|
| `profiles` | One row per user, auto-created on signup. |
| `templates` | One editable subject/body/sign-off per user. |
| `companies` | Each user's outreach list, per-row status, channel, generated drafts, research, and trace. |
| `cv_files` | Metadata + extracted text for the CV in the private `cv-files` bucket. |
| `google_tokens` | Refresh tokens. Writable by the owning user, readable only by the service role — the client can never read a token back. |

### Security notes

- The values in `config.js` are public, RLS-protected credentials — safe to
  commit and serve. No service-role key or secret exists anywhere in this
  repo; Edge Functions read theirs from Supabase's runtime environment.
- Never commit a service-role key, a Google client secret, or anyone's
  refresh token.
