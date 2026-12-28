const { chromium } = require("playwright"),
  fs = require("fs"),
  assert = require("assert");
fs.mkdirSync("build/site-test", { recursive: true });
(async () => {
  const browser = await chromium.launch();
  try {
    const p = await browser.newPage({
      locale: "ru-RU",
      reducedMotion: "reduce",
    });
    p.setDefaultTimeout(4000);
    const errors = [];
    p.on("pageerror", (e) => errors.push(String(e)));
    p.on("request", (req) => {
      if (!req.url().startsWith("file:")) errors.push(req.url());
    });
    await p.goto("file://" + process.cwd() + "/build/site/index.html");
    for (const [width, height] of [
      [1366, 768],
      [1280, 720],
      [1440, 900],
      [390, 844],
    ]) {
      await p.setViewportSize({ width, height });
      const tabs = await p.locator(".switcher").boundingBox();
      assert(
        tabs.y + tabs.height <= height,
        "Mode switcher below fold at " +
          width +
          "×" +
          height +
          " bottom " +
          (tabs.y + tabs.height),
      );
    }
    await p.click("#fold");
    await p.waitForTimeout(300);
    assert.equal(await p.getAttribute("#notch", "data-page"), "4");
    await p.mouse.move(2, 2);
    await p.hover(".mini");
    await p.waitForSelector("#pause");
    await p.focus("#fold");
    await p.keyboard.press("Enter");
    await p.keyboard.press("Enter");
    assert.equal(await p.evaluate(() => document.activeElement.id), "fold");
    for (const w of [
      320, 375, 390, 420, 665, 700, 768, 820, 860, 1024, 1130, 1280, 1440, 1920,
    ]) {
      await p.setViewportSize({ width: w, height: 850 });
      assert.equal(await p.evaluate(() => document.body.scrollWidth), w);
      if (w === 390 || w === 1280) {
        await p.locator("#widgets").scrollIntoViewIfNeeded();
        await p.screenshot({ path: "build/site-test/widgets" + w + ".png" });
        for (let i = 0; i < 18; i++) {
          const b = p.locator("#list button").nth(i);
          await b.click();
          assert.equal(await b.innerText(), await p.innerText("#detail .row"));
        }
        await p.click("#show");
        await p.click(".mini");
        await p.click("#pause");
        await p.click("#forward");
        assert.equal(await p.innerText(".song strong"), "Blue Hour");
        await p.click("#back");
        for (let i = 1; i <= 3; i++) {
          await p.click('[data-mode="' + i + '"]');
          assert.equal(await p.getAttribute("#notch", "data-page"), i);
        }
        await p.click('[data-mode="0"]');
        await p.click(".version");
        await p.keyboard.press("Escape");
        await p.click("summary");
        assert(await p.locator("details[open]").count());
        await p.click("summary");
      }
    }
    async function download(selector) {
      const [file] = await Promise.all([
        p.waitForEvent("download"),
        p.click(selector),
      ]);
      const name = file.suggestedFilename();
      assert(
        fs
          .readFileSync(await file.path())
          .equals(fs.readFileSync("build/site/" + name)),
      );
      console.log("verified download", name);
    }
    await download(".actions a");
    await p.click(".git");
    await download("#code a.dark");
    await p.keyboard.press("Escape");
    await p.emulateMedia({ reducedMotion: "no-preference" });
    await p.click("#show");
    await p.waitForTimeout(5100);
    assert.equal(await p.getAttribute("#notch", "data-page"), "1");
    await p.click("#next");
    assert.equal(await p.getAttribute("#notch", "data-page"), "2");
    assert.deepEqual(errors, []);
    console.log(
      "offline demo, mobile, desktop, FAQ, dialogs and 18 widget previews OK",
    );
  } finally {
    await browser.close();
  }
})();
