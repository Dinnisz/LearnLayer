import { defineWorkersConfig } from "@cloudflare/vitest-pool-workers/config";

export default defineWorkersConfig({
  test: {
    exclude: ["**/node_modules/**", "**/dist/**", "test/social.test.ts", "test-pg/**"],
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
            PADDLE_PRICE_PRO_MONTHLY: "pri_pro_test",
            PAID_MONTHLY_CENTS: "2000",
            // The yearly Plus price stays closed here so the refusal path is still covered.
            PAID_YEARLY_CENTS: "0",
            PAID_USD_YEARLY_CENTS: "0",
            PRO_MONTHLY_CENTS: "5000",
            PRO_YEARLY_CENTS: "48000",
            FREE_DAILY_COST_MICROS: "100000",
            FREE_MONTHLY_COST_MICROS: "4800",
            FREE_DAILY_REQUEST_BACKSTOP: "300",
            PAID_DAILY_COST_MICROS: "1200000",
            PAID_WEEKLY_COST_MICROS: "2500000",
            PAID_MONTHLY_COST_MICROS: "7000000",
            PAID_DAILY_REQUEST_BACKSTOP: "2000",
            PRO_DAILY_COST_MICROS: "2800000",
            PRO_WEEKLY_COST_MICROS: "5600000",
            PRO_MONTHLY_COST_MICROS: "16000000",
            PRO_DAILY_REQUEST_BACKSTOP: "2000",
            SPEND_KILL_MICROS: "150000000",
            SPEND_KILL_SWITCH: "0",
            RATE_USER_PER_MINUTE: "1000",
            RATE_IP_PER_MINUTE: "1000",
            AUTH_PER_HOUR: "100",
            ADMIN_EMAILS: "boss@example.com",
            ALERT_DAILY_COST_MICROS: "3000",
            ALERT_HOURLY_COST_MICROS: "100000",
          },
        },
      },
    },
  },
});
