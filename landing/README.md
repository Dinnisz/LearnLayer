# LearnLayer landing page

Static Astro site for LearnLayer. pt-PT lives at `/`, English at `/en/`, with
`/privacidade`, `/termos`, `/en/privacy` and `/en/terms`.

## Run it

Needs Node 20 or later.

```sh
npm install
npm run dev        # http://localhost:4321, live reload
npm run build      # static output in dist/
npm run preview    # serves dist/
```

## What's where

| Path | What |
|---|---|
| `src/i18n/pt.json`, `src/i18n/en.json` | Every visible string, including the legal pages |
| `src/styles/global.css` | Design tokens, type, buttons, captures |
| `src/components/Hero.astro` | Sky photograph, headline, download button, compatibility badges, full-screen capture |
| `src/components/Demo.astro` | The real recording of exam question 14 (desktop and phone cuts) |
| `src/components/Showcase.astro` | Hint, mascot underline, figure reading, formulas panel: real crops |
| `src/components/Anywhere.astro` | Works over Safari and other apps |
| `public/media`, `public/shots` | Real captures only |

## Notes

- Download buttons point at the localized `/download` page. The file itself comes from `DOWNLOAD_URL` on the API; until that is an https URL the page says the build is not published yet.
- Sign-in, account, pricing and checkout live on this site and call the same Worker (`/v1`). A signed-in browser gets an HttpOnly session cookie and a readable CSRF cookie. The home page still has no analytics.
- The homepage price cards keep their editorial copy. Paid buttons go to `/pricing`, which checks out the live €20/month plan.
- Fill the bracketed placeholders in the privacy and terms pages (controller, contact email).
