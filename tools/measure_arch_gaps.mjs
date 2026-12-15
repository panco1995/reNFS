// Measure how far a tyre can rise inside its wheel arch before it pokes
// through the visible bodywork, for every car in generated/*.car.bin.
//
// The tyre is a CYLINDER (radius = wheel radius, width = wheel bbox width):
// the NFS5 bodies are closed shells whose wheel arches are deep tubes, so a
// ball test reports huge false positives.
//
// Geometry comes from the raw NFS5/NFS6 OBJ so every triangle keeps its part
// name; the alpha cutout classification comes from the built asset (a cutout
// face is invisible at runtime and must not count as bodywork).
//
// Parts that are the arch's inner sheet / underbody (WheelWell, Bottom,
// INT_BTM, BRAKE_*) are skipped: the tyre is supposed to sit inside them.
//
// Output: generated/arch_gaps.json  { carId: { front: <m>, rear: <m> } }
// Usage: node tools/measure_arch_gaps.mjs
import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..');
const carPoint = (v) => [-v[0], v[2], v[1]];
const carPointNfs6 = (v) => [v[0], v[2], -v[1]];

const LINER_PARTS = new Set(['WheelWell', 'Bottom', 'INT_BTM']);
const isLiner = (part) => LINER_PARTS.has(part) || part.startsWith('BRAKE_');

const DEFS = {
	gt1: {
		dir: 'assets/NFS5_export/cars/gt1',
		allow: ['Body', 'Bottom', 'DoorOut', 'DoorWindow', 'GtMirror', 'SideMirrorLeft', 'SideMirrorRight', 'Spoiler',
			'WheelWell', 'Light1', 'Light2', 'Light3', 'Light4', 'Light5', 'Light6', 'Decal', 'DecalR', 'Handle', 'Exhaust', 'License',
			'InteriorGlass', 'InteriorDoorGlass', 'Wiper1a', 'Wiper1b', 'WheelFront', 'WheelRear'],
		wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
	},
	'356_1': {
		dir: 'assets/NFS5_export/cars/356_1',
		allow: ['Body', 'Roof', 'Bottom', 'HoodOut', 'HoodIn', 'TrunkOut', 'TrunkIn', 'DoorOut', 'DoorWindow',
			'WheelWell', 'Light1', 'Light2', 'Light3', 'Decal', 'DecalHoodR', 'DecalDoorL', 'DecalDoorR', 'DecalTrunk', 'Handle', 'Exhaust',
			'License', 'Wiper1a', 'InteriorGlass', 'InteriorRoofGlass', 'InteriorDoorGlass', 'WheelFront', 'WheelRear'],
		wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
	},
	'914': {
		dir: 'assets/NFS5_export/cars/914',
		allow: ['Body', 'Bottom', 'DoorOut', 'DoorWindow', 'HoodIn', 'TrunkIn', 'Handle', 'HeadLight',
			'WheelWell', 'Decal', 'DecalDoorL', 'DecalDoorR', 'DecalHoodR', 'SideMirrorLeft', 'SkirtF1',
			'Wiper1a', 'Wiper1b', 'Wiper2a', 'Wiper2b', 'License', 'Exhaust', 'WheelFront', 'WheelRear'],
		wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
	},
	'996': {
		dir: 'assets/NFS5_export/cars/996',
		allow: ['Body', 'Bottom', 'DoorOut', 'DoorWindow', 'HoodOut', 'TrunkOut', 'Handle',
			'WheelWell', 'Light1', 'Light2', 'Light3', 'SkirtF', 'SkirtR', 'SkirtS', 'SideMirror',
			'Wiper1a', 'Wiper1b', 'License', 'Exhaust',
			'InteriorGlass', 'InteriorDoorGlass', 'InteriorRoofGlass', 'BackWindow',
			'MoveSpoiler', 'SpoilerUp', 'WheelFront', 'WheelRear'],
		wheels: { front: ['WheelFront'], rear: ['WheelRear'] },
	},
	m5: {
		dir: 'assets/NFS6_export/cars/m5',
		nfs6: true,
		tiers: ['hp'],
		exclude: ['ADDON_2', 'ADDON_3'],
		wheels: { front: ['WFL', 'WFR'], rear: ['WRL', 'WRR'] },
	},
};

function parseObj(objPath, pointFn) {
	const text = fs.readFileSync(objPath, 'utf8');
	const verts = [];
	const objs = [];
	let cur = null;
	for (const raw of text.split(String.fromCharCode(10))) {
		if (raw.startsWith('v ')) {
			const p = raw.split(/\s+/);
			verts.push(pointFn([+p[1], +p[2], +p[3]]));
		} else if (raw.startsWith('o ')) {
			cur = { name: raw.slice(2).trim(), faces: [] };
			objs.push(cur);
		} else if (raw.startsWith('f ') && cur) {
			const toks = raw.split(/\s+/).slice(1);
			const ids = toks.map((t) => parseInt(t.split('/')[0], 10) - 1);
			for (let i = 1; i + 1 < ids.length; i++) cur.faces.push([ids[0], ids[i], ids[i + 1]]);
		}
	}
	return { verts, objs };
}

const vkey = (v) => `${v[0].toFixed(4)},${v[1].toFixed(4)},${v[2].toFixed(4)}`;
const triKey = (a, b, c) => [vkey(a), vkey(b), vkey(c)].sort().join('|');

function builtAlphaMap(file) {
	const buf = fs.readFileSync(file);
	const headerLen = buf.readUInt32LE(8);
	const payloadOffset = buf.readUInt32LE(12);
	const header = JSON.parse(buf.slice(16, 16 + headerLen).toString('utf8'));
	const payload = new Uint8Array(buf.subarray(payloadOffset));
	const dv = new DataView(payload.buffer);
	const map = new Map();
	for (const sid of header.body.surfaces) {
		const rec = header.surfaces[sid];
		const pos = [];
		for (let i = 0; i < rec.vcount; i++) {
			const o = rec.pos + i * 12;
			pos.push([dv.getFloat32(o, true), dv.getFloat32(o + 4, true), dv.getFloat32(o + 8, true)]);
		}
		for (let i = 0; i < rec.icount; i += 3) {
			const o = rec.idx + i * 4;
			const a = pos[dv.getInt32(o, true)];
			const b = pos[dv.getInt32(o + 4, true)];
			const c = pos[dv.getInt32(o + 8, true)];
			map.set(triKey(a, b, c), rec.alpha === 'cutout' ? 'cutout' : 'opaque');
		}
	}
	return { map, header };
}

// --- cylinder (axis = X) vs triangle -------------------------------------------
function clipHalfPlane(poly, keep) {
	const out = [];
	for (let i = 0; i < poly.length; i++) {
		const a = poly[i];
		const b = poly[(i + 1) % poly.length];
		const da = keep(a);
		const db = keep(b);
		if (da >= 0) out.push(a);
		// 只有两侧异号才是真正的跨界点；同侧但数值接近时插值会炸出巨大坐标。
		if (da * db < 0) {
			const t = da / (da - db);
			out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]);
		}
	}
	return out;
}

function segHitsDisc(p, q, r) {
	const dx = q[0] - p[0];
	const dy = q[1] - p[1];
	const A = dx * dx + dy * dy;
	const B = 2 * (p[0] * dx + p[1] * dy);
	const C = p[0] * p[0] + p[1] * p[1] - r * r;
	if (A < 1e-18) return C <= 0;
	const disc = B * B - 4 * A * C;
	if (disc < 0) return false;
	const sq = Math.sqrt(disc);
	const t1 = (-B - sq) / (2 * A);
	const t2 = (-B + sq) / (2 * A);
	return (t1 >= 0 && t1 <= 1) || (t2 >= 0 && t2 <= 1) || (t1 < 0 && t2 > 1);
}

function pointInPoly2d(p, poly) {
	let inside = false;
	for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
		const a = poly[i];
		const b = poly[j];
		if ((a[1] > p[1]) !== (b[1] > p[1]) && p[0] < ((b[0] - a[0]) * (p[1] - a[1])) / (b[1] - a[1]) + a[0]) inside = !inside;
	}
	return inside;
}

/** 车身三角形是否钻进轮胎圆柱里（= 轮胎把它顶穿了）。 */
function triHitsCylinder(tri, cyl) {
	const local = tri.map((v) => [v[0] - cyl.x0, v[1] - cyl.y0, v[2] - cyl.z0]);
	let poly = clipHalfPlane(local, (p) => cyl.hw - p[0]);
	if (poly.length < 3) return false;
	poly = clipHalfPlane(poly, (p) => p[0] + cyl.hw);
	if (poly.length < 3) return false;
	const flat = poly.map((p) => [p[1], p[2]]);
	for (const p of flat) if (p[0] * p[0] + p[1] * p[1] <= cyl.r * cyl.r) return true;
	for (let i = 0; i < flat.length; i++) {
		const a = flat[i];
		const b = flat[(i + 1) % flat.length];
		if (segHitsDisc(a, b, cyl.r)) return true;
	}
	return pointInPoly2d([0, 0], flat);
}

function loadBodyFaces(def) {
	const dir = path.join(ROOT, def.dir);
	const meta = JSON.parse(fs.readFileSync(path.join(dir, 'geometry_extra.json'), 'utf8'));
	const { verts, objs } = parseObj(path.join(dir, 'geometry.obj'), def.nfs6 ? carPointNfs6 : carPoint);
	const faces = [];
	const seen = new Set();
	let minY = Infinity;
	if (def.nfs6) {
		for (const o of objs) {
			const m = o.name.match(/^(hp|mp|lp)_(\d+)_(?:GEOM_)?(?:ALPHA_(?:OPAQUE|TRANS|ADD)_)?(.+)Shape$/);
			if (!m) continue;
			const [, tier, , rest] = m;
			if (!def.tiers.includes(tier)) continue;
			if (def.exclude && def.exclude.includes(rest)) continue;
			if (seen.has(o.name)) continue;
			seen.add(o.name);
			const isWheel = /_(WFL|WFR|WRL|WRR)$/.test(rest);
			for (const f of o.faces) {
				for (const vi of f) minY = Math.min(minY, verts[vi][1]);
				if (isWheel) continue;
				faces.push({ tri: [verts[f[0]], verts[f[1]], verts[f[2]]], part: rest });
			}
		}
	} else {
		const artByIdx = new Map(meta.nfs5Car.articles.map((a) => [a.index, a]));
		const targetLod = (idx) => {
			const a = artByIdx.get(idx);
			const lods = a && a.lods && a.lods.length ? a.lods : [1];
			return lods.includes(1) ? 1 : Math.min(...lods);
		};
		for (const o of objs) {
			const m = o.name.match(/^(.*)_a(\d+)_LOD(\d+)_ai(\d+)_([A-Za-z0-9_]+)$/);
			if (!m) continue;
			const [, base, idxS, lodS, aiS, mat] = m;
			if (!def.allow.includes(base)) continue;
			if (mat.endsWith('_damaged')) continue;
			if (+lodS !== targetLod(+idxS)) continue;
			if (+aiS !== 0) continue;
			if (seen.has(o.name)) continue;
			seen.add(o.name);
			if (def.wheels.front.includes(base) || def.wheels.rear.includes(base)) continue;
			for (const f of o.faces) {
				for (const vi of f) minY = Math.min(minY, verts[vi][1]);
				faces.push({ tri: [verts[f[0]], verts[f[1]], verts[f[2]]], part: base });
			}
		}
	}
	if (def.nfs6 && Number.isFinite(minY) && Math.abs(minY) > 1e-6) {
		for (const v of verts) v[1] -= minY;
	}
	return faces;
}

const out = {};
for (const id of Object.keys(DEFS)) {
	const def = DEFS[id];
	const { map, header } = builtAlphaMap(path.join(ROOT, 'generated', id + '.car.bin'));
	const faces = loadBodyFaces(def);
	for (const f of faces) f.cutout = map.get(triKey(f.tri[0], f.tri[1], f.tri[2])) === 'cutout';
	const visible = faces.filter((f) => !f.cutout);

	// 整体缠绕方向：有向体积为负说明面朝内，统一翻过来。
	let vol = 0;
	for (const f of visible) {
		const a = f.tri[0];
		const b = f.tri[1];
		const c = f.tri[2];
		vol += (a[0] * (b[1] * c[2] - b[2] * c[1]) - a[1] * (b[0] * c[2] - b[2] * c[0]) + a[2] * (b[0] * c[1] - b[1] * c[0])) / 6;
	}
	const flip = vol < 0;
	const normalOf = (tri) => {
		const a = tri[0];
		const b = tri[1];
		const c = tri[2];
		const u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
		const v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
		const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
		return flip ? [-n[0], -n[1], -n[2]] : n;
	};
	// 外皮：法线背离车身中轴的面（轮拱内壁、地板这些面法线朝向车身内部）。
	const skin = visible.filter((f) => {
		if (isLiner(f.part)) return false;
		const n = normalOf(f.tri);
		const cx = (f.tri[0][0] + f.tri[1][0] + f.tri[2][0]) / 3;
		const cz = (f.tri[0][2] + f.tri[1][2] + f.tri[2][2]) / 3;
		return n[0] * cx + n[2] * cz > 1e-6;
	});

	const perAxle = { front: [], rear: [] };
	for (const w of header.wheels) {
		const r = w.radius;
		const hw = w.width / 2;
		const cyl = { x0: w.center[0], y0: r, z0: w.center[2], r, hw };
		const buried = skin.some((f) => triHitsCylinder(f.tri, cyl));
		let gap;
		let how;
		if (buried) {
			// 车轮整个埋在轮拱里（半包覆后轮）：只要胎顶不越过翼子板拱顶就没事。
			let top = -1e9;
			for (const f of visible) {
				if (isLiner(f.part)) continue;
				for (const v of f.tri) {
					if (Math.abs(v[0] - cyl.x0) > hw + 0.03) continue;
					if (v[2] < cyl.z0 - r || v[2] > cyl.z0 + r) continue;
					top = Math.max(top, v[1]);
				}
			}
			gap = top - 2 * r;
			how = 'buried, crown clearance';
		} else {
			gap = 0;
			how = 'open arch';
			for (let rise = 0; rise <= 0.20001; rise += 0.0025) {
				const c = { x0: cyl.x0, y0: r + rise, z0: cyl.z0, r, hw };
				if (skin.some((f) => triHitsCylinder(f.tri, c))) break;
				gap = rise;
			}
		}
		perAxle[w.axle].push(gap);
		console.log(`${id} ${w.name} (${w.axle}): arch gap = ${(gap * 1000).toFixed(1)} mm (${how})`);
	}
	out[id] = {
		front: +Math.min(...perAxle.front).toFixed(4),
		rear: +Math.min(...perAxle.rear).toFixed(4),
	};
	console.log(`  -> ${id}: front ${(out[id].front * 1000).toFixed(1)} mm, rear ${(out[id].rear * 1000).toFixed(1)} mm`);
}

const target = path.join(ROOT, 'generated', 'arch_gaps.json');
fs.writeFileSync(target, JSON.stringify(out, null, '\t') + '\n', 'utf8');
console.log('-> ' + target);
