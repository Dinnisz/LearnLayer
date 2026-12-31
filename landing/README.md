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

## Search engines and AI assistants

- `src/seo.ts` holds the list of public pages and the structured data. `/sitemap.xml` and `/llms.txt` are built from it.
- A new public page goes in `publicPages`; a page with nothing to find gets `noindex` on `<Base>`.
- After a deploy, `npm run indexnow` tells Bing (which DuckDuckGo also uses) that the public pages changed.
- Guides (`/guias/`, `/en/guides/`) are Markdown files in `src/content/guides/pt` and `/en`: a new file is a new page, and enters
  the list, the sitemap and `llms.txt` by itself. `updated` is the day its facts were last checked, not the day of a typo fix.
  `group` and `order` place it in the list; `videos` names the clips in the text, for the structured data (`src/seo.ts`).
  Set `translation` on both files when a guide exists in both languages. Every claim about another product links its source.
- `/perguntas/` and `/en/questions/` answer specific questions about the app: Markdown in `src/content/questions`. Plan numbers come from
  `src/pricing.ts` (`{plus}`, `{freeMonth}`) and answers shared with the home page FAQ from `src/i18n` (`{faq.pdfs}`), filled in by
  `src/questions.ts`. Only write what the app does today, and change it when the app changes.
- People and AI assistants get the same pages: no copies made only for bots.
- When the TikTok, Instagram or other official profiles exist, add their addresses to `officialProfiles` in `src/seo.ts`.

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

- Download buttons adapt to the visitor's system (`src/components/DownloadCta.astro`, detection in `src/layouts/Base.astro`; `?os=windows|mac|mobile` forces one for checking). The download links live in one place, `src/downloads.ts`: the Microsoft Store for Windows and the latest GitHub release of `Dinnisz/LearnLayer-releases` for Mac. The API's `DOWNLOAD_URL` is no longer read by the site.
- Sign-in, account, pricing and checkout live on this site and call the same Worker (`/v1`). A signed-in browser gets an HttpOnly session cookie and a readable CSRF cookie. The home page still has no analytics.
- Homepage cards are Free and Paid at €23/month. Yearly says coming soon and has no price. The monthly buy button goes to `/pricing`.
- Fill the bracketed placeholders in the privacy and terms pages (controller, contact email).
