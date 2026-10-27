import { defineWorkersConfig } from "@cloudflare/vitest-pool-workers/config";

// Separate worker: these bindings turn Google and Apple on. The other config
// leaves them empty so the 501 checks still see an unconfigured API.
export default defineWorkersConfig({
  test: {
    include: ["test/social.test.ts"],
    poolOptions: {
      workers: {
        wrangler: { configPath: "./wrangler.toml" },
        miniflare: {
          bindings: {
            ENVIRONMENT: "test",
            DB_DRIVER: "memory",
            AUTH_SECRET: "test-secret-test-secret-test-secret",
            OPENROUTER_API_KEY: "test-openrouter-key",
            RESEND_FROM: "LearnLayer <hello@example.com>",
            PADDLE_WEBHOOK_SECRET: "test-webhook-secret",
            PAID_MONTHLY_CENTS: "2000",
            // The yearly Plus price stays closed here so the refusal path is still covered.
            PAID_YEARLY_CENTS: "",
            FREE_DAILY_REQUESTS: "8",
            FREE_MONTHLY_REQUESTS: "2",
            FREE_MONTHLY_COST_MICROS: "400000",
            PAID_DAILY_REQUESTS: "150",
            PAID_MONTHLY_REQUESTS: "2000",
            PAID_MONTHLY_COST_MICROS: "8000000",
            SPEND_KILL_MICROS: "50000000",
            SPEND_KILL_SWITCH: "0",
            RATE_USER_PER_MINUTE: "1000",
            RATE_IP_PER_MINUTE: "1000",
            AUTH_PER_HOUR: "100",
            SITE_ORIGIN: "https://learnlayer.test",
            GOOGLE_CLIENT_ID: "123-abc.apps.googleusercontent.com",
            GOOGLE_CLIENT_SECRET: "google-test-secret",
            APPLE_SERVICES_ID: "si.learnlayer.web",
            APPLE_BUNDLE_ID: "si.learnlayer.LearnLayer",
            APPLE_TEAM_ID: "WAQNK4TSVG",
            APP_REDIRECT_URI: "learnlayer://auth/callback",
          },
        },
      },
    },
  },
});
