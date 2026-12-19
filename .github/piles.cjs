// Optional offline test. Run from the repository root with Playwright installed.
const assert = require('node:assert/strict');
const { chromium } = require('playwright');

async function run(browser, scenario, overrides = {}, turns = 1) {
	const page = await browser.newPage();
	try {
		page.setDefaultTimeout(3000);
		await page.setContent('<div id="acc"><p id="ehlbar"></p></div>');
		await page.evaluate(({ scenario, overrides }) => {
			const prefs = { casts: false, enabled: false, skip: false, daily: 0,
				perpile: 0, fallback: 0, charged: 0, ...overrides };
			window.ehlResPwd = 'fixture';
			window.calls = [];
			const spooky = scenario.startsWith('spooky');
			const kind = spooky ? 'Spooky' : 'Stench';
			const title = 'Pile of ' + kind + ' Gems';
			const points = Array.from({ length: spooky ? 11 : 2 }, (_, i) => ({
				i, t: 'A ' + title, xy: i ? '1, 0' : spooky ? '325, 598' : '315, -617',
				h: 'pile' + (i ? 1 : 2)
			}));
			window.c26acc = () => ({ poi: { [title]: points } });
			const timeout = window.setTimeout;
			window.setTimeout = (fn, ms) => timeout(fn, ms === 900 ? 10 : ms);
			const room = '<b>A ' + title + '</b>You find a pile of ' +
				(spooky ? 'Hell hematite' : 'Hell emeralds') + ". You're going to need some " +
				kind.toLowerCase() + ' protection to pick them up.';
			const button = room + '<form><input name="whichchoice" value="1652">' +
				'<input name="option" value="1"><input name="pwd" value="fixture">' +
				'<input type="submit" value="Pick them Up (1)"></form>';
			const blocked = room + '<input type="button" disable="" value="Pick them Up (1)">' +
				'(requires <b>51</b> ' + kind.toLowerCase() + ' resistance)';
			let boosted = false, current, quantity = 239, used = 0;
			function gain() { quantity += 102; used++; }
			window.fetch = async (url, init) => {
				if (url === '/crimbo26_shop.ash') {
					const fields = Object.fromEntries(init.body);
					if (fields.op === 'snapshot') {
						if (fields.kind !== kind.toLowerCase()) throw new Error('Wrong gem');
						return Response.json({ state: 'snapshot', quantity, turns: 400 + used,
							adventures: 70 - used, gem: spooky ? 'Hell hematite' : 'Hell emerald' });
					}
					if (fields.op === 'load') return Response.json({ ...prefs, state: 'settings' });
					if (fields.op === 'save') {
						for (const key of ['casts', 'enabled', 'skip']) prefs[key] = fields[key] === 'true';
						for (const key of ['daily', 'perpile', 'fallback']) prefs[key] = Number(fields[key]);
						return Response.json({ ...prefs, state: 'settings' });
					}
					calls.push([fields.op, fields.kind, fields.required]);
					boosted = true;
					const state = scenario === 'budget' ? 'blocked' : scenario === 'error' ? 'error' : 'ready';
					return Response.json({ ...prefs, state, level: state === 'ready' ? (spooky ? 52 : 55) : 46,
						message: state === 'error' ? 'Purchase unconfirmed' : 'Checked' });
				}
				calls.push(url);
				if (url === 'crimbo26.php?action=leave') {
					if (scenario === 'spookyLate' && boosted) gain();
					return new Response('Left');
				}
				if (url === 'choice.php') {
					if (spooky) {
						if (scenario === 'spookyTurnOnly') used++;
						else if (scenario !== 'spookyLate' && scenario !== 'spookyText') gain();
						if (scenario === 'spookyBoth' || scenario === 'spookyText') {
							return new Response(button + 'You acquire <b>Hell hematite</b> (102)');
						}
						return new Response(button);
					}
					if (current === 'pile2' && scenario === 'refusal' && !boosted) return new Response(button);
					if (scenario === 'noTurns') return new Response(button + 'Out of adventures');
					return new Response('You acquire an item: Hell emerald');
				}
				current = url;
				if (scenario === 'spookyAuto' && boosted) gain();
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
		await page.fill('#ehlminepilen', String(turns));
		await page.click('#ehlminepilego');
		await ready();
		return { calls: await page.evaluate(() => window.calls),
			got: await page.textContent('#ehlminegot'), log: await page.textContent('#ehlminelog') };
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
		const spookyPrefs = { enabled: true, perpile: 10000, daily: 100000, fallback: 0 };
		const retry = ['pile2', leave, ['boost', 'spooky', '51'], 'pile2'];
		for (const scenario of ['spookyAuto', 'spookyStale', 'spookyText', 'spookyBoth', 'spookyLate']) {
			const result = await run(browser, scenario, spookyPrefs);
			const extra = scenario === 'spookyAuto' ? [] : scenario === 'spookyLate' ? [pick, leave] : [pick];
			assert.deepEqual(result.calls, retry.concat(extra), scenario);
			assert.equal(result.got, '1 taken: Hell hematite 102', scenario);
			assert.match(result.log, /did the 1 turn/, scenario);
		}
		const full = await run(browser, 'spookyStale', spookyPrefs, 10);
		assert.equal(full.calls.filter(c => c === pick).length, 10);
		assert.equal(full.calls.filter(Array.isArray).length, 1);
		assert.match(full.log, /did the 10 turns/);
		assert.equal(full.got, '10 taken: Hell hematite ' + (1020).toLocaleString());
		const uncertain = await run(browser, 'spookyTurnOnly', paid, 10);
		assert.deepEqual(uncertain.calls, retry.concat(pick));
		assert.match(uncertain.log, /1 of 10.*unconfirmed/);
		assert.equal(uncertain.got, '');
		console.log('PASS repeated forms, auto-pickup, late gains, single accounting and ten-turn limit');
		console.log('PASS pile checks, preferences, single retry, skip and error handling');
	} finally {
		await browser.close();
	}
}
main().catch(err => { console.error(err); process.exitCode = 1; });
