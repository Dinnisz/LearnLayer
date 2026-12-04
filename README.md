# LearnLayer

A study tutor for Portuguese secondary-school exams and first-year university courses, for Windows and macOS.

| Folder | What it is |
|---|---|
| `app/` | The app: Tauri 2 + React + TypeScript, Rust for the native side (`app/src-tauri/`) |
| `backend/` | The shared API: Cloudflare Worker + Postgres (accounts, plans, quotas, Paddle, model proxy, admin) |
| `landing/` | The website (Astro), served by the same Worker |
| `docs/` | Progress, decisions, launch notes, backend notes |
| `fixtures/` | Test files kept in git (test PDFs, the Anywhere probe pages) |

Getting started (in Portuguese): `COMO-COMECAR.txt`. Instructions for agents: `CLAUDE.md` and `AGENTS.md`.

The earlier macOS app in Swift is no longer maintained. Its history is part of this repository's history.
