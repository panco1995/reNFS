// Parser for NFS5 scenario files (*.scn) and camera files.
//
// NFS5 keeps the race start/finish lines in plain-text scenario files next to
// the level data:
//
//   TRIGGER_ELEMENT 5
//   <px py pz>                      position (Y-up, like the rest of the .scn)
//   <c1x c1y c1z> <c2x..> <c3x..>   orientation basis, one column per line
//   <flags> <flags2> <scale> <len>  trigger params; flags[0] == 2 -> start
//                                   line, flags[0] == 1 -> finish line
//   <ax ay az> <bx by bz>           the two ends of the line segment
//   ...
//   [Start] | [End] | [Waypoint ...]   optional label
//
// The .scn files use a Y-up axis convention while the level geometry (.crp ->
// OBJ) is Z-up, so a scenario point (x, y, z) maps to Godot (x, y, -z).
import fs from 'node:fs';
import path from 'node:path';

export const NFS5_TRACK_DIR = path.join(
  process.env.HOME || '/root',
  'race/assets/nfs/NFS5/GameData/Track'
);

const nums = (s) => (s && s.trim() ? s.trim().split(/\s+/).map(Number) : []);

/** Convert a Y-up NFS5 point to Godot coordinates. */
export const toGodot = (p) => [p[0], p[1], -p[2]];

/**
 * Parse every trigger of a scenario file.
 * @returns {Array<{file:string,pos:number[],c1:number[],c2:number[],c3:number[],
 *   flags:number,length:number,segA:number[],segB:number[],label:string}>}
 */
export function parseTriggers(file) {
  if (!fs.existsSync(file)) return [];
  const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/);
  const out = [];
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i].trim().startsWith('TRIGGER_ELEMENT')) continue;
    const pos = nums(lines[i + 1]);
    const m = nums((lines[i + 2] || '').replace(/\t/g, ' '));
    const params = nums(lines[i + 3]);
    const ends = nums((lines[i + 4] || '').replace(/\t/g, ' '));
    let label = '';
    const next = (lines[i + 6] || '').trim();
    if (next && !/^[A-Z_]+\s/.test(next) && !next.startsWith('-') && !/^0(\.0+)?$/.test(next)) label = next;
    out.push({
      file: path.basename(file),
      pos,
      c1: m.slice(0, 3),
      c2: m.slice(3, 6),
      c3: m.slice(6, 9),
      flags: params[0],
      flags2: params[1],
      length: params[3],
      segA: ends.slice(0, 3),
      segB: ends.slice(3, 6),
      label,
    });
  }
  return out;
}

/** Parse every camera element of a camera file. */
export function parseCameras(file) {
  if (!fs.existsSync(file)) return [];
  const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/);
  const out = [];
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i].trim().startsWith('CAMERA_ELEMENT')) continue;
    const pos = nums(lines[i + 1]);
    const m = nums((lines[i + 2] || '').replace(/\t/g, ' '));
    out.push({ pos, c1: m.slice(0, 3), c2: m.slice(3, 6), c3: m.slice(6, 9) });
  }
  return out;
}

/** List the scenario files of a track (excluding audio/camera files). */
export function scenarioFiles(track) {
  const dir = NFS5_TRACK_DIR;
  if (!fs.existsSync(dir)) return [];
  return fs
    .readdirSync(dir)
    .filter((f) => f.startsWith(track + '_') && f.endsWith('.scn') && !/audio|cameras/i.test(f))
    .sort();
}

/**
 * Pick the race start / finish pair of a track.
 *
 * Preferred source is <track>_fstart.scn (the forward race scenario): its
 * flags==2 trigger is the start line and its flags==1 trigger the finish line.
 * Tracks without that file (skidpad) keep the same info in their <track>_stNN
 * scenarios, where the triggers carry explicit Start / End labels.
 */
export function findRoute(track) {
  const files = scenarioFiles(track);
  const notes = [];

  for (const f of files) {
    if (!/_fstart\.scn$/.test(f)) continue;
    const trig = parseTriggers(path.join(NFS5_TRACK_DIR, f));
    const start = trig.find((t) => t.flags === 2);
    const end = trig.find((t) => t.flags === 1);
    if (start && end) {
      return { track, source: f, start, end, waypoints: trig.filter((t) => t.flags === 0), notes };
    }
  }

  // Fall back to a labelled scenario (Start / End).
  for (const f of files) {
    const trig = parseTriggers(path.join(NFS5_TRACK_DIR, f));
    const start = trig.find((t) => t.label === 'Start') || trig.find((t) => t.flags === 2);
    const end = trig.find((t) => t.label === 'End') || trig.find((t) => t.flags === 1);
    if (start && end) {
      notes.push(`route from ${f}`);
      return { track, source: f, start, end, waypoints: trig.filter((t) => t.flags === 0), notes };
    }
  }

  return { track, source: null, start: null, end: null, waypoints: [], notes };
}
