# Trainer Paperwork Tools

A beginner-friendly Facebook Messenger bot for trainers and assessors in Western Australia's heavy equipment, mining, and FIFO sectors.

The bot can:

- reply to messages sent to the **Trainer Paperwork Tools** Facebook Page;
- provide pre-made Excel templates;
- create a custom sheet from user-defined columns and row count;
- add row formulas, totals, averages, and a basic column chart;
- generate `.xlsx` files with `openpyxl`;
- upload each Excel file directly to Messenger.

## Important limitation

This is a practical prototype. Render's free web service can sleep after inactivity, so the first reply after a quiet period may be delayed. The bot stores the short conversation state in memory. A restart or cold start can therefore reset someone to the main menu. Generated Excel files are created in memory and uploaded directly; they are not stored on Render.

---

## 1. What you need

Create or confirm these accounts:

1. A Facebook account that administers the **Trainer Paperwork Tools** Facebook Page.
2. A Meta for Developers account.
3. A GitHub account.
4. A Render account.

Install locally only if you want to test on your computer:

- Python 3.12
- Git, or GitHub Desktop
- A code editor such as Visual Studio Code

---

## 2. Project files

```text
trainer-paperwork-tools/
├── .github/workflows/tests.yml
├── app.py
├── requirements.txt
├── render.yaml
├── .env.example
├── .gitignore
├── README.md
├── pytest.ini
├── requirements-dev.txt
└── tests/
    └── test_app.py
```

The included `render.yaml` uses Render's native Python runtime, so a Dockerfile is not required.

---

## 3. Create the GitHub repository

### Easiest browser method

1. Sign in to GitHub.
2. Select the **+** menu in the upper-right corner.
3. Select **New repository**.
4. Repository name: `trainer-paperwork-tools`.
5. Description: `Messenger bot that generates Excel paperwork for trainers and assessors`.
6. Choose **Private** while you are setting it up.
7. Create the repository.
8. In the repository, select **Add file > Upload files**.
9. Upload every project file and folder.
10. Commit the files to the `main` branch.

Do not upload a real `.env` file, Page Access Token, App Secret, or Verify Token.

### Command-line method

Run these commands inside the project folder:

```bash
git init
git add .
git commit -m "Initial Trainer Paperwork Tools bot"
git branch -M main
git remote add origin https://github.com/YOUR-GITHUB-NAME/trainer-paperwork-tools.git
git push -u origin main
```

---

## 4. Optional local test

### Windows PowerShell

```powershell
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
Copy-Item .env.example .env
```

### macOS or Linux

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
cp .env.example .env
```

Edit `.env` and add your real Meta values later.

Run the automated checks:

```bash
python -m pytest -q
```

All tests should pass before you deploy.

GitHub Actions also runs the same tests automatically after each push. A green check beside the commit means the hosted test run passed.

Start the app:

```bash
python app.py
```

Open:

```text
http://localhost:5000/health
```

Expected result:

```json
{"app":"Trainer Paperwork Tools","ok":true}
```

Meta cannot call `localhost`. For the real webhook, deploy to Render first.

---

## 5. Deploy to Render

### Method A: use `render.yaml`

1. Sign in to Render.
2. Select **New > Blueprint**.
3. Connect your GitHub account.
4. Select the `trainer-paperwork-tools` repository.
5. Render reads `render.yaml`.
6. When asked for secret values, add:
   - `PAGE_ACCESS_TOKEN`
   - `VERIFY_TOKEN`
   - `META_APP_SECRET`
7. Deploy.

### Method B: create the service manually

1. In Render, select **New > Web Service**.
2. Connect the GitHub repository.
3. Name: `trainer-paperwork-tools`.
4. Language/runtime: **Python 3**.
5. Branch: `main`.
6. Build command:

```text
pip install -r requirements.txt
```

7. Start command:

```text
gunicorn --workers 1 --threads 4 --timeout 120 app:app
```

8. Health check path:

```text
/health
```

9. Choose the **Free** instance.
10. Add the environment variables shown below.
11. Deploy.

Your address will look similar to:

```text
https://trainer-paperwork-tools.onrender.com
```

Check:

```text
https://trainer-paperwork-tools.onrender.com/health
```

### Render environment variables

Add these under the service's **Environment** section:

| Key | Value |
|---|---|
| `PAGE_ACCESS_TOKEN` | Add after Meta creates the Page token |
| `VERIFY_TOKEN` | A long private phrase you invent |
| `META_APP_SECRET` | Meta App Dashboard > App settings > Basic |
| `GRAPH_API_VERSION` | `v25.0` |
| `LOG_LEVEL` | `INFO` |

Example Verify Token:

```text
trainer-paperwork-tools-verify-7f3d9c2b
```

This is not the Page Access Token. You choose it yourself, then type the same value into Meta's webhook setup.

After changing environment variables, redeploy or restart the Render service.

---

## 6. Create the Meta app and connect Messenger

Meta changes labels in the App Dashboard periodically. Look for the equivalent Messenger or business-messaging options if a label differs slightly.

This project was checked against Meta's current documentation on **14 July 2026**. Meta lists **Graph API v25.0** as the latest version. Useful official references are the [Graph API changelog](https://developers.facebook.com/docs/graph-api/changelog/), [v25.0 changes](https://developers.facebook.com/docs/graph-api/changelog/version25.0/), [webhook signature guide](https://developers.facebook.com/docs/graph-api/webhooks/getting-started/), and [Messenger sending guide](https://developers.facebook.com/docs/messenger-platform/send-messages/).

### A. Confirm the Facebook Page

1. Create or open the Facebook Page named **Trainer Paperwork Tools**.
2. Confirm your Facebook account has full Page control or suitable admin access.
3. Send the Page one ordinary test message from another Facebook account later.

### B. Create the Meta app

1. Open Meta for Developers.
2. Select **My Apps > Create App**.
3. Choose a business-oriented app type or the option for managing business integrations.
4. App name: `Trainer Paperwork Tools`.
5. Add your contact email.
6. Link or select the relevant Business Portfolio when requested.
7. Create the app.

### C. Add Messenger

1. In the App Dashboard, add the **Messenger** product or Messenger Platform use case.
2. In Messenger settings, connect the **Trainer Paperwork Tools** Page.
3. Generate a Page Access Token for that Page.
4. Copy the token immediately.
5. In Render, set `PAGE_ACCESS_TOKEN` to this token.

Never put the token in GitHub or inside `app.py`.

### D. Find the App Secret

1. In the Meta App Dashboard, open **App settings > Basic**.
2. Reveal and copy the App Secret.
3. In Render, set `META_APP_SECRET`.
4. Keep it private.

### E. Add the policy URLs

After Render deploys the service, the project provides these public pages:

```text
https://YOUR-RENDER-SERVICE.onrender.com/privacy
https://YOUR-RENDER-SERVICE.onrender.com/data-deletion
```

Use them for the Privacy Policy URL and User Data Deletion instructions URL in the Meta App Dashboard. Review the wording and replace the contact method if your organisation requires a named privacy contact.

### F. Configure the webhook

Use this callback URL:

```text
https://YOUR-RENDER-SERVICE.onrender.com/webhook
```

Use the exact Verify Token you placed in Render.

1. Open Messenger settings or Webhooks in the Meta App Dashboard.
2. Select **Add callback URL**, **Configure webhooks**, or equivalent.
3. Callback URL: your Render `/webhook` URL.
4. Verify Token: your chosen `VERIFY_TOKEN`.
5. Select **Verify and save**.
6. Subscribe at least to:
   - `messages`
   - `messaging_postbacks`
7. Subscribe the **Trainer Paperwork Tools** Page to the app.

If verification fails:

- check that `/webhook` is included;
- check the Verify Token matches exactly;
- open Render logs;
- confirm the Render service is running;
- retry after the free service has woken up.

### G. Development mode testing

While the app is in development mode, testing is normally limited to people who have a role in the app and appropriate access to the Page.

Add test people under the app's roles or business access settings, then have them message the Page.

### H. Public launch and App Review

For use by the general public, the app may need:

- the `pages_messaging` permission with the access level required by the current Meta dashboard;
- App Review;
- business verification;
- a privacy policy URL;
- a data-deletion instruction URL;
- a screencast showing the complete Messenger flow;
- the app switched to Live mode.

In the review demonstration, show:

1. a person opening Messenger;
2. messaging **Trainer Paperwork Tools**;
3. choosing a pre-made template;
4. downloading the Excel attachment;
5. creating a custom sheet;
6. adding a formula, total, or chart;
7. the bot responding only to the user's messages.

Review requirements change. Use the current checklist shown beside `pages_messaging` in your App Dashboard.

---

## 7. Test the bot

From a permitted Facebook account, send the Page:

```text
hello
```

Expected menu:

```text
1. Pre-made Templates
2. Custom Sheet
3. Add Features
```

### Custom sheet example

Bot asks for columns. Send:

```text
Date, Trainee Name, Employee ID, Equipment, Result, Comments
```

Bot asks for rows. Send:

```text
30
```

Bot asks for the filename. Send:

```text
Weekly Training Register
```

### Formula and chart example

Use columns:

```text
Item, Hours, Rate, Cost
```

Use rules:

```text
D=B*C; TOTAL:D; CHART:D
```

The sheet will place a row formula in column D, add a total below the data rows, and add a column chart.

Supported rules:

```text
F=A+B
F=A-B
F=A*B
F=A/B
TOTAL:F
TOTAL:B,F
AVERAGE:B
CHART:F
```

Rules are separated with semicolons.

---

## 8. How the code works

### Webhook verification

Meta sends a GET request to `/webhook`. The app compares Meta's `hub.verify_token` with `VERIFY_TOKEN` and returns the challenge.

### Incoming messages

Meta sends POST requests to `/webhook`. The app handles:

- normal text messages;
- Messenger quick replies;
- postbacks;
- duplicate-message protection;
- webhook signature checking with `X-Hub-Signature-256`.

### Conversation state

The bot stores a small state record by Page-scoped sender ID:

- current step;
- selected columns;
- row count;
- requested feature rules;
- most recent custom layout.

The free prototype uses memory only. A service restart resets the state.

### Excel generation

`openpyxl` creates each workbook in memory. Formatting includes:

- dark professional headers;
- filters;
- freeze panes;
- row striping;
- sensible column widths;
- print setup;
- formulas;
- totals and averages;
- optional column charts.

### Messenger file delivery

The workbook is converted to bytes and uploaded directly through the Messenger Send API. The code first tries a direct file message and includes an Attachment Upload API fallback.

---

## 9. Troubleshooting

### Meta says the webhook cannot be verified

Check:

1. Render `/health` works.
2. The callback ends in `/webhook`.
3. `VERIFY_TOKEN` is identical in Render and Meta.
4. The Render service is awake.
5. Render logs show `Webhook verified by Meta.`

### The Page receives messages but does not reply

Check:

1. The Page is subscribed to the app.
2. `messages` and `messaging_postbacks` are subscribed.
3. `PAGE_ACCESS_TOKEN` belongs to the correct Page.
4. The app tester has access while the app is in development mode.
5. Render logs for a Graph API error.

### Text replies work but Excel attachments fail

Check Render logs. Common causes are:

- Page token expired or was replaced;
- wrong Graph API version;
- missing Messenger permission/access;
- file-message restrictions in the current API setup.

Confirm `GRAPH_API_VERSION=v25.0`, check Meta's current changelog, redeploy, and retest.

### The first reply is slow

A Render free web service can sleep after inactivity. The incoming Meta webhook request wakes it, but that first request may be delayed. This can cause Meta to retry the event. The code ignores duplicate message IDs, but a paid always-on service is more reliable for real customers.

### The bot forgets the current question

The in-memory session was probably reset by a restart or free-service sleep. Send:

```text
MENU
```

For production, move session state to a persistent external database or key-value store.

---

## 10. Recommended free or low-cost architecture

### Best simple prototype

- Meta Messenger Platform
- Flask
- openpyxl
- GitHub
- Render free web service
- direct in-memory Excel generation

This has the fewest moving parts.

### Better production version

Keep the same code, but change two items:

1. Use an always-on paid web service or another host that guarantees fast webhook responses.
2. Store conversation state in a persistent managed database or key-value store.

A practical staged approach:

- Stage 1: Render free + in-memory state for private testing.
- Stage 2: always-on hosting + managed persistence when real trainers start using it.
- Stage 3: add an admin page, reusable organisation templates, audit logs, and optional uploaded-workbook editing.

Do not add a database simply to store generated files. Generate and send them in memory unless there is a defined records-retention requirement.

---

## 11. Privacy and operational notes

- Do not ask users to enter sensitive medical, disciplinary, or identity-document data.
- Avoid storing employee details unless there is a clear business requirement and retention policy.
- Review the included `/privacy` and `/data-deletion` pages before public launch.
- Treat Page Access Tokens and the App Secret as passwords.
- Rotate a token immediately if it appears in GitHub, screenshots, logs, or email.
- Keep workbook sizes bounded. This starter limits custom sheets to 20 columns and 500 rows.
- Formula input is restricted to a small safe grammar; arbitrary Excel formulas are not accepted.

---

## 12. Updating the bot

Edit the code, then commit and push:

```bash
git add .
git commit -m "Improve Trainer Paperwork Tools"
git push
```

Render automatically deploys successful pushes from the connected branch.

Before changing the live bot, test:

1. `MENU`;
2. each template;
3. a custom sheet;
4. formula, total, average, and chart rules;
5. Excel attachment delivery;
6. an invalid row count;
7. an invalid formula rule.
