import { createApp } from "./app";
import { Gatekeeper } from "./gate";
import type { Env } from "./types";

const app = createApp();

export { Gatekeeper };

export default {
  fetch(request: Request, env: Env, ctx: ExecutionContext): Response | Promise<Response> {
    return app.fetch(request, env, ctx);
  },
};
