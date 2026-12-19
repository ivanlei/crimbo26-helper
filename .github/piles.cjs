// Optional offline test. Run from the repository root with Playwright installed.
const assert = require('node:assert/strict');
const { chromium } = require('playwright');

async function run(browser, scenario, overrides = {}) {
	const page = await browser.newPage();
	try {
		page.setDefaultTimeout(3000);
		await page.setContent('<div id="acc"><p id="ehlbar"></p></div>');
		await page.evaluate(({ scenario, overrides }) => {
			const prefs = { casts: false, enabled: false, skip: false, daily: 0,
				perpile: 0, fallback: 0, charged: 0, ...overrides };
			window.ehlResPwd = 'fixture';
			window.calls = [];
			const points = [1, 2].map(i => ({ i, t: 'A Pile of Stench Gems',
				xy: i === 2 ? '315, -617' : '1, 0', h: 'pile' + i }));
			window.c26acc = () => ({ poi: { 'Pile of Stench Gems': points } });
			const timeout = window.setTimeout;
			window.setTimeout = (fn, ms) => timeout(fn, ms === 900 ? 10 : ms);
			const room = "<b>A Pile of Stench Gems</b>You find a pile of Hell emeralds. " +
				"You're going to need some stench protection to pick them up.";
			const button = room + '<form><input name="whichchoice" value="1652">' +
				'<input name="option" value="1"><input name="pwd" value="fixture">' +
				'<input type="submit" value="Pick them Up (1)"></form>';
			const blocked = room + '<input type="button" disable="" value="Pick them Up (1)">' +
				'(requires <b>51</b> stench resistance)';
			let boosted = false, current;
			window.fetch = async (url, init) => {
				if (url === '/crimbo26_shop.ash') {
					const fields = Object.fromEntries(init.body);
					if (fields.op === 'load') return Response.json({ ...prefs, state: 'settings' });
					if (fields.op === 'save') {
						for (const key of ['casts', 'enabled', 'skip']) prefs[key] = fields[key] === 'true';
						for (const key of ['daily', 'perpile', 'fallback']) prefs[key] = Number(fields[key]);
						return Response.json({ ...prefs, state: 'settings' });
					}
					calls.push([fields.op, fields.kind, fields.required]);
					boosted = true;
					const state = scenario === 'budget' ? 'blocked' : scenario === 'error' ? 'error' : 'ready';
					return Response.json({ ...prefs, state, level: state === 'ready' ? 55 : 46,
						message: state === 'error' ? 'Purchase unconfirmed' : 'Checked' });
				}
				calls.push(url);
				if (url === 'crimbo26.php?action=leave') return new Response('Left');
				if (url === 'choice.php') {
					if (current === 'pile2' && scenario === 'refusal' && !boosted) return new Response(button);
					if (scenario === 'noTurns') return new Response(button + 'Out of adventures');
					return new Response('You acquire an item: Hell emerald');
				}
				current = url;
				if (scenario === 'other') return new Response('<input name="whichchoice" value="999">');
				if (url === 'pile1' || (boosted && scenario !== 'repeat') ||
						['refusal', 'noTurns', 'normal'].includes(scenario)) return new Response(button);
				return new Response(blocked);
			};
		}, { scenario, overrides });
		await page.addScriptTag({ path: 'relay/crimbo26_mine.js' });
		const ready = () => page.waitForFunction(() => !document.querySelector('#ehlminepilego').disabled);
		await ready();
		if (scenario === 'refusal') {
			await page.check('#ehlshopenabled');
			await page.fill('#ehlshopperpile', '1000');
			await page.fill('#ehlshopdaily', '2000');
			await page.fill('#ehlshopfallback', '51');
			assert(await page.isDisabled('#ehlminepilego'));
			await page.click('#ehlshop button');
			await ready();
		}
		await page.fill('#ehlminepilen', '1');
		await page.click('#ehlminepilego');
		await ready();
		return { calls: await page.evaluate(() => window.calls),
			log: await page.textContent('#ehlminelog') };
	} finally {
		await page.close();
	}
}

async function main() {
	const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH });
	try {
		const leave = 'crimbo26.php?action=leave', pick = 'choice.php';
		const boost = ['boost', 'stench', '51'];
		const paid = { skip: true, enabled: true, daily: 2000, perpile: 500, fallback: 50 };
		assert.deepEqual((await run(browser, 'normal', paid)).calls, ['pile2', pick]);
		assert.deepEqual((await run(browser, 'blocked')).calls, ['pile2', leave]);
		assert.deepEqual((await run(browser, 'blocked', { skip: true })).calls, ['pile2', leave, 'pile1', pick]);
		for (const opts of [paid, { casts: true }]) {
			assert.deepEqual((await run(browser, 'blocked', opts)).calls, ['pile2', leave, boost, 'pile2', pick]);
		}
		const refused = await run(browser, 'refusal');
		assert.deepEqual(refused.calls, ['pile2', pick, leave, ['boost', 'stench', '0'], 'pile2', pick]);
		assert.match(refused.log, /did the 1 turn/);
		assert.deepEqual((await run(browser, 'repeat', paid)).calls,
			['pile2', leave, boost, 'pile2', leave, 'pile1', pick]);
		assert.deepEqual((await run(browser, 'budget', paid)).calls, ['pile2', leave, boost, 'pile1', pick]);
		assert.deepEqual((await run(browser, 'error', paid)).calls, ['pile2', leave, boost]);
		assert.deepEqual((await run(browser, 'noTurns', paid)).calls, ['pile2', pick]);
		assert.deepEqual((await run(browser, 'other', paid)).calls, ['pile2']);
		console.log('PASS pile checks, preferences, single retry, skip and error handling');
	} finally {
		await browser.close();
	}
}
main().catch(err => { console.error(err); process.exitCode = 1; });
