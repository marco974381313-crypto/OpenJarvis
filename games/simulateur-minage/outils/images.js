#!/usr/bin/env node
// Dessine l'icône et les miniatures du jeu (images/*.png) en SVG, rendu par Chromium.
// Les couleurs des rochers et des pioches viennent de src/shared/GameConfig.json.
//
// Utilisation : node outils/images.js   (Playwright doit être installé)
// Police : Lilita One (licence SIL OFL, images/police/OFL.txt).

const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const GAME = path.resolve(__dirname, "..");
const OUT = path.join(GAME, "images");
const config = JSON.parse(
	fs.readFileSync(path.join(GAME, "src", "shared", "GameConfig.json"), "utf8"),
);
const FONT = fs
	.readFileSync(path.join(OUT, "police", "LilitaOne-Regular.ttf"))
	.toString("base64");
const INK = "#1d1030"; // contour de tous les dessins

const rock = (id) => config.rocks.find((r) => r.id === id);
const pick = (id) => config.pickaxes.find((p) => p.id === id);

// --- Couleurs ---------------------------------------------------------------
const mix = (c, d, t) => c.map((v, i) => v + (d[i] - v) * t);
const lighten = (c, t) => mix(c, [255, 255, 255], t);
const darken = (c, t) => mix(c, [0, 0, 0], t);
const rgb = (c) => `rgb(${c.map((v) => Math.round(Math.max(0, Math.min(255, v)))).join(",")})`;

// Générateur pseudo-aléatoire fixe : les images ressortent identiques à chaque rendu.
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

const pts = (list) => list.map(([x, y]) => `${x.toFixed(1)},${y.toFixed(1)}`).join(" ");

// --- Bloc isométrique (un rocher du jeu est un bloc) -------------------------
// (x, y) : centre de la face du dessus ; a : arête ; h : hauteur.
function cube(x, y, a, color, material, opts = {}) {
	const h = opts.h ?? a * 0.8;
	const w = a * 0.866;
	const rnd = random(opts.seed ?? 1);
	const T = [
		[x, y - a / 2],
		[x + w, y],
		[x, y + a / 2],
		[x - w, y],
	];
	const L = [T[3], T[2], [x, y + a / 2 + h], [x - w, y + h]];
	const R = [T[2], T[1], [x + w, y + h], [x, y + a / 2 + h]];
	// Coordonnées (u, v) dans [0, 1] sur une face.
	const onLeft = (u, v) => [L[0][0] + u * w, L[0][1] + u * (a / 2) + v * h];
	const onRight = (u, v) => [R[0][0] + u * w, R[0][1] - u * (a / 2) + v * h];
	const onTop = (u, v) => [T[0][0] + u * w - v * w, T[0][1] + u * (a / 2) + v * (a / 2)];
	const stroke = a * 0.035;

	const isGlass = material === "Glass";
	const isLava = material === "CrackedLava";
	const top = lighten(color, isGlass ? 0.3 : 0.22);
	const right = darken(color, 0.3);
	let s = `<g>`;
	if (opts.shadow !== false) {
		s += `<ellipse cx="${x}" cy="${y + a / 2 + h + a * 0.06}" rx="${w * 1.15}" ry="${a * 0.22}" fill="#000" opacity=".28"/>`;
	}
	s += `<polygon points="${pts(L)}" fill="${rgb(color)}"/>`;
	s += `<polygon points="${pts(R)}" fill="${rgb(right)}"/>`;
	s += `<polygon points="${pts(T)}" fill="${rgb(top)}"/>`;

	if (material === "Slate" || material === undefined) {
		// Taches de minerai et petites fissures.
		const speck = lighten(color, 0.35);
		const dark = darken(color, 0.35);
		for (const [face, n] of [
			[onLeft, 7],
			[onRight, 7],
			[onTop, 6],
		]) {
			for (let i = 0; i < n; i++) {
				const [px, py] = face(0.12 + rnd() * 0.76, 0.12 + rnd() * 0.76);
				const r = a * (0.025 + rnd() * 0.03);
				const fill = i % 2 ? rgb(speck) : rgb(dark);
				s += `<ellipse cx="${px.toFixed(1)}" cy="${py.toFixed(1)}" rx="${(r * 1.3).toFixed(1)}" ry="${r.toFixed(1)}" fill="${fill}" opacity=".75"/>`;
			}
		}
	}
	if (isGlass) {
		// Reflets de verre.
		for (const [face, opacity] of [
			[onLeft, 0.28],
			[onRight, 0.16],
		]) {
			s += `<polygon points="${pts([face(0.16, 0), face(0.34, 0), face(0.16, 1), face(0, 1)].map((p, i) => (i === 3 ? face(0.0, 0.88) : p)))}" fill="#fff" opacity="${opacity}"/>`;
			s += `<polygon points="${pts([face(0.46, 0), face(0.53, 0), face(0.37, 1), face(0.3, 1)])}" fill="#fff" opacity="${opacity * 0.7}"/>`;
		}
		s += `<polygon points="${pts([onTop(0.1, 0.1), onTop(0.55, 0.1), onTop(0.1, 0.4)])}" fill="#fff" opacity=".35"/>`;
	}
	if (isLava) {
		// Fissures de lave lumineuses.
		let cracks = "";
		for (const face of [onLeft, onRight, onTop]) {
			for (let k = 0; k < 3; k++) {
				let u = 0.1 + rnd() * 0.8;
				let v = rnd() * 0.3;
				const line = [face(u, v)];
				for (let j = 0; j < 4; j++) {
					u = Math.max(0.03, Math.min(0.97, u + (rnd() - 0.5) * 0.35));
					v = Math.min(1, v + 0.12 + rnd() * 0.2);
					line.push(face(u, v));
				}
				cracks += `<polyline points="${pts(line)}"/>`;
			}
		}
		s += `<g fill="none" stroke="#ff7a1a" stroke-width="${a * 0.035}" stroke-linecap="round" stroke-linejoin="round" filter="url(#glow)">${cracks}</g>`;
		s += `<g fill="none" stroke="#ffe08a" stroke-width="${a * 0.012}" stroke-linecap="round" stroke-linejoin="round">${cracks}</g>`;
	}
	if (opts.hit) {
		// Fissures blanches autour du point d'impact (face du dessus).
		const [cx, cy] = onTop(opts.hit[0], opts.hit[1]);
		let lines = "";
		for (let k = 0; k < 6; k++) {
			const angle = (k / 6) * Math.PI * 2 + rnd() * 0.6;
			let px = cx;
			let py = cy;
			const line = [[px, py]];
			for (let j = 0; j < 3; j++) {
				const len = a * (0.1 + rnd() * 0.08);
				const turn = angle + (rnd() - 0.5) * 0.8;
				px += Math.cos(turn) * len;
				py += Math.sin(turn) * len * 0.55;
				line.push([px, py]);
			}
			lines += `<polyline points="${pts(line)}"/>`;
		}
		s += `<g fill="none" stroke="${INK}" stroke-width="${a * 0.03}" stroke-linecap="round" opacity=".55">${lines}</g>`;
	}
	const outline = `fill="none" stroke="${INK}" stroke-width="${stroke}" stroke-linejoin="round"`;
	s += `<polygon points="${pts([T[0], T[1], R[2], R[3], L[3], T[3]])}" ${outline}/>`;
	s += `<polyline points="${pts([T[3], T[2], T[1]])}" ${outline} stroke-width="${stroke * 0.6}"/>`;
	s += `<line x1="${T[2][0]}" y1="${T[2][1]}" x2="${R[3][0]}" y2="${R[3][1]}" ${outline} stroke-width="${stroke * 0.6}"/>`;
	return s + `</g>`;
}

// --- Pioche ----------------------------------------------------------------
// Dessinée verticale, tête en haut, puis tournée de `angle` degrés autour de (x, y),
// le milieu du manche.
function pickaxe(x, y, scale, angle, info) {
	const head = info.color;
	const glow = info.material === "Neon" || info.material === "CrackedLava" || info.material === "Glass";
	let s = `<g transform="translate(${x} ${y}) rotate(${angle}) scale(${scale})" stroke-linejoin="round">`;
	s += `<g filter="url(#shadow)">`;
	// Manche.
	s += `<rect x="-15" y="-120" width="30" height="270" rx="14" fill="#8a5a2b" stroke="${INK}" stroke-width="8"/>`;
	s += `<rect x="-7" y="-110" width="8" height="250" rx="4" fill="#b37a40" opacity=".8"/>`;
	for (let i = 0; i < 3; i++) {
		s += `<rect x="-17" y="${88 + i * 18}" width="34" height="10" rx="4" fill="#5c3a1c"/>`;
	}
	// Tête.
	const headPath = "M -170 -62 Q 0 -262 170 -62 Q 0 -150 -170 -62 Z";
	if (glow) {
		s += `<path d="${headPath}" fill="${rgb(lighten(head, 0.2))}" opacity=".7" filter="url(#glow)"/>`;
	}
	s += `<path d="${headPath}" fill="${rgb(head)}" stroke="${INK}" stroke-width="9"/>`;
	s += `<path d="M -130 -80 Q 0 -238 130 -80 Q 0 -205 -130 -80 Z" fill="#fff" opacity=".4"/>`;
	if (info.material === "CrackedLava") {
		s += `<path d="M -110 -92 L -60 -118 L -20 -110 L 30 -135 L 80 -112" fill="none" stroke="#ffe08a" stroke-width="7" stroke-linecap="round"/>`;
	}
	// Collier qui tient la tête.
	s += `<rect x="-26" y="-168" width="52" height="58" rx="10" fill="#5b5b66" stroke="${INK}" stroke-width="8"/>`;
	s += `<rect x="-17" y="-160" width="12" height="42" rx="5" fill="#8d8d99"/>`;
	s += `</g></g>`;
	return s;
}

// Pioche qui frappe : la pointe gauche de la tête (-170, -62 avant rotation) touche (tipX, tipY).
function pickaxeHitting(tipX, tipY, scale, angle, info) {
	const t = (angle * Math.PI) / 180;
	const [lx, ly] = [-170, -62];
	const dx = (lx * Math.cos(t) - ly * Math.sin(t)) * scale;
	const dy = (lx * Math.sin(t) + ly * Math.cos(t)) * scale;
	return pickaxe(tipX - dx, tipY - dy, scale, angle, info);
}

// Point (u, v) de la face du dessus d'un bloc centré en (x, y), d'arête a.
function topPoint(x, y, a, u, v) {
	const w = a * 0.866;
	return [x + u * w - v * w, y - a / 2 + u * (a / 2) + v * (a / 2)];
}

function coin(x, y, r, tilt = 1, rotate = 0) {
	const rx = r * tilt;
	return `<g transform="translate(${x} ${y}) rotate(${rotate})">
		<ellipse rx="${rx + r * 0.1}" ry="${r * 1.1}" cx="${r * 0.12}" cy="${r * 0.12}" fill="${INK}"/>
		<ellipse rx="${rx}" ry="${r}" fill="#ffc83d" stroke="${INK}" stroke-width="${r * 0.14}"/>
		<ellipse rx="${rx * 0.66}" ry="${r * 0.66}" fill="#ffb21f" stroke="#e09210" stroke-width="${r * 0.1}"/>
		<ellipse rx="${rx * 0.22}" ry="${r * 0.38}" cx="${-rx * 0.35}" cy="${-r * 0.35}" fill="#fff" opacity=".7"/>
	</g>`;
}

function sparkle(x, y, r, color = "#fff") {
	const k = r * 0.22;
	return `<path d="M ${x} ${y - r} Q ${x + k} ${y - k} ${x + r} ${y} Q ${x + k} ${y + k} ${x} ${y + r} Q ${x - k} ${y + k} ${x - r} ${y} Q ${x - k} ${y - k} ${x} ${y - r} Z" fill="${color}"/>`;
}

function burst(x, y, r, spikes, color, opacity = 1) {
	const list = [];
	for (let i = 0; i < spikes * 2; i++) {
		const radius = i % 2 ? r * 0.45 : r;
		const angle = (i / (spikes * 2)) * Math.PI * 2;
		list.push([x + Math.cos(angle) * radius, y + Math.sin(angle) * radius]);
	}
	return `<polygon points="${pts(list)}" fill="${color}" opacity="${opacity}" stroke="${INK}" stroke-width="${r * 0.06}" stroke-linejoin="round"/>`;
}

function rays(cx, cy, n, length, color, opacity) {
	let s = `<g opacity="${opacity}">`;
	for (let i = 0; i < n; i++) {
		const a0 = (i / n) * Math.PI * 2;
		const a1 = a0 + Math.PI / n;
		s += `<polygon points="${pts([
			[cx, cy],
			[cx + Math.cos(a0) * length, cy + Math.sin(a0) * length],
			[cx + Math.cos(a1) * length, cy + Math.sin(a1) * length],
		])}" fill="${color}"/>`;
	}
	return s + `</g>`;
}

// Texte épais avec contour et ombre portée, façon miniature de jeu.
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

function pill(x, y, w, h, color, content) {
	return `<g>
		<rect x="${x}" y="${y + h * 0.08}" width="${w}" height="${h}" rx="${h / 2}" fill="${INK}"/>
		<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${h / 2}" fill="${color}" stroke="${INK}" stroke-width="${h * 0.08}"/>
		${content}
	</g>`;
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
		<linearGradient id="green" x1="0" y1="0" x2="0" y2="1">
			<stop offset="0" stop-color="#d9ff7a"/><stop offset="1" stop-color="#4fd65a"/>
		</linearGradient>
		<filter id="glow" x="-50%" y="-50%" width="200%" height="200%">
			<feGaussianBlur stdDeviation="7" result="b"/>
			<feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
		</filter>
		<filter id="bigglow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="40"/></filter>
		<filter id="shadow" x="-30%" y="-30%" width="160%" height="160%">
			<feDropShadow dx="0" dy="10" stdDeviation="8" flood-color="#000" flood-opacity=".4"/>
		</filter>
		<filter id="blur"><feGaussianBlur stdDeviation="5"/></filter>
	</defs>`;
}

function svg(width, height, body) {
	return `<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;background:#000}</style></head>
	<body><svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">${defs()}${body}</svg></body></html>`;
}

// --- Icône 512 x 512 --------------------------------------------------------
function icon() {
	const diamond = rock("Diamant");
	let s = `<radialGradient id="bgIcon" cx=".5" cy=".55" r=".75">
		<stop offset="0" stop-color="#7d4dff"/><stop offset=".55" stop-color="#3a1a8c"/><stop offset="1" stop-color="#160a38"/>
	</radialGradient>`;
	s += `<rect width="512" height="512" fill="url(#bgIcon)"/>`;
	const [ix, iy] = topPoint(250, 262, 176, 0.46, 0.4);
	s += rays(ix, iy, 14, 520, "#ffffff", 0.07);
	s += `<circle cx="250" cy="300" r="150" fill="#6fe3ff" opacity=".35" filter="url(#bigglow)"/>`;
	s += cube(250, 262, 176, diamond.color, diamond.material, { seed: 4, hit: [0.46, 0.4], h: 136 });
	s += pickaxeHitting(ix, iy, 0.6, 222, pick("Diamant"));
	s += burst(ix, iy, 58, 9, "#fff6b0");
	s += burst(ix, iy, 30, 9, "#ffffff");
	s += coin(70, 210, 30, 0.75, -15);
	s += coin(440, 300, 30, 0.55, 20);
	s += coin(400, 120, 24, 0.9, 10);
	s += coin(462, 420, 22, 0.8, -10);
	s += coin(55, 390, 24, 0.6, 15);
	s += sparkle(330, 190, 18);
	s += sparkle(115, 470, 14);
	s += sparkle(40, 120, 12, "#aef3ff");
	s += sparkle(400, 480, 16, "#aef3ff");
	return svg(512, 512, s);
}

// --- Miniature 1 : miner -----------------------------------------------------
function thumbMine() {
	let s = `<linearGradient id="bgMine" x1="0" y1="0" x2="0" y2="1">
		<stop offset="0" stop-color="#2a1660"/><stop offset=".62" stop-color="#4b2a9a"/><stop offset=".63" stop-color="#3b2b55"/><stop offset="1" stop-color="#231833"/>
	</linearGradient>`;
	s += `<rect width="1920" height="1080" fill="url(#bgMine)"/>`;
	s += rays(1350, 560, 22, 1500, "#ffffff", 0.05);
	// Rochers du décor, plus petits et flous.
	const back = [
		["Charbon", 980, 600, 120],
		["Fer", 1780, 610, 130],
		["Pierre", 1650, 820, 110],
		["Amethyste", 1060, 870, 140],
		["Rubis", 1830, 900, 120],
	];
	s += `<g filter="url(#blur)" opacity=".85">`;
	back.forEach(([id, x, y, a], i) => {
		s += cube(x, y, a, rock(id).color, rock(id).material, { seed: 10 + i });
	});
	s += `</g>`;
	// Le gros rocher frappé.
	const meteor = rock("Meteorite");
	s += `<circle cx="1360" cy="610" r="260" fill="#ff7a1a" opacity=".35" filter="url(#bigglow)"/>`;
	const [mx, my] = topPoint(1350, 560, 330, 0.4, 0.42);
	s += cube(1350, 560, 330, meteor.color, meteor.material, { seed: 7, hit: [0.4, 0.42], h: 250 });
	s += pickaxeHitting(mx, my, 1.15, 222, pick("Meteorite"));
	s += burst(mx, my, 120, 11, "#fff6b0");
	s += burst(mx, my, 62, 11, "#ffffff");
	// Pièces qui jaillissent.
	const coins = [
		[1560, 300, 44, 0.7, -20],
		[1480, 210, 32, 0.9, 15],
		[1660, 420, 30, 0.6, 30],
		[1730, 560, 40, 0.65, -10],
		[1030, 470, 30, 0.9, 25],
		[1600, 770, 34, 0.55, 10],
		[1110, 690, 28, 0.8, -25],
	];
	for (const c of coins) s += coin(...c);
	s += title(1690, 300, 82, "+2.5K", { fill: "url(#green)", anchor: "middle", rotate: 8 });
	s += title(1810, 470, 60, "+880", { fill: "url(#green)", anchor: "middle", rotate: 10 });
	s += sparkle(1520, 700, 26);
	s += sparkle(1080, 580, 18, "#ffe08a");
	s += sparkle(1850, 650, 22);
	// Compteur de pièces, comme dans l'interface du jeu.
	s += pill(1430, 60, 430, 110, "#2b1a55", coin(1500, 115, 36) + `<text x="1560" y="140" font-family="Lilita" font-size="70" fill="#fff">1.25M</text>`);
	// Titre.
	s += title(90, 240, 150, "SIMULATEUR");
	s += title(90, 400, 150, "DE MINAGE");
	s += title(96, 520, 70, "Casse des rochers,", { fill: "url(#white)", strokeRatio: 0.2 });
	s += title(96, 605, 70, "deviens riche !", { fill: "url(#white)", strokeRatio: 0.2 });
	// Les rochers des zones, alignés en bas à gauche.
	const row = ["Pierre", "Charbon", "Fer", "Diamant"];
	row.forEach((id, i) => {
		s += cube(170 + i * 175, 790, 120, rock(id).color, rock(id).material, { seed: 20 + i });
	});
	return svg(1920, 1080, s);
}

// --- Miniature 2 : les zones -------------------------------------------------
function thumbZones() {
	let s = `<linearGradient id="bgZones" x1="0" y1="0" x2="0" y2="1">
		<stop offset="0" stop-color="#5ec8ff"/><stop offset=".7" stop-color="#b9ecff"/><stop offset="1" stop-color="#e8f8ff"/>
	</linearGradient>`;
	s += `<rect width="1920" height="1080" fill="url(#bgZones)"/>`;
	// Nuages.
	for (const [x, y, k] of [
		[1500, 120, 1],
		[1150, 210, 0.7],
		[1780, 300, 0.8],
	]) {
		s += `<g opacity=".9" fill="#fff"><ellipse cx="${x}" cy="${y}" rx="${110 * k}" ry="${45 * k}"/><ellipse cx="${x - 70 * k}" cy="${y + 15 * k}" rx="${70 * k}" ry="${35 * k}"/><ellipse cx="${x + 75 * k}" cy="${y + 12 * k}" rx="${80 * k}" ry="${35 * k}"/></g>`;
	}
	const zones = config.rocks;
	const a = 210;
	const w = a * 0.866;
	const step = [w, -a * 0.5];
	const x0 = 270;
	const y0 = 890;
	const gates = {}; // index de zone -> rebirths demandés
	zones.forEach((r, i) => {
		if (r.minRebirths) gates[i] = r.minRebirths;
	});
	const pos = zones.map((_, i) => [x0 + i * step[0] * 1.08, y0 + i * step[1] * 1.08]);
	// De la plus lointaine à la plus proche.
	for (let i = zones.length - 1; i >= 0; i--) {
		const r = zones[i];
		const [x, y] = pos[i];
		s += cube(x, y, a, r.floor, "Slate", { h: 36, seed: 40 + i, shadow: false });
		// Deux rochers par plateforme.
		s += cube(x + w * 0.05, y - a * 0.2, 62, r.color, r.material, { seed: 60 + i, h: 50 });
		s += cube(x - w * 0.38, y + a * 0.02, 50, r.color, r.material, { seed: 70 + i, h: 40 });
		s += cube(x + w * 0.38, y + a * 0.04, 46, r.color, r.material, { seed: 80 + i, h: 36 });
		if (gates[i]) {
			// Barrière lumineuse sur le bord avant gauche, comme dans le jeu.
			const T3 = [x - w, y];
			const T2 = [x, y + a / 2];
			const H = 150;
			const panel = [T3, T2, [T2[0], T2[1] - H], [T3[0], T3[1] - H]];
			s += `<polygon points="${pts(panel)}" fill="${rgb(lighten(r.color, 0.25))}" opacity=".45" filter="url(#glow)"/>`;
			s += `<polygon points="${pts(panel)}" fill="none" stroke="${rgb(lighten(r.color, 0.5))}" stroke-width="6"/>`;
			for (let k = 1; k < 4; k++) {
				const t = k / 4;
				s += `<line x1="${T3[0] + (T2[0] - T3[0]) * t}" y1="${T3[1] + (T2[1] - T3[1]) * t}" x2="${T3[0] + (T2[0] - T3[0]) * t}" y2="${T3[1] + (T2[1] - T3[1]) * t - H}" stroke="#fff" stroke-width="4" opacity=".55"/>`;
			}
			// Cadenas.
			const lx = (T3[0] + T2[0]) / 2;
			const ly = (T3[1] + T2[1]) / 2 - H * 0.55;
			s += `<g transform="translate(${lx} ${ly})" stroke="${INK}" stroke-width="6" stroke-linejoin="round">
				<path d="M -18 -8 L -18 -28 Q -18 -48 0 -48 Q 18 -48 18 -28 L 18 -8" fill="none" stroke-width="10"/>
				<path d="M -18 -8 L -18 -28 Q -18 -48 0 -48 Q 18 -48 18 -28 L 18 -8" fill="none" stroke="#c9c9d6" stroke-width="5"/>
				<rect x="-30" y="-10" width="60" height="48" rx="9" fill="#ffc83d"/>
				<circle cx="0" cy="10" r="6" fill="${INK}" stroke="none"/>
			</g>`;
		}
	}
	// Noms des zones, sous le bord avant droit de chaque plateforme.
	zones.forEach((r, i) => {
		const [x, y] = pos[i];
		const label = r.name.replace("Minerai de f", "F").toUpperCase();
		s += title(x + w * 0.62, y + a * 0.62, 44, label, { fill: "url(#white)", strokeRatio: 0.22, spacing: 0.5 });
		if (gates[i]) {
			const n = gates[i];
			s += title(x - w / 2, y + a / 4 - 175, 40, `${n} REBIRTH${n > 1 ? "S" : ""}`, { anchor: "middle", fill: "url(#gold)", strokeRatio: 0.22 });
		}
	});
	// Titre.
	s += title(80, 170, 132, "7 ZONES");
	s += title(80, 300, 100, "À DÉBLOQUER", { fill: "url(#white)" });
	s += title(86, 390, 58, "Fais des rebirths", { fill: "url(#white)", strokeRatio: 0.2 });
	s += title(86, 460, 58, "pour aller plus loin !", { fill: "url(#white)", strokeRatio: 0.2 });
	return svg(1920, 1080, s);
}

// --- Miniature 3 : les pioches ---------------------------------------------
function thumbPickaxes() {
	let s = `<radialGradient id="bgPick" cx=".5" cy=".62" r=".8">
		<stop offset="0" stop-color="#ffb347"/><stop offset=".45" stop-color="#e0475d"/><stop offset="1" stop-color="#3a1460"/>
	</radialGradient>`;
	s += `<rect width="1920" height="1080" fill="url(#bgPick)"/>`;
	s += rays(960, 760, 26, 1600, "#ffffff", 0.07);
	const list = config.pickaxes;
	const n = list.length;
	list.forEach((p, i) => {
		const t = i / (n - 1);
		const x = 230 + t * 1440;
		const scale = 0.62 + t * 0.32;
		const y = 700 - Math.sin(t * Math.PI) * 60 - t * 40;
		const angle = -28 + t * 56;
		s += pickaxe(x, y, scale, angle, p);
		s += pill(x - 92, 900, 184, 72, "#2b1a55", `<text x="${x}" y="950" text-anchor="middle" font-family="Lilita" font-size="44" fill="#fff">x${p.power}</text>`);
		s += title(x, 1030, 34, p.name.replace("Pioche en ", "").toUpperCase(), { anchor: "middle", fill: "url(#white)", strokeRatio: 0.22, spacing: 0.5 });
	});
	s += title(960, 180, 140, "7 PIOCHES", { anchor: "middle" });
	s += title(960, 290, 72, "de plus en plus puissantes", { anchor: "middle", fill: "url(#white)", strokeRatio: 0.2 });
	// Bonus du jeu.
	s += pill(80, 360, 600, 96, "#3cc45a", `<text x="380" y="425" text-anchor="middle" font-family="Lilita" font-size="46" fill="#fff" stroke="${INK}" stroke-width="7" paint-order="stroke">FORCE DE FRAPPE +25 %</text>`);
	s += pill(1240, 360, 600, 96, "#7d4dff", `<text x="1540" y="425" text-anchor="middle" font-family="Lilita" font-size="50" fill="#fff" stroke="${INK}" stroke-width="7" paint-order="stroke">REBIRTH x2,75</text>`);
	s += sparkle(700, 420, 22);
	s += sparkle(1230, 470, 18);
	s += sparkle(980, 560, 26, "#ffe08a");
	return svg(1920, 1080, s);
}

async function main() {
	const jobs = [
		["icone.png", 512, 512, icon()],
		["miniature-1-minage.png", 1920, 1080, thumbMine()],
		["miniature-2-zones.png", 1920, 1080, thumbZones()],
		["miniature-3-pioches.png", 1920, 1080, thumbPickaxes()],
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
