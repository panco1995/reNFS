// Compare the first cinematic camera of a track with its race start line.
//
// Usage: node tools/camera_vs_start.mjs <track> [<track> ...]
//
// Tracks without an _fstart.scn (Monaco 1-5) only ship a _cameras.scn, so if
// the first camera always sits the same distance before the start line we can
// extrapolate a start line for them from the camera path alone.
import fs from 'node:fs';
import path from 'node:path';

const TRACKS = path.join(process.env.HOME || '/root', 'race/assets/nfs/NFS5/GameData/Track');
const toGodot = (p) => [p[0], p[1], -p[2]];
const nums = (s) => s.trim().split(/\s+/).map(Number);

function firstCamera(file) {
  if (!fs.existsSync(file)) return null;
  const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i].trim().startsWith('CAMERA_ELEMENT')) continue;
    const pos = nums(lines[i + 1]);
    const mat = nums(lines[i + 2].replace(/\t/g, ' '));
    return { pos, basis: [mat.slice(0, 3), mat.slice(3, 6), mat.slice(6, 9)] };
  }
  return null;
}

function startTrigger(file) {
  if (!fs.existsSync(file)) return null;
  const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    if (!lines[i].trim().startsWith('TRIGGER_ELEMENT')) continue;
    const pos = nums(lines[i + 1]);
    const mat = nums(lines[i + 2].replace(/\t/g, ' '));
    const params = nums(lines[i + 3]);
    if (params[0] !== 2) continue; // flags: 2 = start line
    return { pos, c1: mat.slice(0, 3) };
  }
  return null;
}

for (const track of process.argv.slice(2)) {
  const cam = firstCamera(path.join(TRACKS, `${track}_cameras.scn`));
  const st = startTrigger(path.join(TRACKS, `${track}_fstart.scn`));
  if (!cam) { console.log(`${track}: no cameras file`); continue; }
  const cg = toGodot(cam.pos);
  if (!st) {
    console.log(`${track}: camera0 godot=(${cg.map((v) => v.toFixed(1)).join(', ')})  [no fstart]`);
    continue;
  }
  const sg = toGodot(st.pos);
  const d = [sg[0] - cg[0], sg[2] - cg[2]];
  const dist = Math.hypot(d[0], d[1]);
  console.log(`${track}: camera0=(${cg.map((v) => v.toFixed(1)).join(', ')}) start=(${sg.map((v) => v.toFixed(1)).join(', ')}) dist=${dist.toFixed(1)}m dir=(${(d[0] / dist).toFixed(3)}, ${(d[1] / dist).toFixed(3)})`);
}
