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

- The download button points at `/download`, a placeholder until the file is hosted.
- The site collects nothing: no forms, no cookies, no analytics.
- Fill the bracketed placeholders in the privacy and terms pages (controller, contact email).
