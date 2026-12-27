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
    /** Where it goes in the list, and its place there. */
    group: z.enum(['exams', 'exercises', 'study', 'compare']),
    order: z.number(),
    /** The same guide in the other language, by file name. Leave out when there is none. */
    translation: z.string().optional(),
    /** The clips in the text, for the structured data (src/guides.ts). */
    videos: z.array(z.enum(['bread', 'balloons'])).default([]),
  }),
});

/** Specific questions about the app: one file per language, "## group" and "### question" (src/questions.ts). */
const questions = defineCollection({
  loader: glob({ pattern: '*.md', base: './src/content/questions' }),
  schema: z.object({
    title: z.string(),
    metaTitle: z.string(),
    description: z.string(),
    updated: z.coerce.date(),
  }),
});

export const collections = { guides, questions };
