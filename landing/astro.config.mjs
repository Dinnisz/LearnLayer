// @ts-check
import { defineConfig } from 'astro/config';

// Static site: pt-PT at `/`, English at `/en/`. No automatic redirect between them.
export default defineConfig({
  site: 'https://learnlayer.app',
  output: 'static',
  trailingSlash: 'ignore',
  build: {
    format: 'directory',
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
