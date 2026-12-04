import { readdir, readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import postgres from "postgres";

const url = process.env.DATABASE_URL;
if (!url) {
  console.error("Set DATABASE_URL to the Neon connection string, then run again.");
  process.exit(1);
}

const root = dirname(dirname(fileURLToPath(import.meta.url)));
const dir = join(root, "migrations");
const files = (await readdir(dir)).filter((name) => name.endsWith(".sql")).sort();
const sql = postgres(url, { max: 1 });

await sql`create table if not exists schema_migrations (
  name text primary key,
  applied_at timestamptz not null default now()
)`;

for (const name of files) {
  const applied = await sql`select name from schema_migrations where name = ${name}`;
  if (applied.length > 0) {
    console.log(`skip ${name}`);
    continue;
  }
  const text = await readFile(join(dir, name), "utf8");
  await sql.unsafe(text);
  await sql`insert into schema_migrations (name) values (${name})`;
  console.log(`applied ${name}`);
}

await sql.end();
