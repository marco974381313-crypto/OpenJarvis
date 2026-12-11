#!/usr/bin/env node
// Dessine l'icône et les miniatures de Moto Ville (images/*.png) en SVG, rendu par Chromium.
// Les motos, leurs couleurs et le plan de la ville viennent de src/shared/GameConfig.json.
//
// Utilisation : node outils/images.js   (Playwright doit être installé)
// Police : Lilita One (licence SIL OFL, images/police/OFL.txt).

const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const GAME = path.resolve(__dirname, "..");
const OUT = path.join(GAME, "images");
const config = JSON.parse(fs.readFileSync(path.join(GAME, "src", "shared", "GameConfig.json"), "utf8"));
const FONT = fs.readFileSync(path.join(OUT, "police", "LilitaOne-Regular.ttf")).toString("base64");
const INK = "#1a1030";

const color = (id) => config.colors.find((c) => c.id === id).rgb;
const mix = (c, d, t) => c.map((v, i) => v + (d[i] - v) * t);
const lighten = (c, t) => mix(c, [255, 255, 255], t);
const darken = (c, t) => mix(c, [0, 0, 0], t);
const rgb = (c) => `rgb(${c.map((v) => Math.round(Math.max(0, Math.min(255, v)))).join(",")})`;
const pts = (list) => list.map(([x, y]) => `${x.toFixed(1)},${y.toFixed(1)}`).join(" ");

function random(seed) {
	let a = seed >>> 0;
	return () => {
		a = (a + 0x6d2b79f5) >>> 0;
		let t = a;
		t = Math.imul(t ^ (t >>> 15), t | 1);
		t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

// --- Moto vue de profil, tournée vers la droite --------------------------------------------
// Repère local : sol à y = 0, roue arrière à x = -105, roue avant à x = 110.
function wheel(x, r, knobby) {
	const y = -r;
	let s = `<circle cx="${x}" cy="${y}" r="${r}" fill="#18181c" stroke="${INK}" stroke-width="6" ${knobby ? `stroke-dasharray="7 5"` : ""}/>`;
	s += `<circle cx="${x}" cy="${y}" r="${r * 0.64}" fill="#c9ccd4" stroke="${INK}" stroke-width="4"/>`;
	s += `<circle cx="${x}" cy="${y}" r="${r * 0.48}" fill="#4a4d56"/>`;
	for (let k = 0; k < 5; k++) {
		const a = (k / 5) * Math.PI * 2;
		s += `<line x1="${x}" y1="${y}" x2="${x + Math.cos(a) * r * 0.5}" y2="${y + Math.sin(a) * r * 0.5}" stroke="#c9ccd4" stroke-width="5"/>`;
	}
	s += `<circle cx="${x}" cy="${y}" r="${r * 0.16}" fill="#e6e8ec" stroke="${INK}" stroke-width="3"/>`;
	return s;
}

function bikeBody(style, paint) {
	const c = rgb(paint);
	const light = rgb(lighten(paint, 0.35));
	const dark = rgb(darken(paint, 0.3));
	const outline = `stroke="${INK}" stroke-width="6" stroke-linejoin="round"`;
	const chrome = "#d6d9e0";
	const r = style === "scooter" ? 40 : style === "trail" ? 56 : 52;
	const front = style === "scooter" ? 95 : 110;
	const rear = style === "scooter" ? -95 : -105;
	let s = "";
	if (style === "scooter") {
		s += `<path d="M ${rear} ${-r} L -20 -62" stroke="#3a3c44" stroke-width="16" stroke-linecap="round"/>`;
		s += `<path d="M ${front} ${-r} L 72 -190" stroke="${chrome}" stroke-width="12" stroke-linecap="round"/>`;
		s += wheel(rear, r, false) + wheel(front, r, false);
		s += `<path d="M -165 -110 Q -170 -168 -110 -170 L -30 -160 Q -10 -120 -30 -80 L -130 -70 Q -165 -75 -165 -110 Z" fill="${c}" ${outline}/>`;
		s += `<path d="M -40 -78 L 60 -70 L 66 -56 L -40 -56 Z" fill="${dark}" ${outline}/>`;
		s += `<path d="M 50 -60 Q 72 -120 84 -200 L 104 -196 Q 104 -120 80 -60 Z" fill="${c}" ${outline}/>`;
		s += `<path d="M -140 -170 Q -90 -192 -40 -170 L -42 -160 L -138 -160 Z" fill="#24242a" ${outline}/>`;
		s += `<path d="M 60 -214 L 112 -206" stroke="#24242a" stroke-width="10" stroke-linecap="round"/>`;
		s += `<ellipse cx="102" cy="-176" rx="10" ry="14" fill="#fff6c8" stroke="${INK}" stroke-width="4"/>`;
		s += `<path d="M -150 -150 Q -100 -160 -60 -150" stroke="${light}" stroke-width="7" fill="none" stroke-linecap="round"/>`;
		return s;
	}
	// Bras oscillant, moteur, échappement, fourche.
	s += `<path d="M ${rear} ${-r} L -15 -88" stroke="#3a3c44" stroke-width="18" stroke-linecap="round"/>`;
	s += `<path d="M -8 -78 Q -60 -66 ${rear - 34} -98" stroke="${chrome}" stroke-width="15" fill="none" stroke-linecap="round"/>`;
	s += `<path d="M ${front} ${-r} L 72 -196" stroke="${chrome}" stroke-width="13" stroke-linecap="round"/>`;
	s += wheel(rear, r, style === "trail") + wheel(front, r, style === "trail");
	s += `<rect x="-44" y="-132" width="92" height="66" rx="12" fill="#34363e" ${outline}/>`;
	for (let k = 0; k < 4; k++) {
		s += `<line x1="${-34 + k * 22}" y1="-124" x2="${-34 + k * 22}" y2="-76" stroke="#5a5d68" stroke-width="5"/>`;
	}
	if (style === "sport" || style === "superbike") {
		// Carénage intégral, bulle, coque arrière relevée.
		s += `<path d="M -60 -150 L 10 -186 L 92 -204 L 128 -168 L 118 -112 L 46 -78 L -32 -88 Z" fill="${c}" ${outline}/>`;
		s += `<path d="M 74 -202 L 104 -232 L 120 -206 L 96 -198 Z" fill="#a9d8f5" ${outline}/>`;
		s += `<path d="M -58 -150 L -168 -188 L -158 -160 L -56 -124 Z" fill="${c}" ${outline}/>`;
		s += `<path d="M -150 -176 L -48 -152 L -50 -140 L -146 -162 Z" fill="#24242a" ${outline}/>`;
		s += `<path d="M 104 -160 L 126 -166 L 122 -150 Z" fill="#fff6c8" ${outline}/>`;
		s += `<path d="M -20 -150 L 90 -176" stroke="${style === "superbike" ? "#ffffff" : light}" stroke-width="9" stroke-linecap="round"/>`;
		if (style === "superbike") {
			s += `<path d="M 60 -122 L 96 -132 L 92 -120 Z" fill="#24242a" ${outline}/>`;
		}
		s += `<path d="M 96 -208 L 70 -214" stroke="#24242a" stroke-width="9" stroke-linecap="round"/>`;
		return s;
	}
	// Motos « nues » : urbaine, roadster et trail.
	const seatY = style === "trail" ? -190 : -168;
	s += `<path d="M 72 -190 L -28 -150 L -18 -96" stroke="#3a3c44" stroke-width="16" fill="none" stroke-linejoin="round" stroke-linecap="round"/>`;
	s += `<path d="M -28 -150 L -150 ${seatY + 12}" stroke="#3a3c44" stroke-width="12" stroke-linecap="round"/>`;
	s += `<path d="M -48 ${seatY + 14} L -78 -80" stroke="#d6a020" stroke-width="10" stroke-linecap="round"/>`;
	s += `<path d="M -20 -172 Q 30 -196 74 -182 L 80 -150 Q 30 -140 -16 -146 Z" fill="${c}" ${outline}/>`;
	s += `<path d="M -150 ${seatY - 6} Q -90 ${seatY - 22} -22 ${seatY + 2} L -24 ${seatY + 14} L -146 ${seatY + 10} Z" fill="#24242a" ${outline}/>`;
	s += `<path d="M -150 ${seatY + 6} L -190 ${seatY - 4} L -178 ${seatY + 16} L -140 ${seatY + 22} Z" fill="${c}" ${outline}/>`;
	s += `<path d="M 4 -170 Q 30 -182 60 -176" stroke="${light}" stroke-width="7" fill="none" stroke-linecap="round"/>`;
	s += `<path d="M 74 -212 L 40 -224" stroke="#24242a" stroke-width="10" stroke-linecap="round"/>`;
	if (style === "trail") {
		s += `<path d="M 70 -118 Q 112 -138 150 -116 L 146 -106 Q 112 -122 74 -106 Z" fill="${c}" ${outline}/>`;
		s += `<rect x="86" y="-206" width="34" height="36" rx="6" fill="#ffffff" ${outline}/>`;
		s += `<text x="103" y="-179" font-family="Lilita" font-size="22" text-anchor="middle" fill="${INK}">7</text>`;
	} else {
		s += `<circle cx="100" cy="-184" r="17" fill="#fff6c8" stroke="${INK}" stroke-width="5"/>`;
		s += `<path d="M 72 -112 Q 110 -128 146 -108" stroke="${c}" stroke-width="10" fill="none" stroke-linecap="round"/>`;
		if (style === "roadster") {
			s += `<path d="M -8 -78 Q -60 -60 ${rear - 30} -82" stroke="${chrome}" stroke-width="12" fill="none" stroke-linecap="round"/>`;
		}
	}
	return s;
}

function limb(points, width, fill) {
	const d = pts(points);
	return `<polyline points="${d}" fill="none" stroke="${INK}" stroke-width="${width + 10}" stroke-linecap="round" stroke-linejoin="round"/>
		<polyline points="${d}" fill="none" stroke="${fill}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`;
}

function rider(paint) {
	const jacket = "#30364f";
	let s = limb([[-78, -178], [4, -150], [-26, -100]], 28, "#25304a");
	s += `<path d="M -40 -106 L -6 -100 L -8 -88 L -44 -90 Z" fill="#18181c" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>`;
	s += limb([[-80, -184], [2, -246]], 50, jacket);
	s += `<path d="M -62 -196 L 0 -244" stroke="${rgb(paint)}" stroke-width="9" stroke-linecap="round"/>`;
	s += limb([[4, -240], [42, -212], [74, -210]], 22, jacket);
	s += `<circle cx="76" cy="-210" r="13" fill="#18181c" stroke="${INK}" stroke-width="5"/>`;
	s += `<circle cx="32" cy="-272" r="34" fill="#ffffff" stroke="${INK}" stroke-width="6"/>`;
	s += `<path d="M 2 -282 Q 30 -312 60 -282" stroke="${rgb(paint)}" stroke-width="12" fill="none" stroke-linecap="round"/>`;
	s += `<path d="M 36 -276 L 66 -276 Q 66 -254 52 -250 L 38 -254 Z" fill="#1d2a44" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>`;
	s += `<path d="M 46 -270 L 58 -270" stroke="#8fd3ff" stroke-width="4" stroke-linecap="round"/>`;
	return s;
}

// x, y : point de contact de la roue arrière. wheelie : angle de la roue arrière en degrés.
function motorbike(x, y, scale, style, paint, wheelie = 0, withRider = false) {
	const rear = style === "scooter" ? -95 : -105;
	const body = bikeBody(style, paint) + (withRider ? rider(paint) : "");
	return `<g transform="translate(${x} ${y}) rotate(${-wheelie}) scale(${scale}) translate(${-rear} 0)" filter="url(#shadow)">${body}</g>`;
}

// --- Décor ---------------------------------------------------------------------------------------
function skyline(y, height, width, seed, colorA, colorB, windows) {
	const rnd = random(seed);
	let s = "";
	let x = -20;
	while (x < width + 20) {
		const w = 50 + rnd() * 90;
		const h = height * (0.35 + rnd() * 0.65);
		const shade = rgb(mix(colorA, colorB, rnd()));
		s += `<rect x="${x}" y="${y - h}" width="${w}" height="${h + 4}" fill="${shade}"/>`;
		if (rnd() < 0.3) {
			s += `<rect x="${x + w * 0.4}" y="${y - h - 30}" width="4" height="30" fill="${shade}"/>`;
		}
		if (windows) {
			for (let wy = y - h + 14; wy < y - 16; wy += 22) {
				for (let wx = x + 10; wx < x + w - 14; wx += 18) {
					if (rnd() < 0.42) {
						s += `<rect x="${wx}" y="${wy}" width="9" height="12" fill="#ffd98a" opacity="${0.55 + rnd() * 0.45}"/>`;
					}
				}
			}
		}
		x += w + 4;
	}
	return s;
}

function speedLines(x, y, n, length, seed, opacity = 0.7) {
	const rnd = random(seed);
	let s = `<g opacity="${opacity}" stroke="#ffffff" stroke-linecap="round">`;
	for (let k = 0; k < n; k++) {
		const ly = y + (rnd() - 0.5) * 260;
		const lx = x - rnd() * 160;
		const l = length * (0.5 + rnd() * 0.7);
		s += `<line x1="${lx - l}" y1="${ly}" x2="${lx}" y2="${ly}" stroke-width="${4 + rnd() * 6}"/>`;
	}
	return s + `</g>`;
}

function sparkle(x, y, r, fill = "#fff") {
	const k = r * 0.22;
	return `<path d="M ${x} ${y - r} Q ${x + k} ${y - k} ${x + r} ${y} Q ${x + k} ${y + k} ${x} ${y + r} Q ${x - k} ${y + k} ${x - r} ${y} Q ${x - k} ${y - k} ${x} ${y - r} Z" fill="${fill}"/>`;
}

function title(x, y, size, text, opts = {}) {
	const anchor = opts.anchor ?? "start";
	const fill = opts.fill ?? "url(#gold)";
	const stroke = size * (opts.strokeRatio ?? 0.16);
	const common = `x="${x}" font-family="Lilita" font-size="${size}" text-anchor="${anchor}" stroke-linejoin="round" letter-spacing="${opts.spacing ?? 1}"`;
	const rotate = opts.rotate ? ` transform="rotate(${opts.rotate} ${x} ${y})"` : "";
	return `<g${rotate}>
		<text ${common} y="${y + size * 0.09}" fill="${INK}" stroke="${INK}" stroke-width="${stroke}">${text}</text>
		<text ${common} y="${y}" fill="${fill}" stroke="${INK}" stroke-width="${stroke}" paint-order="stroke">${text}</text>
	</g>`;
}

function pill(x, y, w, h, fill, content) {
	return `<g>
		<rect x="${x}" y="${y + h * 0.08}" width="${w}" height="${h}" rx="${h / 2}" fill="${INK}"/>
		<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${h / 2}" fill="${fill}" stroke="${INK}" stroke-width="${h * 0.08}"/>
		${content}
	</g>`;
}

function road(y, width, height) {
	let s = `<rect x="0" y="${y}" width="${width}" height="${height}" fill="#3b3b42"/>`;
	s += `<rect x="0" y="${y}" width="${width}" height="14" fill="#b9b6ae"/>`;
	for (let x = 20; x < width; x += 180) {
		s += `<rect x="${x}" y="${y + height * 0.55}" width="100" height="12" rx="4" fill="#f2f2f2"/>`;
	}
	return s;
}

function defs() {
	return `<defs>
		<style>@font-face { font-family: "Lilita"; src: url(data:font/ttf;base64,${FONT}); }</style>
		<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1">
			<stop offset="0" stop-color="#fff3a0"/><stop offset=".5" stop-color="#ffd23f"/><stop offset="1" stop-color="#ff9a1f"/>
		</linearGradient>
		<linearGradient id="white" x1="0" y1="0" x2="0" y2="1">
			<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#d8e4ff"/>
		</linearGradient>
		<linearGradient id="cyan" x1="0" y1="0" x2="0" y2="1">
			<stop offset="0" stop-color="#d6fbff"/><stop offset="1" stop-color="#3cc8ff"/>
		</linearGradient>
		<linearGradient id="sunset" x1="0" y1="0" x2="0" y2="1">
			<stop offset="0" stop-color="#2a1458"/><stop offset=".45" stop-color="#c2397a"/><stop offset=".75" stop-color="#ff8a3d"/><stop offset="1" stop-color="#ffd27a"/>
		</linearGradient>
		<radialGradient id="sun" cx=".5" cy=".5" r=".5">
			<stop offset="0" stop-color="#fff6c0"/><stop offset=".6" stop-color="#ffcf6a"/><stop offset="1" stop-color="#ff9a4a" stop-opacity="0"/>
		</radialGradient>
		<filter id="shadow" x="-30%" y="-30%" width="160%" height="160%">
			<feDropShadow dx="0" dy="10" stdDeviation="8" flood-color="#000" flood-opacity=".45"/>
		</filter>
		<filter id="bigglow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="40"/></filter>
	</defs>`;
}

function svg(width, height, body) {
	return `<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;background:#000}</style></head>
	<body><svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">${defs()}${body}</svg></body></html>`;
}

// Ville au coucher du soleil, avec une route au premier plan.
function sunsetCity(width, height, groundY, sunX, sunY, sunR) {
	let s = `<rect width="${width}" height="${height}" fill="url(#sunset)"/>`;
	s += `<circle cx="${sunX}" cy="${sunY}" r="${sunR}" fill="url(#sun)"/>`;
	s += skyline(groundY - 40, height * 0.55, width, 7, [120, 60, 130], [90, 40, 110], false);
	s += skyline(groundY, height * 0.42, width, 11, [45, 25, 75], [30, 18, 55], true);
	s += road(groundY, width, height - groundY);
	return s;
}

// --- Icône 512 x 512 -------------------------------------------------------------------------------
function icon() {
	let s = sunsetCity(512, 512, 392, 360, 250, 150);
	s += speedLines(110, 330, 9, 130, 3, 0.6);
	s += motorbike(180, 466, 0.84, "superbike", color("Orange"), 12, true);
	s += title(256, 88, 84, "MOTO", { anchor: "middle" });
	s += title(256, 150, 52, "VILLE", { anchor: "middle", fill: "url(#cyan)" });
	s += sparkle(470, 70, 16);
	s += sparkle(40, 60, 12, "#ffe7a0");
	return svg(512, 512, s);
}

// --- Miniature 1 : roue arrière devant la ville ------------------------------------------------------
function thumbCity() {
	let s = sunsetCity(1920, 1080, 820, 1450, 520, 330);
	s += speedLines(620, 640, 16, 360, 5, 0.65);
	s += motorbike(300, 980, 1.95, "sport", color("Rouge"), 14, true);
	s += title(1880, 190, 190, "MOTO VILLE", { anchor: "end" });
	s += pill(1050, 250, 820, 92, "#2b2f45",
		`<text x="1460" y="312" font-family="Lilita" font-size="54" text-anchor="middle" fill="#ffffff">LIVRAISONS · COURSES · SAUTS</text>`);
	s += title(1180, 480, 110, "+583 €", { fill: "url(#gold)", rotate: -6 });
	s += title(1500, 610, 80, "+120 €", { fill: "url(#gold)", rotate: 5 });
	s += sparkle(1110, 420, 26);
	s += sparkle(1720, 540, 20, "#ffe7a0");
	return svg(1920, 1080, s);
}

// --- Miniature 2 : les 6 motos -------------------------------------------------------------------------
function thumbBikes() {
	let s = `<rect width="1920" height="1080" fill="#20203a"/>`;
	s += `<circle cx="960" cy="560" r="520" fill="#4a3aa0" opacity=".55" filter="url(#bigglow)"/>`;
	s += title(960, 150, 130, "6 MOTOS À DÉBLOQUER", { anchor: "middle" });
	const paints = ["Bleu", "Vert", "Orange", "Noir", "Rouge", "Jaune"];
	config.bikes.forEach((bike, k) => {
		const col = k % 3;
		const row = Math.floor(k / 3);
		const cx = 340 + col * 620;
		const base = 520 + row * 420;
		s += `<ellipse cx="${cx}" cy="${base + 6}" rx="230" ry="26" fill="#000" opacity=".35"/>`;
		s += motorbike(cx - 165, base, 1.0, bike.style, color(paints[k]), 0);
		const price = bike.price > 0 ? `${bike.price.toLocaleString("fr-FR").replace(/ | /g, " ")} €` : "OFFERTE";
		s += pill(cx - 220, base + 40, 440, 74, bike.price > 0 ? "#2f3350" : "#2e8b4a",
			`<text x="${cx}" y="${base + 90}" font-family="Lilita" font-size="40" text-anchor="middle" fill="#ffffff">${bike.name.toUpperCase()} · ${price}</text>`);
		s += title(cx + 150, base - 250, 46, `${bike.speed} km/h`, { anchor: "middle", fill: "url(#cyan)", strokeRatio: 0.2 });
	});
	return svg(1920, 1080, s);
}

// --- Miniature 3 : plan de la ville, livraison et course --------------------------------------------
function thumbMap() {
	const N = config.city.blocks;
	const block = config.city.block;
	const roadW = config.city.road;
	const pitch = block + roadW;
	const size = N * pitch + roadW; // 1640 studs
	const k = 800 / size; // échelle du plan
	const ox = 1060, oy = 120;
	const sx = (studs) => ox + studs * k;
	const sy = (studs) => oy + studs * k;
	const inter = (i, j) => [sx(roadW / 2 + i * pitch), sy(roadW / 2 + j * pitch)];
	const specials = {};
	const sp = config.specials;
	specials[sp.plaza.join()] = "#f0d9a0";
	specials[sp.garage.join()] = "#f07d23";
	specials[sp.stunts.join()] = "#d84040";
	specials[sp.station.join()] = "#2e9650";
	sp.parks.forEach((p) => (specials[p.join()] = "#5aa846"));
	const shops = new Set(config.shops.map((x) => x.block.join()));

	let s = `<rect width="1920" height="1080" fill="#1d2440"/>`;
	s += `<rect x="${ox - 30}" y="${oy - 30}" width="${size * k + 60}" height="${size * k + 130}" rx="30" fill="#5d9a4a"/>`;
	s += `<rect x="${ox - 30}" y="${oy + size * k + 30}" width="${size * k + 60}" height="70" fill="#3c8cc8"/>`;
	s += `<rect x="${ox}" y="${oy}" width="${size * k}" height="${size * k}" fill="#46464e"/>`;
	for (let bx = 0; bx < N; bx++) {
		for (let bz = 0; bz < N; bz++) {
			const ring = Math.max(Math.abs(bx - (N - 1) / 2), Math.abs(bz - (N - 1) / 2));
			let fill = ring <= 1.5 ? "#9aa8c0" : bz === N - 1 ? "#ece2cc" : ring <= 2.5 ? "#cdbb9e" : "#a6c98a";
			if (specials[[bx, bz].join()]) fill = specials[[bx, bz].join()];
			if (shops.has([bx, bz].join())) fill = "#ffd15a";
			const x = sx(roadW + bx * pitch);
			const y = sy(roadW + bz * pitch);
			s += `<rect x="${x}" y="${y}" width="${block * k}" height="${block * k}" rx="6" fill="${fill}"/>`;
		}
	}
	// Course : le Tour du centre, en bleu clair, avec ses points.
	const race = config.races.find((r) => r.id === "Centre");
	const racePts = race.points.map(([i, j]) => inter(i, j));
	s += `<polyline points="${pts(racePts)}" fill="none" stroke="${INK}" stroke-width="22" stroke-linejoin="round"/>`;
	s += `<polyline points="${pts(racePts)}" fill="none" stroke="#3cc8ff" stroke-width="12" stroke-linejoin="round"/>`;
	racePts.slice(0, -1).forEach(([x, y]) => {
		s += `<circle cx="${x}" cy="${y}" r="11" fill="#ffffff" stroke="${INK}" stroke-width="5"/>`;
	});
	// Livraison : de la pizzeria à une adresse, en pointillés jaunes.
	const pizzeria = config.shops.find((x) => x.id === "Pizzeria").block;
	const from = [sx(roadW + pizzeria[0] * pitch + block / 2), sy(roadW + pizzeria[1] * pitch + block)];
	const west = inter(pizzeria[0], pizzeria[1] + 1);
	const south = inter(pizzeria[0], 7);
	const to = [(inter(3, 7)[0] + inter(4, 7)[0]) / 2, south[1]];
	const delivery = [from, west, south, to];
	s += `<polyline points="${pts(delivery)}" fill="none" stroke="${INK}" stroke-width="18" stroke-linejoin="round"/>`;
	s += `<polyline points="${pts(delivery)}" fill="none" stroke="#ffd23f" stroke-width="9" stroke-dasharray="22 14" stroke-linejoin="round"/>`;
	const pin = ([x, y], fill, label) => `<g filter="url(#shadow)">
		<path d="M ${x} ${y} C ${x - 36} ${y - 50} ${x - 36} ${y - 92} ${x} ${y - 92} C ${x + 36} ${y - 92} ${x + 36} ${y - 50} ${x} ${y} Z" fill="${fill}" stroke="${INK}" stroke-width="6"/>
		<text x="${x}" y="${y - 52}" font-family="Lilita" font-size="34" text-anchor="middle" fill="${INK}">${label}</text>
	</g>`;
	s += pin(from, "#ffd23f", "P");
	s += pin(to, "#ff6b6b", "★");

	s += title(60, 200, 120, "LIVRAISONS", { fill: "url(#gold)" });
	s += title(60, 330, 120, "& COURSES", { fill: "url(#cyan)" });
	s += pill(60, 400, 780, 86, "#2f3350",
		`<text x="450" y="458" font-family="Lilita" font-size="46" text-anchor="middle" fill="#ffffff">24 RUE PASTEUR  ·  LIVRÉ EN 0:28</text>`);
	s += pill(60, 520, 780, 86, "#2f3350",
		`<text x="450" y="578" font-family="Lilita" font-size="46" text-anchor="middle" fill="#ffffff">TOUR DU CENTRE  ·  OR EN 0:36</text>`);
	// Médaille d'or.
	s += `<g filter="url(#shadow)">
		<path d="M 270 680 L 330 800 L 380 770 L 330 680 Z" fill="#3c6fe0" stroke="${INK}" stroke-width="6"/>
		<path d="M 470 680 L 410 800 L 360 770 L 410 680 Z" fill="#e04848" stroke="${INK}" stroke-width="6"/>
		<circle cx="370" cy="850" r="110" fill="url(#gold)" stroke="${INK}" stroke-width="10"/>
		<circle cx="370" cy="850" r="78" fill="none" stroke="#e09a20" stroke-width="8"/>
		<text x="370" y="885" font-family="Lilita" font-size="96" text-anchor="middle" fill="#a8620a">1</text>
	</g>`;
	s += sparkle(520, 760, 26);
	s += sparkle(200, 950, 18, "#ffe7a0");
	return svg(1920, 1080, s);
}

// --- Icônes des passes 512 x 512 ------------------------------------------------------------------
function coin(x, y, r) {
	return `<g filter="url(#shadow)">
		<circle cx="${x}" cy="${y}" r="${r}" fill="url(#gold)" stroke="${INK}" stroke-width="${r * 0.12}"/>
		<circle cx="${x}" cy="${y}" r="${r * 0.72}" fill="none" stroke="#e09a20" stroke-width="${r * 0.08}"/>
		<text x="${x}" y="${y + r * 0.36}" font-family="Lilita" font-size="${r * 1.05}" text-anchor="middle" fill="#a8620a">€</text>
	</g>`;
}

function passMoney() {
	let s = `<rect width="512" height="512" fill="#1f6b3a"/>`;
	s += `<circle cx="256" cy="250" r="230" fill="#4fd27a" opacity=".55" filter="url(#bigglow)"/>`;
	for (let k = 0; k < 12; k++) {
		const a = (k / 12) * Math.PI * 2;
		s += `<path d="M 256 250 L ${256 + Math.cos(a - 0.12) * 420} ${250 + Math.sin(a - 0.12) * 420} L ${256 + Math.cos(a + 0.12) * 420} ${250 + Math.sin(a + 0.12) * 420} Z" fill="#ffffff" opacity=".07"/>`;
	}
	s += coin(120, 390, 70) + coin(392, 392, 70) + coin(256, 420, 58);
	s += title(256, 290, 230, "×2", { anchor: "middle" });
	s += title(256, 96, 78, "ARGENT", { anchor: "middle", fill: "url(#white)" });
	s += sparkle(440, 150, 24) + sparkle(70, 170, 18, "#ffe7a0");
	return svg(512, 512, s);
}

function passVip() {
	let s = `<rect width="512" height="512" fill="#24123f"/>`;
	s += `<circle cx="256" cy="230" r="240" fill="#8a4dff" opacity=".55" filter="url(#bigglow)"/>`;
	// Couronne.
	s += `<g filter="url(#shadow)">
		<path d="M 116 250 L 96 120 L 186 190 L 256 92 L 326 190 L 416 120 L 396 250 Z" fill="url(#gold)" stroke="${INK}" stroke-width="14" stroke-linejoin="round"/>
		<rect x="112" y="238" width="288" height="44" rx="12" fill="url(#gold)" stroke="${INK}" stroke-width="14"/>
		<circle cx="96" cy="120" r="18" fill="#ff5a7a" stroke="${INK}" stroke-width="8"/>
		<circle cx="256" cy="92" r="20" fill="#5ad0ff" stroke="${INK}" stroke-width="8"/>
		<circle cx="416" cy="120" r="18" fill="#7dff8a" stroke="${INK}" stroke-width="8"/>
	</g>`;
	s += title(256, 440, 170, "VIP", { anchor: "middle" });
	s += sparkle(450, 300, 24) + sparkle(60, 320, 20, "#ffe7a0") + sparkle(420, 60, 14);
	return svg(512, 512, s);
}

async function main() {
	const jobs = [
		["icone.png", 512, 512, icon()],
		["miniature-1-ville.png", 1920, 1080, thumbCity()],
		["miniature-2-motos.png", 1920, 1080, thumbBikes()],
		["miniature-3-missions.png", 1920, 1080, thumbMap()],
		["pass-argent-x2.png", 512, 512, passMoney()],
		["pass-vip.png", 512, 512, passVip()],
	];
	const browser = await chromium.launch();
	try {
		for (const [name, width, height, html] of jobs) {
			const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
			await page.setContent(html);
			await page.evaluate(() => document.fonts.ready);
			await page.locator("svg").screenshot({ path: path.join(OUT, name) });
			await page.close();
			console.log(`images/${name} (${width} x ${height})`);
		}
	} finally {
		await browser.close();
	}
}

main().catch((error) => {
	console.error(error);
	process.exit(1);
});
