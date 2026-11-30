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

- Download buttons adapt to the visitor's system (`src/components/DownloadCta.astro`, detection in `src/layouts/Base.astro`; `?os=windows|mac|mobile` forces one for checking). The installer links live in one place, `src/downloads.ts`: today the latest GitHub release of `Dinnisz/learnlayer-windows`. The API's `DOWNLOAD_URL` is no longer read by the site.
- Sign-in, account, pricing and checkout live on this site and call the same Worker (`/v1`). A signed-in browser gets an HttpOnly session cookie and a readable CSRF cookie. The home page still has no analytics.
- Homepage cards are Free and Paid at €20/month. Yearly says coming soon and has no price. The monthly buy button goes to `/pricing`.
- Fill the bracketed placeholders in the privacy and terms pages (controller, contact email).
