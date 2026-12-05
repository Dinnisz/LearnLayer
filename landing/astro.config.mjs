// @ts-check
import { defineConfig } from 'astro/config';
import { readdir, appendFile } from 'node:fs/promises';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

/** Ends every built script with a comment, so Cloudflare stores it afresh (with its MIME type)
 *  instead of reusing an earlier upload of the same bytes stored with an empty one. */
const stampScripts = {
  name: 'stamp-scripts',
  hooks: {
    'astro:build:done': async ({ dir }) => {
      const root = fileURLToPath(dir);
      const walk = async (folder) => {
        for (const entry of await readdir(folder, { withFileTypes: true })) {
          const path = join(folder, entry.name);
          if (entry.isDirectory()) await walk(path);
          else if (entry.name.endsWith('.js')) await appendFile(path, '\n/* LearnLayer */\n');
        }
      };
      await walk(root);
    },
  },
};

// Static site: pt-PT at `/`, English at `/en/`. No automatic redirect between them.
export default defineConfig({
  site: 'https://getlearnlayer.com',
  output: 'static',
  integrations: [stampScripts],
  trailingSlash: 'ignore',
  build: {
    format: 'directory',
    // Not "_astro": Cloudflare kept the scripts first uploaded there with an empty MIME type,
    // and browsers refuse a module script without one (sign-in and account pages broke).
    assets: '_site',
  },
  i18n: {
    defaultLocale: 'pt',
    locales: ['pt', 'en'],
    routing: {
      prefixDefaultLocale: false,
    },
  },
  devToolbar: {
    enabled: false,
  },
});
