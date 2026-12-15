import { defineConfig } from 'vitest/config';

const shared = { environment: 'node', testTimeout: 600_000, hookTimeout: 600_000, fileParallelism: false, silent: true };

export default defineConfig({
  test: {
    globalSetup: ['tests/global-setup.ts'],
    // One file at a time across all projects. Set per project it is ignored,
    // and files that share a generated project (book + vault on harness, the
    // rung files + activation on activation) then race on its deployment plan
    // ("unable to read file unexpected end of input").
    fileParallelism: false,
    projects: [
      { test: { ...shared, name: 'activation', include: ['tests/activation/*.test.ts'] } },
      { test: { ...shared, name: 'book', include: ['tests/book/*.test.ts'] } },
      { test: { ...shared, name: 'vault', include: ['tests/vault/*.test.{ts,mjs}'] } },
      { test: { ...shared, name: 'vault-unit', include: ['tests/vault/unit/*.test.ts'] } },
      { test: { ...shared, name: 'rungs', include: ['tests/rungs/*.test.ts'] } },
    ],
  },
});
