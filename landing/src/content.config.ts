// The guides: long-form pages written in Markdown, one folder per language (src/content/guides/pt, /en).
import { defineCollection, z } from 'astro:content';
import { glob } from 'astro/loaders';

const guides = defineCollection({
  loader: glob({ pattern: '**/*.md', base: './src/content/guides' }),
  schema: z.object({
    title: z.string(),
    metaTitle: z.string(),
    description: z.string(),
    updated: z.coerce.date(),
    order: z.number(),
    /** The same guide in the other language, by file name. Leave out when there is none. */
    translation: z.string().optional(),
  }),
});

export const collections = { guides };
