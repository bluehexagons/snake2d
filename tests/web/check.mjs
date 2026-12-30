// Plays a short round in Chrome, from a release archive or a live page.
//
//   node check.mjs archive snake-web.zip
//   node check.mjs live URL snake-web.zip [--wait SECONDS]
//
// `live` first confirms that the page serves the files in the archive. --wait
// keeps retrying while a host is still publishing them.
import { execFileSync } from 'node:child_process';
import { createReadStream, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { basename, extname, join, resolve } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { chromium } from 'playwright-core';

const START_TIMEOUT = 60_000;
const STEP_TIMEOUT = 15_000;
const RETRY_SECONDS = 15;
const MIME_TYPES = {
	'.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.wasm': 'application/wasm',
};

function usage() {
	console.error('Usage: check.mjs archive ZIP\n       check.mjs live URL ZIP [--wait SECONDS]');
	process.exit(2);
}

function extract(archive) {
	const directory = mkdtempSync(join(tmpdir(), 'snake-web-'));
	execFileSync('unzip', ['-q', resolve(archive), '-d', directory], { stdio: 'inherit' });
	return directory;
}

async function serve(directory) {
	const server = createServer((request, response) => {
		const name = basename(decodeURIComponent(new URL(request.url, 'http://localhost').pathname)) || 'index.html';
		if (!readdirSync(directory).includes(name)) {
			response.writeHead(404).end();
			return;
		}
		const file = join(directory, name);
		response.writeHead(200, {
			'Content-Type': MIME_TYPES[extname(name)] ?? 'application/octet-stream',
			'Content-Length': statSync(file).size,
		});
		createReadStream(file).pipe(response);
	});
	await new Promise((listening) => server.listen(0, '127.0.0.1', listening));
	return { url: `http://127.0.0.1:${server.address().port}/`, close: () => server.close() };
}

async function download(url) {
	const response = await fetch(url, { cache: 'no-store', signal: AbortSignal.timeout(60_000) });
	if (!response.ok) throw new Error(`${url} returned HTTP ${response.status}`);
	return Buffer.from(await response.arrayBuffer());
}

// itch.io hosts the game on another origin and starts it from a button.
async function findGameUrl(pageUrl) {
	const html = (await download(pageUrl)).toString();
	const embedded = html.match(/https:\/\/[\w.-]+\.itch\.zone\/html\/[^"&?\s]+\/index\.html/);
	return embedded ? embedded[0] : new URL('index.html', pageUrl).href;
}

async function expectSameFiles(pageUrl, directory) {
	const gameUrl = await findGameUrl(pageUrl);
	const bySize = readdirSync(directory).filter((name) => name.startsWith('index.'))
		.sort((a, b) => statSync(join(directory, a)).size - statSync(join(directory, b)).size);
	for (const name of bySize) {
		const released = readFileSync(join(directory, name));
		let live = await download(new URL(name, gameUrl));
		// itch.io appends its own script to the page.
		if (name === 'index.html') live = live.subarray(0, released.length);
		if (!live.equals(released)) throw new Error(`${pageUrl} serves a different ${name} than the release`);
	}
	console.log(`${pageUrl} serves the released files`);
	return gameUrl;
}

async function waitForSameFiles(pageUrl, directory, waitSeconds) {
	const deadline = Date.now() + waitSeconds * 1000;
	for (;;) {
		try {
			return await expectSameFiles(pageUrl, directory);
		} catch (error) {
			if (Date.now() + RETRY_SECONDS * 1000 > deadline) throw error;
			console.log(`${error.message}. Trying again in ${RETRY_SECONDS} seconds.`);
			await sleep(RETRY_SECONDS * 1000);
		}
	}
}

async function play(pageUrl, gameUrl, { allowStartupOnly }) {
	const browser = await chromium.launch({
		...(process.env.CHROME_BIN ? { executablePath: process.env.CHROME_BIN } : { channel: 'chrome' }),
		args: ['--enable-unsafe-swiftshader', '--mute-audio'],
	});
	const page = await browser.newPage({ viewport: { width: 1000, height: 800 } });
	// Ignore anything the host page loads for itself.
	const gameFolder = new URL('.', gameUrl).href;
	const problems = [];
	const log = [];
	page.on('console', (message) => {
		log.push(`${message.type()}: ${message.text()}`);
		if (message.type() === 'error' && message.location().url.startsWith(gameFolder)) problems.push(message.text());
	});
	page.on('pageerror', (error) => {
		log.push(`pageerror: ${error.stack}`);
		if (error.stack?.includes(gameFolder)) problems.push(error.message);
	});
	page.on('response', (response) => {
		if (response.url().startsWith(gameFolder) && response.status() >= 400) problems.push(`${response.url()} returned HTTP ${response.status()}`);
	});
	page.on('requestfailed', (request) => {
		if (request.url().startsWith(gameFolder)) problems.push(`${request.url()} failed: ${request.failure()?.errorText}`);
	});

	// Stops at the first problem the game reports instead of waiting out the time.
	const until = async (condition, timeout, describeFailure) => {
		const deadline = Date.now() + timeout;
		for (;;) {
			if (problems.length > 0) throw new Error('The game reported a problem');
			const result = await condition();
			if (result) return result;
			if (Date.now() > deadline) throw new Error(await describeFailure());
			await sleep(50);
		}
	};
	let game;
	const openGame = async () => {
		await page.goto(pageUrl, { waitUntil: 'domcontentloaded', timeout: START_TIMEOUT });
		if (!pageUrl.startsWith(gameFolder)) await page.locator('.load_iframe_btn').click({ timeout: START_TIMEOUT });
		game = await until(() => page.frames().find((frame) => frame.url().startsWith(gameFolder)),
			START_TIMEOUT, () => 'The page never opened the game');
		// Godot removes its loading overlay once the first scene runs, or explains
		// there why it could not start.
		await until(async () => {
			const notice = await game.evaluate(() => document.getElementById('status-notice')?.innerText);
			if (notice) throw new Error(`The game could not start: ${notice.trim()}`);
			return game.evaluate(() => document.readyState === 'complete' && !document.getElementById('status'));
		}, START_TIMEOUT, () => 'The game never finished loading');
	};
	const currentScreen = () => game.evaluate(() => document.documentElement.dataset.snakeScreen);
	const expectScreen = async (screen, action) => {
		await until(async () => await currentScreen() === screen, STEP_TIMEOUT,
			async () => `${action} should show ${screen}, but the game shows ${await currentScreen() ?? 'nothing'}`);
		console.log(`${action}: ${screen}`);
	};
	const press = async (key, screen, action) => {
		await page.keyboard.press(key, { delay: 60 });
		if (screen) await expectScreen(screen, action);
		else await sleep(150);
	};
	const expectPicture = async (what) => {
		const png = (await game.locator('#canvas').screenshot()).toString('base64');
		const colors = await game.evaluate(async (data) => {
			const image = new Image();
			image.src = `data:image/png;base64,${data}`;
			await image.decode();
			const canvas = new OffscreenCanvas(image.width, image.height);
			const context = canvas.getContext('2d');
			context.drawImage(image, 0, 0);
			return new Set(new Uint32Array(context.getImageData(0, 0, image.width, image.height).data.buffer)).size;
		}, png);
		if (colors < 10) throw new Error(`${what} should be drawn, but the canvas shows ${colors} colors`);
	};
	// Godot mirrors user:// into IndexedDB. This is what survives closing the page.
	const savedSettings = () => game.evaluate(() => new Promise((done, failed) => {
		const opening = indexedDB.open('/userfs');
		opening.onerror = () => failed(opening.error);
		opening.onsuccess = () => {
			const database = opening.result;
			const reading = database.transaction('FILE_DATA').objectStore('FILE_DATA').getAll();
			const keys = database.transaction('FILE_DATA').objectStore('FILE_DATA').getAllKeys();
			keys.onsuccess = () => {
				const index = keys.result.findIndex((key) => key.endsWith('/settings.cfg'));
				database.close();
				done(index < 0 ? '' : new TextDecoder().decode(reading.result[index].contents));
			};
		};
	}));

	try {
		await openGame();
		if (allowStartupOnly && await currentScreen() === undefined) {
			await sleep(1000);
			await expectPicture('The menu');
			console.log('This release predates screen reporting, so only its startup was checked');
			return;
		}
		await expectScreen('MAIN_MENU', 'Starting');
		await expectPicture('The menu');
		await game.locator('#canvas').focus();
		await press('Enter', 'GAMEPLAY', 'Choosing Classic');
		await expectPicture('The board');
		await press('ArrowRight');
		await expectScreen('GAME_OVER', 'Steering into the wall');
		await press('Enter', 'GAMEPLAY', 'Playing again');
		await press('p', 'PAUSED', 'Pausing');
		await press('ArrowDown');
		await press('Enter', 'OPTIONS_MENU', 'Opening Options from the pause menu');
		await press('Escape', 'PAUSED', 'Going back');
		await press('ArrowDown');
		await press('Enter', 'MAIN_MENU', 'Ending the run');
		// Right of Classic is High Scores, between World size and Options.
		await press('ArrowRight');
		await press('ArrowUp');
		await press('Enter');
		await press('ArrowDown');
		await press('Enter');
		await until(async () => (await savedSettings()).includes('world_size="large"'), STEP_TIMEOUT,
			() => 'Choosing a Large world should save the setting');
		await press('ArrowLeft');
		await press('Enter', 'GAMEPLAY', 'Playing in a Large world');
		await expectPicture('The Large board');
		await press('p', 'PAUSED', 'Pausing');
		await press('ArrowDown');
		await press('ArrowDown');
		await press('Enter', 'MAIN_MENU', 'Ending the run');
		await press('ArrowRight');
		await press('ArrowDown');
		await press('Enter', 'OPTIONS_MENU', 'Opening Options');
		await press('Enter');
		await until(async () => (await savedSettings()).includes('muted=true'), STEP_TIMEOUT,
			() => 'Turning sound off should save the setting');
		await openGame();
		await expectScreen('MAIN_MENU', 'Reloading');
		if (!(await savedSettings()).includes('muted=true')) throw new Error('Reloading should keep the saved setting');
		console.log('Reloading keeps the saved setting');
		if (problems.length > 0) throw new Error('The game reported a problem');
	} catch (error) {
		const evidence = process.env.SNAKE_WEB_EVIDENCE;
		if (evidence) {
			mkdirSync(evidence, { recursive: true });
			writeFileSync(join(evidence, 'console.log'), log.join('\n'));
			await page.screenshot({ path: join(evidence, 'failure.png') }).catch(() => {});
		}
		throw new Error([error.message, ...problems].join('\n  '));
	} finally {
		await browser.close();
	}
}

const [mode, ...rest] = process.argv.slice(2);
let server;
let directory;
try {
	if (mode === 'archive' && rest.length === 1) {
		directory = extract(rest[0]);
		server = await serve(directory);
		await play(server.url, server.url, { allowStartupOnly: false });
	} else if (mode === 'live' && (rest.length === 2 || (rest.length === 4 && rest[2] === '--wait' && /^\d+$/.test(rest[3])))) {
		const [pageUrl, archive, , wait = '0'] = rest;
		directory = extract(archive);
		const gameUrl = await waitForSameFiles(pageUrl, directory, Number(wait));
		// The archive passed the full check before release, and these are its files.
		await play(pageUrl, gameUrl, { allowStartupOnly: true });
	} else {
		usage();
	}
	console.log('Web check passed.');
} catch (error) {
	console.error(`Web check failed: ${error.message}`);
	process.exitCode = 1;
} finally {
	server?.close();
	if (directory) rmSync(directory, { recursive: true, force: true });
}
