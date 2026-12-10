const { defineConfig } = require('@playwright/test');

// Testes contra o back-end real (Phoenix + PostgreSQL com as seeds), sem API simulada.
module.exports = defineConfig({
  testDir: './tests/e2e',
  testMatch: /integracao\.spec\.js/,
  workers: 1,
  reporter: 'list',
  use: {
    baseURL: 'http://127.0.0.1:4000',
    browserName: 'chromium',
    headless: true,
    trace: 'retain-on-failure',
  },
  webServer: {
    command: 'mix phx.server',
    cwd: 'backend',
    url: 'http://127.0.0.1:4000',
    reuseExistingServer: !process.env.CI,
    timeout: 180_000,
  },
});
