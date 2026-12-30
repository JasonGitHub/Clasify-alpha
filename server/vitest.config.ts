import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig(async () => {
  const migrations = await readD1Migrations("migrations");
  return {
    plugins: [cloudflareTest({ wrangler: { configPath: "./wrangler.jsonc" },
    // The tests keep a cap of 25, and the launch page, the launch feed and the "Open myPod" key off, whatever the
    // live values are. A test of the key turns it on itself (OPEN_KEY "1" in its env).
    miniflare: { bindings: { TEST_MIGRATIONS: migrations, CAP: "25", LAUNCH_PAGE: "0", LAUNCH_FEED: "0", OPEN_KEY: "0", OPEN_KEY_SECRET: "test-open-key-secret" } } })],
    test: { setupFiles: ["./test/setup.ts"] },
  };
});
