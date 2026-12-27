const { test, expect } = require('@playwright/test');
const axe = require.resolve('axe-core/axe.min.js');

test('run walkthrough follows the config', async ({ page }) => {
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  await page.goto('/hcp-terraform.html');
  const steps = page.locator('#steps');
  const press = name => page.getByRole('button', { name, exact: true }).click();
  await expect(steps).toContainText('A plan-only run can never apply');
  await press('Merge to main');
  await expect(steps).not.toContainText('Waiting for a person');
  await expect(steps).toContainText('service-dev run queued');
  await press('prod');
  await expect(steps).toContainText('Waiting for a person');
  await press('Rename the bucket');
  await expect(steps).toContainText('would be deleted in prod');
  await expect(steps).not.toContainText('Applied');
  await press('staging');
  await expect(steps).toContainText('Applied');
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  await page.addScriptTag({ path: axe });
  for (const theme of ['light', 'dark']) {
    await page.evaluate(t => { document.documentElement.dataset.theme = t; }, theme);
    const violations = await page.evaluate(async () => (await axe.run(document, { runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'] })).violations.map(v => v.id));
    expect(violations).toEqual([]);
  }
  expect(errors).toEqual([]);
});
