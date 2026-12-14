# Self-hosting this fork

This file exists only on the `selfhost` branch. It covers two things: how the branches are
arranged so fixes can go back to upstream cleanly, and how to stand up and deploy your own
instance using nothing but a browser.

## Branches

| Branch | What it holds | Deployed? | PRs to upstream? |
|---|---|---|---|
| `main` | Mirror of `scoutplan/scoutplan` `main`. Never commit here. | No | — |
| `selfhost` | Upstream + your self-hosting setup + your fixes and features. | **Yes** | **Never** |
| `fix/<topic>`, `feature/<topic>` | One issue each, branched from upstream `main`. Short-lived. | Via merge into `selfhost` | If you choose |

Long-lived branches are only `main`, `selfhost`, and any issue branch with an upstream PR open or
planned. Everything else lives as tidy commits in `selfhost`'s history.

**Working on an issue:**

1. Branch from upstream, so the work stands on its own without the self-hosting setup:
   `git fetch upstream && git switch -c fix/<topic> upstream/main` (or `feature/<topic>`).
2. Work in as many small commits as you like. Keep them local while iterating.
3. When the issue is done, tidy the branch into one commit, or a few that each make sense on
   their own: `git rebase -i upstream/main`. Squash **before** the branch is first pushed;
   squashing afterwards means force-pushing.
   - Keep a bug fix in its own commit, separate from a feature built on it, because upstream may
     take one and not the other.
   - Write the commit message so you'll recognise it later: a subject naming the change and a
     body explaining why. You'll find it again by its description, not its hash
     (`git log selfhost --oneline --grep "<words>"`).
4. Merge into `selfhost` (`git switch selfhost && git merge fix/<topic>`), push, and run
   **deploy** to try it.
5. Delete the issue branch, unless you're sending it upstream now. Its commits stay in `selfhost`.
6. To send a change upstream later, rebuild a branch from the commit:
   `git switch -c fix/<topic> upstream/main && git cherry-pick <sha>`, then open the PR from it to
   `scoutplan/scoutplan:main`.
7. If you started on `selfhost` by mistake, keep the work in its own commit and cherry-pick it
   onto a fresh branch from `upstream/main` as in step 6.

**Picking up upstream changes:** `git fetch upstream && git switch selfhost && git merge upstream/main`.
Conflicts should be rare. Apart from the mail-sender change below and the note at the top of
`README.md`, the self-hosting setup only adds
new files and changes none of upstream's.

**Before opening a PR**, compare against upstream (`git diff upstream/main...fix/<topic> --stat`). If
any of the files below show up, the branch was started from `selfhost` by mistake, or a cherry-pick
brought in self-hosting changes.

Self-hosting only: never send upstream
- `config/deploy.selfhost.yml`
- `config/selfhost/` (backup, restore and create-admin scripts)
- `app/javascript/controllers/fontawesome_free_controller.js` (free substitutes for Pro icons)
- `app/javascript/controllers/selfhost_fonts_controller.js` and `public/selfhost-fonts/` (Inter,
  Besley and Montserrat served from this site)
- `.github/workflows/selfhost-deploy.yml`
- `config/credentials/production.yml.enc`
- `SELFHOST.md`
- The note at the top of `README.md` pointing here

The one change to upstream's code is `MAIL_FROM` / `SUPPORT_MAIL_FROM` in the mailers and Devise:
Postmark only sends from a domain you've verified. It defaults to upstream's addresses, so it can be
offered to them as its own PR.

## What you need

| Thing | Used for | Rough cost |
|---|---|---|
| Oracle Cloud Always Free ARM server | Runs the app, jobs, Postgres and Redis | free |
| A domain (Namecheap) | The app's address and email | existing |
| Backblaze B2, two buckets | Uploaded files; nightly database backups | pennies |
| Postmark | Sign-in links and all outbound email | free up to 100/mo, then $15/mo |
| Font Awesome kit (free) | Icons | free |
| GitHub Actions on your fork | Builds and deploys | free |

Optional, add any time by adding the secret and re-running **deploy**: Google sign-in and address
lookups, Mapbox maps, Twilio texting, Mailgun inbound email, Stripe, OpenAI or Sentry. Event
weather comes from Open-Meteo and needs no key.

**Google Maps key (`GOOGLE_API_KEY` secret):** suggests addresses as you type one in the address
book or on the event form, and looks up each location's coordinates. With coordinates, the event
weather is for the place itself rather than the nearest city named in its address. In Google
Cloud the key needs the Maps JavaScript, Places API (New) and Geocoding APIs. Restrict it by API
rather than by website: the coordinate lookup runs on the server, and Google's Geocoding API
refuses a website-restricted key (`REQUEST_DENIED`). Addresses picked from the suggestions still
get their coordinates either way. Without the key there are no suggestions, and weather finds the
city from the address. Locations saved before the key was added get their coordinates from
`locations:geocode` (see "Day to day").

**Mapbox token (`MAPBOX_TOKEN` secret):** draws the maps on the event page and in the address book:
two images per location (a wider, slightly zoomed-out one for the event page), with a pin at its
coordinates, fetched by the server from Mapbox's Static Images API, stored with the location's
files and fetched again only when its coordinates change. Locations saved before the token was
added get their images the first time their map is shown.
Use a public token (`pk.`) from your Mapbox account with no URL restrictions, since the server
fetches the images. A location without coordinates shows no map. Without a Mapbox token, the
maps come from Google's Maps Embed API instead, which the Google key then also needs.

## One-time setup

### 1. SSH key for deploys (Windows PowerShell)

Windows 10 and 11 include OpenSSH, so this works without WSL:

```powershell
ssh-keygen -t ed25519 -f $HOME\.ssh\scoutplan_deploy -N '""'
```

This makes `scoutplan_deploy` (private) and `scoutplan_deploy.pub` (public) in `C:\Users\<you>\.ssh\`.

### 2. Server (Oracle Cloud Always Free)

1. Sign up at cloud.oracle.com. A card is required for verification but isn't charged for
   Always Free resources. Your **home region** is permanent and free servers can only be made
   there, so pick one near you.
2. **Recommended:** upgrade the account to *Pay As You Go* (Billing → Upgrade). Always Free
   resources stay free, but Oracle stops reclaiming "idle" free servers, and free ARM capacity
   is much easier to get. Optionally set a budget alert at $1 so any charge is visible at once.
3. Compute → Instances → Create instance:
   - **Image:** Canonical Ubuntu 24.04 (not the "Minimal" variant).
   - **Shape:** Ampere → `VM.Standard.A1.Flex`, 2 OCPUs and 12 GB is plenty (free up to 4 and 24).
   - **Networking:** create a new public subnet; assign a public IPv4 address.
   - **SSH keys:** paste the contents of `scoutplan_deploy.pub`.
   - **Boot volume:** 100 GB is fine (200 GB total is free).
   - "Out of capacity" means try another availability domain or try again later; Pay As You Go
     mostly avoids it.
4. Make the IP permanent: instance → Attached VNICs → the VNIC → IPv4 Addresses → edit →
   *Reserved public IP* (one is free). Otherwise it changes if the server is ever stopped.
5. Open the web ports in Oracle's cloud firewall (a new subnet only allows SSH, port 22):
   instance → Primary VNIC → the subnet → its Security List → Add Ingress Rules: Stateless off,
   source CIDR `0.0.0.0/0`, IP protocol TCP, source port range blank, destination port range
   `80,443`. If the VNIC has a Network Security Group, add the same rule there. Without this the
   site times out; `prepare-oracle` checks it and says so.

The server also has its own firewall, and Oracle only allows SSH as `ubuntu`; the workflow's
`prepare-oracle` command fixes both in step 8.

### 3. DNS (Namecheap → Domain List → Manage → Advanced DNS)

*Testing first without a domain? Skip this and step 5; see "Testing without a domain" below.*

Pick the app's hostname, for example `plan.example.org`:

- `A` record: host `plan` → the server's IP.

The A record must resolve before the first run, because that run requests the HTTPS certificate.

### 4. Backblaze B2

Two private buckets, each with its own key, so a leaked app key can't delete the backups. For each:
Buckets → Create a Bucket, a unique name, **Private**, Default Encryption **Enable**, Object Lock
**Disable**. Both show the same **Endpoint** on their card (e.g. `s3.us-west-004.backblazeb2.com`);
the region is its middle part (`us-west-004`).

1. **Files bucket** (e.g. `yourname-scoutplan-files`): uploaded files, written the moment they're
   uploaded. Lifecycle Settings → *Use custom lifecycle rules* → File Path blank, days till hide
   blank, days till delete `30`. Files the app deletes stay recoverable for 30 days, matching the
   database backups, so restoring an older database doesn't point at files already gone.
2. **Backups bucket** (e.g. `yourname-scoutplan-backups`): Lifecycle Settings → custom rule, File
   Path `db-backups/`, days till hide `30`, days till delete `1`. A month of nightly dumps.
3. Application Keys → Add a New Application Key, once per bucket: access to that one bucket only,
   Read and Write. Copy the `keyID` and `applicationKey` at once; the latter is shown once. Don't
   use the Master Application Key.

### 5. Postmark

1. Create a server (any name) and copy its **Server API token**.
2. Sender Signatures → Domains → add the domain of `MAIL_FROM` and put the DKIM (TXT) and
   Return-Path (CNAME) records it shows at your DNS host. With `EMAIL_DOMAIN` set to the same
   domain (recommended, below), that one domain covers everything:
   - sign-in links, password resets and help mail come from `MAIL_FROM`;
   - everything a unit sends (reminders, RSVP nags, digests, messages) comes from
     `"<Unit name>" <unit-slug@EMAIL_DOMAIN>`. `create-admin` sets the unit's slug to `MAIL_FROM`'s
     local part, so that's the same address under the unit's name.

   Make `MAIL_FROM` a real address (an alias forwarding to whoever helps members), because replies
   arrive there: replies to sign-in mail, reminders, nags, digests and event announcements all go
   to the From address. Unit messages reply to their author, RSVP confirmations to the event's
   organizers (or the unit's admins), and the email telling organizers about new RSVPs to the
   unit's address. Nothing RSVPs by email reply: members RSVP with the links in each email.

   If you prefer upstream's arrangement (`EMAIL_DOMAIN` = `mail.example.org`), add that domain in
   Postmark too; its records go at host names ending in `.mail`, and mail to it isn't received.
3. New accounts can only email addresses on your own domain until you request approval in
   Postmark. Ask for it once DNS verifies.

### 6. Font Awesome

At fontawesome.com → Kits → create a kit, then in its **Settings**:

- **Icons:** Free. **Technology:** SVG (upstream's views rely on SVG-only features such as
  `data-fa-transform`). **Version:** the latest 6.x, matching upstream's icon names.
- **Domains:** your app's hostname (the sslip.io one while testing; add the real domain later).
- The kit code is the part before `.js` in its embed URL, `https://kit.fontawesome.com/<code>.js`.

Upstream pays for a Pro kit. `app/javascript/controllers/fontawesome_free_controller.js` makes its
views work on the free one without editing them: Pro styles (light, thin, duotone) show the free
regular or solid icon, and Pro-only icons show the closest free icon from the `PRO_SUBSTITUTES`
list at the top of that file. It only fills in what the loaded kit lacks, so there's no setting to
switch: point `FONT_AWESOME_KIT_ID` at a Pro kit and the Pro icons show instead. The kit ID has to
be valid either way, because the free icons come from the kit too; without one, no icons load. If
upstream later adds a Pro-only icon, it shows as a question mark (hover for its name, and the
browser console logs a warning) until a line is added to that list.

Upstream loads Inter from rsms.me, and its serif headings (Clarendon Text Pro) and wide type
(Proxima Nova Wide) from an Adobe Fonts kit that only serves upstream's domains. This instance
serves its own fonts instead: `public/selfhost-fonts/` holds Inter, Besley and Montserrat
(variable weight, upright and italic, Latin and Latin Extended; SIL Open Font License, copied
beside them), and `selfhost_fonts_controller.js` adds their stylesheet and points the theme's
`--font-sans`, `--font-serif` and `--font-wide` at them. No third party sees your visitors, and
no account or key is needed. Upstream's layouts still request the rsms.me and Adobe stylesheets;
browsers download no fonts from either.

### 7. GitHub settings on your fork

**Default branch:** Settings → General → Default branch → switch to `selfhost`. GitHub only offers
"Run workflow" for workflows on the default branch, and `main` is just a mirror of upstream.

**Enable Actions:** Actions tab → "I understand my workflows, go ahead and enable them".
(Upstream's own `CI` workflow is also listed. It only runs when you publish a release or start it by
hand, and it would fail without their DigitalOcean token, so leave it alone.)

**Variables** (Settings → Secrets and variables → Actions → Variables tab):

| Name | Example |
|---|---|
| `SERVER_IP` | `203.0.113.10` |
| `APP_HOST` | `plan.example.org` |
| `SCOUTPLAN_ADMINS` | your login email (comma-separate several) |
| `MAIL_FROM` | `scoutplan@example.org`: a real address on the domain verified in Postmark (step 5) |
| `EMAIL_DOMAIN` | `example.org`, the domain of `MAIL_FROM` (step 5) |
| `STORAGE_ENDPOINT` | `s3.us-west-004.backblazeb2.com`, as the bucket shows it (`https://` is added if missing) |
| `STORAGE_REGION` | `us-west-004` |
| `STORAGE_BUCKET` | the files bucket's name |
| `BACKUP_ENDPOINT` | same as `STORAGE_ENDPOINT` |
| `BACKUP_REGION` | same as `STORAGE_REGION` |
| `BACKUP_BUCKET` | the backups bucket's name |
| `FONT_AWESOME_KIT_ID` | your kit code |

**Secrets** (same page, Secrets tab):

| Name | Value |
|---|---|
| `SSH_PRIVATE_KEY` | the whole contents of `scoutplan_deploy` (the file without `.pub`) |
| `RAILS_MASTER_KEY` | provided separately; decrypts `config/credentials/production.yml.enc` |
| `SECRET_KEY_BASE` | provided separately, or any 128 random hex characters |
| `POSTGRES_PASSWORD` | provided separately, or any long random string; **never change it after the first run** |
| `POSTMARK_API_TOKEN` | from step 5 |
| `STORAGE_KEY_ID` | files key's `keyID` |
| `STORAGE_SECRET` | files key's `applicationKey` |
| `BACKUP_KEY_ID` | backups key's `keyID` |
| `BACKUP_KEY_SECRET` | backups key's `applicationKey` |

### 8. First run

Actions → **Self-hosted deploy** → Run workflow → branch `selfhost`:

1. Command `prepare-oracle` (once per new server, about a minute): lets the deploy key log in
   as root, opens ports 80/443 on the server's own firewall, and checks from outside that
   Oracle's cloud firewall lets them through (it fails naming the fix if not; re-run it any time
   to check again).
2. Command `setup`.

That installs Docker on the server, starts Postgres, Redis and the backup job, builds the app on the server,
starts it behind HTTPS, and loads the database schema. Expect 10–20 minutes the first time.
Then open `https://<APP_HOST>` and sign in with an email listed in `SCOUTPLAN_ADMINS`.

## Testing without a domain

You can try the instance on its IP before setting up DNS or Postmark:

- **Address:** set `APP_HOST` to `<ip-with-dashes>.sslip.io`, e.g. `203-0-113-10.sslip.io` for
  `203.0.113.10`. sslip.io is a free public service whose names resolve to the IP written in them,
  so HTTPS certificates work with no DNS of your own. (A bare IP can't get a certificate, and the
  app insists on HTTPS.)
- **Email:** leave `POSTMARK_API_TOKEN` unset; give `MAIL_FROM` and `EMAIL_DOMAIN` placeholders such
  as `test@example.com` and `example.com`. Outbound mail is also off until the `deliver_email`
  flag is enabled at `/flipper`, so nothing tries to send.
- **Signing in:** the site's own sign-up emails a code, so instead run the workflow command
  `create-admin` after `setup`. It makes a password login for the first `SCOUTPLAN_ADMINS`
  address and a unit with you as admin, from these settings:

  | Where | Name | Example |
  |---|---|---|
  | Variables | `ADMIN_FIRST_NAME`, `ADMIN_LAST_NAME` | your name |
  | Variables | `UNIT_NAME`, `UNIT_LOCATION` | `Troop 2`, `Portland, OR` |
  | Secrets | `ADMIN_PASSWORD` | at least 6 characters |

  On the sign-in page choose "sign in with a password". Re-running `create-admin` resets that
  password. It also lists all of upstream's feature switches at `/flipper`, switched off (see
  `FEATURE_SWITCHES` in `config/selfhost/create_admin.rb`); turn on `deliver_email` there once
  Postmark is verified.

When you move to a real domain: point it at the server, change `APP_HOST`, add Postmark (steps 3
and 5), and run `deploy`. Uploaded files and data carry over.

## Day to day

Run the same workflow with a different command:

| Command | Does |
|---|---|
| `deploy` | Build and roll out whatever is on `selfhost` now |
| `create-admin` | Create or reset the password-login admin (see "Testing without a domain") |
| `app logs --lines 200` | Recent app logs |
| `rollback <version>` | Go back to an earlier image (the version is a commit SHA) |
| `app exec -p -r web "bin/rails runner 'puts User.count'"` | One-off Rails command (`-r web` runs it once, not once per role) |
| `app exec -p -r web "bin/rails locations:geocode"` | Look up coordinates for locations that have none, and print Google's answer for each |
| `accessory reboot db` | Restart Postgres |
| `accessory exec backup --reuse "sh /db-backup.sh"` | Back up the database now |
| `accessory exec backup --reuse "sh /db-restore.sh"` | List database backups |

Feature flags are switched on at `https://<APP_HOST>/flipper` (admins only). Most features start
off. Each switch there carries a one-line description from
`config/initializers/selfhost_flipper_descriptions.rb`; add a line when a merge from upstream
brings a new switch.

`/flipper` (and `/jobs`, `/blazer`) answer **404 Not Found** unless the account you're signed in
with has an email exactly matching one in `SCOUTPLAN_ADMINS` (capital letters count). This is
separate from being a unit admin. If you change your login email in your profile, update
`SCOUTPLAN_ADMINS` to match and run **deploy**, which is how a changed variable reaches the app.

Who besides admins may send messages is set in the app, not here: Unit Settings → Policies.

## Backups

Uploaded files go straight to the files bucket, so they survive losing the server. The database
lives on the server; the `backup` container dumps it to the backups bucket under `db-backups/` an
hour after it starts and every 24 hours after that (`config/selfhost/db-backup.sh`). At worst, a
lost server costs the last day's database changes.

Check it worked: after the first day, `db-backups/` should have a file in the B2 console, or run
`accessory logs backup`. **Do a test restore once** so you know it works before you need it.

**Restoring** (replaces the current database), as three workflow runs:

1. `app stop`
2. `accessory exec backup --reuse "sh /db-restore.sh scoutplan-<time>.dump"` (name from the list command)
3. `app boot`

**If the server is lost** (for example, Oracle reclaims it):

1. Create a new server (step 2). If its IP changed, update `SERVER_IP` and the DNS A record.
2. Run `prepare-oracle`, then `setup`. The site comes up with an empty database.
3. Restore as above. Uploaded files are already in place in B2.

After changing `config/selfhost/*.sh`, run `accessory reboot backup` so the server gets the new
copy.

## Turned off on purpose

Upstream's Honeybadger error reporting, Papertrail log shipping and Scout APM are switched off in
`config/deploy.selfhost.yml` through environment variables; their config files and gems are
untouched. Logs go to the containers' output: run `app logs` (add `--lines 200`, or `-r worker`
for the background jobs). Sentry stays off unless you add a `SENTRY_DSN` secret.

Left unset, as upstream's own `config/deploy.yml` also leaves them:

- **Inbound email (Mailgun):** `config.action_mailbox.ingress = :mailgun` is in `production.rb`,
  but upstream doesn't pass `MAILGUN_INGRESS_SIGNING_KEY`, so mail sent *to* `EMAIL_DOMAIN`
  addresses isn't received. With `EMAIL_DOMAIN` on your own domain, replies to unit mail reach the
  `MAIL_FROM` alias instead (step 5).
- **OpenAI:** used only on that inbound path, behind the `ai_event_parsing` flag, and the code
  discards its answer.

Upstream's `README.md` (below the note pointing here) predates the Kamal setup (Kubernetes, DigitalOcean, SMTP, and Flipper
flags that no longer exist in the code). `config/deploy.yml` is the current reference, and
`config/deploy.selfhost.yml` layers on top of it.
