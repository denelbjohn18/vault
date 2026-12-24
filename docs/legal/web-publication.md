# Publishing the policy pages

The public addresses are [denelbjohn.in/privacy](https://denelbjohn.in/privacy) and [denelbjohn.in/terms](https://denelbjohn.in/terms). The existing domain redirects to `www.denelbjohn.in`. Hosting uses the existing **denelbjohn** Vercel project and **denelbjohn18/portfolio** repository. No change to domain DNS, Fanpit or support forwarding is needed.

## Source of truth

The app policy text lives in `docs/legal/privacy.md` and `docs/legal/terms.md` in this repository. The portfolio's `scripts/publish-vault-policies.py` generates static HTML from a clean, committed copy of these documents. Each page links its exact source commit. The source digest and commit are recorded in `vault-legal/source.json` in the portfolio. No policy content is fetched at runtime.

The generated pages use local CSS, the approved Vault artwork and locally hosted DM Sans / Plus Jakarta Sans fonts. They do not load the portfolio's JavaScript, music widget, analytics, contact forms or external font services. A separate website notice describes Vercel request handling; do not apply the app's offline/no-tracking statements to every page of the wider portfolio.

## Update and verify

1. Review and commit the policy edits in Vault. Preserve current behavior disclosures; do not publish uncommitted feature claims. Keep the effective date open until the actual first-sharing date is known.
2. In a clean portfolio checkout, run `python3 scripts/publish-vault-policies.py --source /absolute/path/to/vault`. The script requires the policy files to match a committed revision, generates both pages and records their source.
3. Review the rendered content on a phone-width screen, check navigation and provider links, and compare the page text with the Markdown. Commit the generated pages with the script and stylesheet.
4. Push to the portfolio's existing production branch and verify the Vercel deployment is ready. Check both public URLs without signing in, including the domain redirect. Confirm the existing home page and Fanpit still respond. Do not deploy an incomplete sparse checkout with missing existing assets.
5. Rebuild the native app from the matching Vault revision and run the existing disclosure/package checks before distribution. Internal review notes are not public policy pages and must stay out of the app bundle.

Publishing these pages does not make the development drafts effective or certify worldwide compliance. At first sharing, insert the same actual `YYYY-MM-DD` effective date in both documents, complete the outstanding checks, remove draft markers only when appropriate, regenerate the site and rebuild the app. Keep prior versions in Git history. Recheck disclosures whenever the app, mailbox or website changes.
