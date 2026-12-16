# Dhan Diary — website

Static site with four pages:

| File                 | Purpose                                                       |
| -------------------- | ------------------------------------------------------------- |
| `index.html`         | Landing page: what the app does, the two distribution builds. |
| `about.html`         | About Dhan Diary and the principles behind it.                |
| `privacy-policy.html`| Privacy policy (Play Console privacy-policy URL target).      |
| `contact.html`       | Support / bug reporting / privacy requests.                   |
| `assets/styles.css`  | Shared styles (light + dark, reduced-motion aware).           |
| `assets/app.js`      | Theme toggle with `localStorage` persistence.                 |

No build step, no dependencies, no tracking, no external fonts or CDNs.

## Before publishing

1. ✅ Legal placeholders filled in `privacy-policy.html` §16 and `contact.html`:
   - **Developer legal name**: Arabinda Garnayak
   - **Registered address**: Angul, Odisha, 759117, India
   - **Support email**: arabinda.aiworld@gmail.com
2. Confirm the effective date is correct.
3. Confirm the policy still matches the shipped code. Re-check it whenever a
   dependency that touches data is added or removed.

## Local preview

Open `site/index.html` in a browser, or serve the folder:

```powershell
python -m http.server 8080 --directory site
```

Then visit <http://localhost:8080/>.

## Deploying to GitHub Pages

The repo is public. Publish only the `site/` folder so source code is not served:

```powershell
# from a clean branch, put the site at the repo root of the gh-pages branch
git subtree push --prefix site origin gh-pages
```

Or configure Pages to use a dedicated branch/folder in the repository settings.
After deploying, verify the live URL returns HTTP 200 and that
`/privacy-policy.html` loads, then paste that URL into the Play Console
**App content → Privacy policy** field.

Live URL (verified 9 Dec 2026):

- <https://arabinda999.github.io/Money-tracker-app/>
- <https://arabinda999.github.io/Money-tracker-app/privacy-policy.html>
