import { createApp } from "./app";
import { Gatekeeper } from "./gate";
import type { Env } from "./types";

const app = createApp();

export { Gatekeeper };

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/health" || url.pathname.startsWith("/health/") || url.pathname.startsWith("/v1/")) {
      return app.fetch(request, env, ctx);
    }
    if (env.ASSETS) return env.ASSETS.fetch(request);
    return new Response("Not found", { status: 404 });
  },
};
