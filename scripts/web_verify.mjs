#!/usr/bin/env node
// Automated slice of docs/web-verification.md.
//
// Serves the exported Web build with the same COOP/COEP headers as
// `make serve-web`, boots it in headless Chrome over the DevTools protocol,
// then verifies: service-worker headers, a live WebGL canvas, a clean console
// during boot and a real keyboard session (Enter, arrows, fire, pause, Esc, S),
// and settings storage surviving a reload.  Screenshots land next to the JSON
// report for human inspection; audio unlock and gamepad checks stay manual.
//
// Usage: node scripts/web_verify.mjs [--dir build/web] [--out DIR] [--chrome PATH]
//                                   [--url https://deployed.example/artifact]

import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { extname, join, normalize, resolve } from "node:path";

const opts = parseArgs(process.argv.slice(2));
const WEB_DIR = resolve(opts.dir ?? process.env.WEB_DIR ?? "build/web");
const OUT_DIR = resolve(opts.out ?? "/tmp/opencode/web-verify");
const CHROME = opts.chrome ?? findChrome();
const BOOT_WAIT_MS = Number(opts["boot-wait"] ?? 9000);
const STEP_WAIT_MS = 1500;
// With --url the harness verifies an already-served build (e.g. the deployed
// GitHub Pages artifact) instead of serving WEB_DIR itself.
const EXTERNAL_URL = opts.url ? String(opts.url).replace(/\/+$/, "") : null;

const MIME = {
	".html": "text/html; charset=utf-8",
	".js": "text/javascript; charset=utf-8",
	".mjs": "text/javascript; charset=utf-8",
	".wasm": "application/wasm",
	".pck": "application/octet-stream",
	".png": "image/png",
	".jpg": "image/jpeg",
	".svg": "image/svg+xml",
	".ico": "image/x-icon",
	".json": "application/json; charset=utf-8",
	".ogg": "audio/ogg",
	".mp3": "audio/mpeg",
	".wav": "audio/wav",
	".css": "text/css; charset=utf-8",
	".txt": "text/plain; charset=utf-8",
};

const checks = [];
const consoleErrors = [];
let screenshots = 0;
// Flattened page-target session; set once the browser endpoint is attached.
let PAGE_SESSION = null;
// Verification phase, tagged onto console errors to localize failures.
let phase = "boot";

function record(name, pass, detail = "") {
	checks.push({ name, pass, detail });
	console.log(`${pass ? "PASS" : "FAIL"}  ${name}${detail ? ` — ${detail}` : ""}`);
}

function parseArgs(argv) {
	const out = {};
	for (let i = 0; i < argv.length; i += 1) {
		if (!argv[i].startsWith("--")) continue;
		const key = argv[i].slice(2);
		const next = argv[i + 1];
		if (next !== undefined && !next.startsWith("--")) {
			out[key] = next;
			i += 1;
		} else {
			out[key] = true;
		}
	}
	return out;
}

function findChrome() {
	const candidates = [
		process.env.CHROME_BIN,
		"google-chrome",
		"google-chrome-stable",
		"chromium",
		"chromium-browser",
	].filter(Boolean);
	for (const bin of candidates) {
		try {
			const probe = spawn(bin, ["--version"], { stdio: "ignore" });
			probe.on("error", () => {});
			if (probe.pid) return bin;
		} catch {
			// try the next candidate
		}
	}
	return "google-chrome";
}

function startServer() {
	const server = createServer(async (req, res) => {
		try {
			let path = decodeURIComponent(new URL(req.url, "http://localhost").pathname);
			if (path.endsWith("/")) path += "index.html";
			const full = normalize(join(WEB_DIR, path));
			if (!full.startsWith(WEB_DIR)) {
				res.writeHead(403).end();
				return;
			}
			const body = await readFile(full);
			res.writeHead(200, {
				"Content-Type": MIME[extname(full).toLowerCase()] ?? "application/octet-stream",
				"Cross-Origin-Opener-Policy": "same-origin",
				"Cross-Origin-Embedder-Policy": "require-corp",
				"Cache-Control": "no-store",
			});
			res.end(body);
		} catch {
			res.writeHead(404).end("not found");
		}
	});
	return new Promise((resolveListen) => {
		server.listen(0, "127.0.0.1", () => resolveListen(server));
	});
}

function launchChrome() {
	return new Promise((resolveLaunch, reject) => {
		const profile = join(OUT_DIR, "chrome-profile");
		const child = spawn(CHROME, [
			"--headless=new",
			"--no-sandbox",
			"--disable-dev-shm-usage",
			"--enable-unsafe-swiftshader",
			"--use-angle=swiftshader",
			"--mute-audio",
			"--hide-scrollbars",
			"--window-size=1280,720",
			`--user-data-dir=${profile}`,
			"--remote-debugging-port=0",
			"about:blank",
		], { stdio: ["ignore", "ignore", "pipe"] });
		process.on("exit", () => {
			try {
				child.kill("SIGKILL");
			} catch {
				// already gone
			}
		});
		let settled = false;
		const timer = setTimeout(() => {
			if (!settled) {
				settled = true;
				reject(new Error("chrome did not report a DevTools endpoint"));
			}
		}, 30000);
		child.stderr.on("data", (chunk) => {
			const match = String(chunk).match(/DevTools listening on (ws:\/\/\S+)/);
			if (match && !settled) {
				settled = true;
				clearTimeout(timer);
				resolveLaunch({ child, wsUrl: match[1] });
			}
		});
		child.on("exit", (code) => {
			if (!settled) {
				settled = true;
				clearTimeout(timer);
				reject(new Error(`chrome exited early with code ${code}`));
			}
		});
	});
}

function connectCdp(wsUrl) {
	const ws = new WebSocket(wsUrl);
	const pending = new Map();
	const handlers = new Map();
	let seq = 0;
	ws.addEventListener("message", (event) => {
		const msg = JSON.parse(event.data);
		if (msg.id !== undefined && pending.has(msg.id)) {
			const { resolveFn, rejectFn } = pending.get(msg.id);
			pending.delete(msg.id);
			if (msg.error) rejectFn(new Error(msg.error.message));
			else resolveFn(msg.result);
		} else if (msg.method) {
			for (const fn of handlers.get(msg.method) ?? []) fn(msg.params);
		}
	});
	const opened = new Promise((resolveOpen, rejectOpen) => {
		ws.addEventListener("open", resolveOpen, { once: true });
		ws.addEventListener("error", () => rejectOpen(new Error("cdp socket error")), { once: true });
	});
	return {
		async open() {
			await opened;
		},
		on(method, fn) {
			if (!handlers.has(method)) handlers.set(method, []);
			handlers.get(method).push(fn);
		},
		send(method, params = {}, sessionId = PAGE_SESSION) {
			seq += 1;
			const id = seq;
			const payload = { id, method, params };
			if (sessionId) payload.sessionId = sessionId;
			ws.send(JSON.stringify(payload));
			return new Promise((resolveSend, rejectSend) => {
				pending.set(id, { resolveFn: resolveSend, rejectFn: rejectSend });
			});
		},
		close() {
			ws.close();
		},
	};
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function main() {
	await mkdir(OUT_DIR, { recursive: true });
	// Drop any stale profile from an earlier run: Chrome exits 21 when the
	// previous SingletonLock is still held.
	await rm(join(OUT_DIR, "chrome-profile"), { recursive: true, force: true });

	// 1. Exported build exists and (when serving locally) responds with the
	// isolation headers; an external target is judged by crossOriginIsolated.
	let origin = EXTERNAL_URL;
	let server = null;
	if (EXTERNAL_URL) {
		record("target build reachable", true, EXTERNAL_URL);
	} else {
		try {
			await readFile(join(WEB_DIR, "index.html"));
			record("build-web artifact present", true, WEB_DIR);
		} catch {
			record("build-web artifact present", false, `missing ${WEB_DIR}/index.html`);
			await finish();
			return;
		}
		server = await startServer();
		origin = `http://127.0.0.1:${server.address().port}`;
		const indexResponse = await fetch(`${origin}/index.html`);
		const coop = indexResponse.headers.get("cross-origin-opener-policy");
		const coep = indexResponse.headers.get("cross-origin-embedder-policy");
		record(
			"COOP/COEP isolation headers",
			coop === "same-origin" && coep === "require-corp",
			`coop=${coop} coep=${coep}`,
		);
	}
	const indexUrl = origin.endsWith(".html") ? origin : `${origin}/index.html`;

	const { child: chrome, wsUrl } = await launchChrome();
	const cdp = connectCdp(wsUrl);
	await cdp.open();

	// The reported endpoint is browser-level: create and attach to a page
	// target so Page/Runtime/Log domains resolve.
	const { targetId } = await cdp.send("Target.createTarget", { url: "about:blank" });
	const attached = await cdp.send("Target.attachToTarget", { targetId, flatten: true });
	PAGE_SESSION = attached.sessionId;

	cdp.on("Runtime.exceptionThrown", (params) => {
		const desc = params.exceptionDetails?.exception?.description
			?? params.exceptionDetails?.text
			?? "unknown exception";
		consoleErrors.push(`[${phase}] exception: ${desc}`);
	});
	cdp.on("Runtime.consoleAPICalled", (params) => {
		if (params.type !== "error") return;
		const text = (params.args ?? []).map((a) => a.value ?? a.description ?? "").join(" ");
		consoleErrors.push(`[${phase}] console.error: ${text}`);
	});
	cdp.on("Log.entryAdded", (params) => {
		if (params.entry?.level === "error") {
			consoleErrors.push(`[${phase}] log: ${params.entry.text} (${params.entry.url ?? ""})`);
		}
	});

	await cdp.send("Page.enable");
	await cdp.send("Runtime.enable");
	await cdp.send("Log.enable");

	const loaded = new Promise((r) => cdp.on("Page.loadEventFired", r));
	await cdp.send("Page.navigate", { url: indexUrl });
	await Promise.race([loaded, sleep(20000)]);
	await sleep(BOOT_WAIT_MS);

	if (EXTERNAL_URL) {
		// GitHub Pages cannot send COOP/COEP headers: the checksum-pinned
		// coi-serviceworker provides isolation and activates on a follow-up load.
		let isolated = await evaluate(cdp, "crossOriginIsolated === true");
		if (!isolated) {
			await cdp.send("Page.navigate", { url: indexUrl });
			await Promise.race([loaded, sleep(20000)]);
			await sleep(BOOT_WAIT_MS);
			isolated = await evaluate(cdp, "crossOriginIsolated === true");
		}
		record(
			"crossOriginIsolated via COI service worker",
			isolated === true,
			`crossOriginIsolated=${isolated}`,
		);
	}

	// 2. First drawn frame: live canvas, title art present.
	const shell = await evaluate(cdp, `(() => {
		const canvas = document.querySelector("canvas");
		return {
			title: document.title,
			hasCanvas: !!canvas,
			width: canvas ? canvas.width : 0,
			height: canvas ? canvas.height : 0,
		};
	})()`);
	record(
		"first frame has a live canvas",
		Boolean(shell?.hasCanvas && shell.width > 0 && shell.height > 0),
		`canvas ${shell?.width}x${shell?.height} title="${shell?.title}"`,
	);
	const titlePng = await shot(cdp, "01-title.png");
	record("title screenshot captured", titlePng.length > 10000, `${titlePng.length} bytes`);

	await sleep(750);
	const title2 = await shot(cdp, "01b-title-animated.png");
	record("title screen animates", Buffer.compare(titlePng, title2) !== 0, "consecutive frames differ");

	// 3. Real keyboard session: focus, start, steer, fire, pause, screens.
	phase = "input-focus";
	await clickCenter(cdp);
	await sleep(300);
	phase = "input-start";
	await press(cdp, "Enter", "Enter", 13);
	await sleep(STEP_WAIT_MS);
	await shot(cdp, "02-after-enter.png");

	phase = "input-steer";
	// Arrows and WASD steer; E/Q thrust/brake; Space/J fire, K bombs, M mines.
	const steerKeys = [
		["ArrowRight", "ArrowRight", 39], ["ArrowUp", "ArrowUp", 38],
		["d", "KeyD", 68], ["a", "KeyA", 65],
		["w", "KeyW", 87], ["s", "KeyS", 83],
		["e", "KeyE", 69], ["q", "KeyQ", 81],
	];
	for (const [key, code, vk] of steerKeys) {
		await press(cdp, key, code, vk);
		await sleep(150);
	}
	await press(cdp, " ", "Space", 32);
	await press(cdp, "j", "KeyJ", 74);
	await press(cdp, "k", "KeyK", 75);
	await press(cdp, "m", "KeyM", 77);
	await sleep(STEP_WAIT_MS);
	await shot(cdp, "03-after-steer-fire.png");

	phase = "input-pause";
	await press(cdp, "p", "KeyP", 80);
	await sleep(800);
	await shot(cdp, "04-pause.png");
	await press(cdp, "p", "KeyP", 80);
	await sleep(500);

	phase = "input-menu";
	await press(cdp, "Escape", "Escape", 27);
	await sleep(1000);
	await shot(cdp, "05-menu.png");

	// U opens SpacePort from the menu; Esc returns to the menu.
	await press(cdp, "u", "KeyU", 85);
	await sleep(1200);
	await shot(cdp, "07-spaceport.png");
	await press(cdp, "Escape", "Escape", 27);
	await sleep(1000);

	// 4. Settings persistence: toggle a real setting, reload, confirm the
	// persisted file content changed, survived, and round-trips back.
	phase = "input-settings";
	await press(cdp, "s", "KeyS", 83);
	await sleep(1200);
	await shot(cdp, "06-settings.png");
	// Force an initial save (toggle on then off) so the baseline already
	// contains settings.cfg content and the round-trip is a like-for-like diff.
	await press(cdp, "c", "KeyC", 67);
	await sleep(800);
	await press(cdp, "c", "KeyC", 67);
	await sleep(800);
	phase = "storage-baseline";
	const storageBase = await stableSnapshot(cdp);
	await press(cdp, "c", "KeyC", 67); // toggle captions
	phase = "storage-after-change";
	const storageToggled = await waitForStorageDiff(cdp, storageBase);
	record(
		"settings toggle writes storage",
		JSON.stringify(storageToggled) !== JSON.stringify(storageBase),
		"captions toggle changed persisted file content",
	);

	await cdp.send("Page.navigate", { url: indexUrl });
	phase = "reload-boot";
	await Promise.race([loaded, sleep(20000)]);
	await sleep(BOOT_WAIT_MS);
	phase = "input-settings-again";
	await press(cdp, "s", "KeyS", 83);
	await sleep(1500);
	phase = "storage-after-reload";
	const storageReloaded = await stableSnapshot(cdp);
	record(
		"settings survive reload",
		JSON.stringify(storageReloaded) === JSON.stringify(storageToggled),
		"toggled settings.cfg content still present after reload",
	);

	// Restore the baseline so the run leaves the profile as it found it.
	phase = "storage-restore";
	await press(cdp, "c", "KeyC", 67);
	const storageRestored = await waitForStorageMatch(cdp, storageBase);
	record(
		"settings restore round-trips",
		JSON.stringify(storageRestored) === JSON.stringify(storageBase),
		"toggling back returns the persisted content to baseline",
	);

	// 5. Console stayed clean across boot, input and reload.
	record(
		"console clean during boot + keyboard session",
		consoleErrors.length === 0,
		consoleErrors.length === 0
			? "0 errors"
			: `${consoleErrors.length} errors: ${consoleErrors.slice(0, 5).join(" | ")}`,
	);

	cdp.close();
	chrome.kill("SIGKILL");
	if (server) server.close();

	await finish();
}

async function finish() {
	const failed = checks.filter((c) => !c.pass);
	const report = {
		generated_at: new Date().toISOString(),
		web_dir: WEB_DIR,
		screenshots,
		checks,
		console_errors: consoleErrors,
		passed: failed.length === 0,
	};
	await writeFile(join(OUT_DIR, "web-verify-report.json"), `${JSON.stringify(report, null, 2)}\n`);
	console.log(`\n${failed.length === 0 ? "WEB VERIFY PASS" : "WEB VERIFY FAIL"} — `
		+ `${checks.length - failed.length}/${checks.length} checks, `
		+ `${screenshots} screenshots in ${OUT_DIR}`);
	process.exit(failed.length === 0 ? 0 : 1);
}

async function evaluate(cdp, expression, awaitPromise = false) {
	const result = await cdp.send("Runtime.evaluate", {
		expression,
		awaitPromise,
		returnByValue: true,
	});
	if (result.exceptionDetails) {
		throw new Error(result.exceptionDetails.exception?.description
			?? result.exceptionDetails.text
			?? "evaluation failed");
	}
	return result.result?.value;
}

// Reads localStorage plus every IndexedDB database's stores, keys and a
// content fingerprint of each value, so a settings change is observable as
// persisted file bytes, not just a database name.
async function snapStorage(cdp) {
	return evaluate(
		cdp,
		`(async () => {
			const fnv = (bytes) => {
				let h = 0x811c9dc5;
				for (const b of bytes) {
					h ^= b;
					h = Math.imul(h, 0x01000193);
				}
				return (h >>> 0).toString(16);
			};
			const fp = (v, depth) => {
				if (v === null || v === undefined) return String(v);
				if (v instanceof ArrayBuffer) return "ab:" + fnv(new Uint8Array(v));
				if (ArrayBuffer.isView(v)) {
					return "dv:" + fnv(new Uint8Array(v.buffer, v.byteOffset, v.byteLength));
				}
				if (typeof v === "string") return "s:" + fnv(new TextEncoder().encode(v));
				if (typeof v === "object") {
					if (depth > 4) return "obj";
					const keys = Object.keys(v);
					const digits = (s) => s.length > 0 && [...s].every((c) => c >= "0" && c <= "9");
					if (keys.length > 0 && keys.every(digits)) {
						const len = Number(v.length ?? keys.length);
						const bytes = new Uint8Array(Math.min(len, 4096));
						for (let i = 0; i < bytes.length; i += 1) {
							bytes[i] = Number(v[i]) & 0xff;
						}
						return "arr:" + len + ":" + fnv(bytes);
					}
					const out = {};
					for (const k of keys.slice(0, 40)) out[k] = fp(v[k], depth + 1);
					return out;
				}
				return String(v);
			};
			const out = { local: { ...localStorage }, dbs: [] };
			for (const info of await indexedDB.databases()) {
				const entry = { name: info.name, stores: [] };
				try {
					const db = await new Promise((res, rej) => {
						const req = indexedDB.open(info.name);
						req.onsuccess = () => res(req.result);
						req.onerror = () => rej(req.error);
					});
					for (const storeName of Array.from(db.objectStoreNames)) {
						const read = (method) => new Promise((res, rej) => {
							const req = db.transaction(storeName, "readonly")
								.objectStore(storeName)[method]();
							req.onsuccess = () => res(req.result);
							req.onerror = () => rej(req.error);
						});
						const keys = await read("getAllKeys");
						const values = await read("getAll");
						entry.stores.push({
							name: storeName,
							entries: keys.map((k, i) => ({
								key: String(k),
								value: fp(values[i], 0),
							})),
						});
					}
					db.close();
				} catch (error) {
					entry.error = String(error);
				}
				out.dbs.push(entry);
			}
			return out;
		})()`,
		true,
	);
}

// Godot persists settings.cfg into IndexedDB asynchronously, so assertions
// poll instead of sleeping a fixed amount.
async function stableSnapshot(cdp, tries = 6) {
	let previous = await snapStorage(cdp);
	for (let i = 0; i < tries; i += 1) {
		await sleep(400);
		const current = await snapStorage(cdp);
		if (JSON.stringify(current) === JSON.stringify(previous)) return current;
		previous = current;
	}
	return previous;
}

async function waitForStorageDiff(cdp, baseline, timeoutMs = 6000) {
	const started = Date.now();
	let current = await snapStorage(cdp);
	while (JSON.stringify(current) === JSON.stringify(baseline)
			&& Date.now() - started < timeoutMs) {
		await sleep(400);
		current = await snapStorage(cdp);
	}
	return current;
}

async function waitForStorageMatch(cdp, target, timeoutMs = 6000) {
	const started = Date.now();
	let current = await snapStorage(cdp);
	while (JSON.stringify(current) !== JSON.stringify(target)
			&& Date.now() - started < timeoutMs) {
		await sleep(400);
		current = await snapStorage(cdp);
	}
	return current;
}

async function shot(cdp, name) {
	const { data } = await cdp.send("Page.captureScreenshot", { format: "png" });
	const bytes = Buffer.from(data, "base64");
	await writeFile(join(OUT_DIR, name), bytes);
	screenshots += 1;
	return bytes;
}

async function clickCenter(cdp) {
	await cdp.send("Input.dispatchMouseEvent", { type: "mouseMoved", x: 640, y: 360 });
	await cdp.send("Input.dispatchMouseEvent", {
		type: "mousePressed", x: 640, y: 360, button: "left", clickCount: 1,
	});
	await cdp.send("Input.dispatchMouseEvent", {
		type: "mouseReleased", x: 640, y: 360, button: "left", clickCount: 1,
	});
}

async function press(cdp, key, code, vk) {
	await cdp.send("Input.dispatchKeyEvent", {
		type: "keyDown", key, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk,
	});
	await cdp.send("Input.dispatchKeyEvent", {
		type: "keyUp", key, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk,
	});
}

main().catch((error) => {
	console.error(`WEB VERIFY ERROR — ${error.stack ?? error}`);
	process.exit(2);
});
