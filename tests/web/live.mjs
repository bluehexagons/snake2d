// Checks that a live site serves the latest release, then plays it in Chrome.
//
//   node live.mjs pages|itch [--wait SECONDS] [--allow-days DAYS]
//
// --wait keeps retrying while the site is still publishing the release.
// --allow-days passes without checking while the release is newer than that,
// for an upload that waits for approval.
//
// Each release is checked with the script it shipped with, because menus and
// playtest steps change between versions.
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { parseArgs } from 'node:util';

const REPOSITORY = 'bluehexagons/snake2d';
const SITES = {
	pages: 'https://bluehexagons.github.io/snake2d/',
	itch: 'https://bluehexagons.itch.io/a-simple-snake-game',
};
const DAY = 24 * 60 * 60 * 1000;

function readArguments() {
	try {
		const { values, positionals } = parseArgs({
			allowPositionals: true,
			options: { wait: { type: 'string', default: '0' }, 'allow-days': { type: 'string', default: '0' } },
		});
		const numbers = [values.wait, values['allow-days']];
		if (positionals.length === 1 && Object.hasOwn(SITES, positionals[0]) && numbers.every((value) => /^\d+$/.test(value))) {
			return { site: positionals[0], wait: values.wait, allowDays: Number(values['allow-days']) };
		}
	} catch (error) {
		console.error(error.message);
	}
	console.error('Usage: live.mjs pages|itch [--wait SECONDS] [--allow-days DAYS]');
	process.exit(2);
}

async function download(url) {
	const response = await fetch(url, { signal: AbortSignal.timeout(120_000) });
	if (!response.ok) throw new Error(`${url} returned HTTP ${response.status}`);
	return Buffer.from(await response.arrayBuffer());
}

// Takes the check from the release's tag and leaves this checkout alone.
async function installCheck(tag, directory) {
	const check = join(directory, 'check');
	mkdirSync(check);
	for (const name of ['check.mjs', 'package.json', 'package-lock.json']) {
		const source = `https://raw.githubusercontent.com/${REPOSITORY}/refs/tags/${tag}/tests/web/${name}`;
		writeFileSync(join(check, name), await download(source));
	}
	execFileSync('npm', ['ci', '--silent', '--no-audit', '--no-fund'], {
		cwd: check, stdio: 'inherit', shell: process.platform === 'win32',
	});
	return join(check, 'check.mjs');
}

const { site, wait, allowDays } = readArguments();
const directory = mkdtempSync(join(tmpdir(), 'snake-live-'));
try {
	const release = JSON.parse(await download(`https://api.github.com/repos/${REPOSITORY}/releases/latest`));
	const tag = release.tag_name;
	const age = Math.floor((Date.now() - Date.parse(release.published_at)) / DAY);
	if (age < allowDays) {
		console.log(`${tag} is less than ${allowDays} days old and may not have reached ${site} yet. Not checked.`);
	} else {
		const asset = release.assets.find(({ name }) => name === 'snake-web.zip');
		if (!asset) throw new Error(`${tag} has no snake-web.zip`);
		const archive = join(directory, asset.name);
		writeFileSync(archive, await download(asset.browser_download_url));
		const check = await installCheck(tag, directory);
		console.log(`Checking ${SITES[site]} against ${tag}`);
		const evidence = process.env.SNAKE_WEB_EVIDENCE || process.env.BASALTWATER_EVIDENCE_DIR;
		const result = spawnSync(process.execPath, [check, 'live', SITES[site], archive, '--wait', wait], {
			stdio: ['ignore', 'inherit', 'pipe'], encoding: 'utf8',
			env: { ...process.env, ...(evidence && { SNAKE_WEB_EVIDENCE: evidence }) },
		});
		process.stderr.write(result.stderr ?? '');
		if (result.status !== 0) {
			// Browser messages follow the reason, which belongs last here.
			const reason = result.stderr?.match(/^Web check failed: (.*)$/m)?.[1] ?? `the check stopped (${result.error ?? result.signal ?? result.status})`;
			throw new Error(`${tag} on ${site}: ${reason}`);
		}
	}
} catch (error) {
	console.error(`Live check failed: ${error.message}`);
	process.exitCode = 1;
} finally {
	rmSync(directory, { recursive: true, force: true });
}
