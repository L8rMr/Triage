# triage.alenlvovich.com → triage.fyi

The old address, kept alive so links in receipts, press and old app builds still land. Every page here sends the browser
to the same path on https://triage.fyi, query and #fragment included (the /activate key lives in the fragment).
`404.html` is the same page, so any path works. `.well-known/apple-app-site-association` is a copy of the site's, so
iPhone Universal Links for the old host keep verifying (Apple doesn't follow redirects for that file).

GitHub Pages serves one branch per repo, and `site` already has it, so this branch is served from its own repo
(for example `L8rMr/triage-redirect`, Pages from its main branch, custom domain `triage.alenlvovich.com`).
Or skip this and use a Cloudflare redirect rule; see the PR that added this branch.
