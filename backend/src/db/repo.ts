import type { Env, Repo } from "../types";
import { sharedMemory } from "./memory";
import { createPostgresRepo } from "./postgres";

export function repoFor(env: Env): Repo {
  if (env.ENVIRONMENT === "production" && env.DB_DRIVER === "memory") {
    throw new Error("DB_DRIVER=memory is refused when ENVIRONMENT=production");
  }
  if (env.DB_DRIVER === "memory" || !env.HYPERDRIVE?.connectionString) {
    return sharedMemory();
  }
  return createPostgresRepo(env.HYPERDRIVE.connectionString);
}

export function resetMemory(): void {
  sharedMemory().reset();
}
