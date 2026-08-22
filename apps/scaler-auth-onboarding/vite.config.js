import { resolve } from "node:path";
import { defineConfig } from "vite";

export default defineConfig({
  build: {
    rollupOptions: {
      input: {
        onboarding: resolve(import.meta.dirname, "index.html"),
        consent: resolve(import.meta.dirname, "oauth/consent/index.html"),
      },
    },
  },
});
