import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig(async () => {
  const migrations = await readD1Migrations("migrations");
  return {
    plugins: [cloudflareTest({ wrangler: { configPath: "./wrangler.jsonc" },
    // The tests keep a cap of 25, the launch page and the launch feed off, whatever the live values are.
    miniflare: { bindings: { TEST_MIGRATIONS: migrations, CAP: "25", LAUNCH_PAGE: "0", LAUNCH_FEED: "0", OPEN_KEY_SECRET: "test-open-key-secret" } } })],
    test: { setupFiles: ["./test/setup.ts"] },
  };
});
