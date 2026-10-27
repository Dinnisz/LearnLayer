import { defineConfig } from "vitest/config";

// The Postgres repo against a real Postgres wire protocol (PGlite over a local socket),
// with the real migrations. Catches driver issues the in-memory repo can't, such as
// postgres-js refusing a Date bound inside a raw `sql` template.
export default defineConfig({
  test: { include: ["test-pg/**/*.test.ts"], environment: "node", testTimeout: 30000, hookTimeout: 60000 },
});
