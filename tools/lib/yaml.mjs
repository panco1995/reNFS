// A small YAML reader: the subset the track descriptions use.
//
// The pipeline runs on Node, which ships no YAML parser, and the repository
// takes no third party dependencies — so the track descriptions are read by
// this file.  The supported subset:
//
//   * block maps and block sequences, indented with spaces
//   * flow sequences [a, b, c] and flow maps {a: 1, b: 2}
//   * scalars: numbers, true / false, null / ~, plain and quoted strings
//   * `#` comments (a `#` inside quotes is not a comment)
//   * a `---` document marker is skipped
//
// Deliberately not supported: anchors, aliases, tags, multi-line scalars,
// block scalars (| and >) and complex keys.  Anything that looks like one of
// them is rejected with a message that names the line, so a description that
// uses them fails loudly instead of silently losing data.
//
// The parser is deliberately small and strict: a track description is a
// source file that a person edits by hand, and a typo in it has to be found
// at compile time, not three stages later in the game.

/**
 * Parses a YAML document.
 * @param {string} text
 * @returns {any} the parsed value (a map, a list or a scalar)
 */
export function parseYaml(text) {
  const lines = _scan(text);
  if (lines.length === 0) return null;
  const [value, next] = _block(lines, 0, lines[0].indent);
  if (next < lines.length) {
    throw new Error(`YAML 第 ${lines[next].line} 行：缩进对不上（多出来的内容）`);
  }
  return value;
}

// ---------------------------------------------------------------- scanning

/**
 * Strips the comment of a line, keeping the `#` of a quoted string.
 * @param {string} s
 * @returns {string}
 */
function _stripComment(s) {
  let quote = null;
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (quote) {
      if (c === quote) quote = null;
      continue;
    }
    if (c === '"' || c === "'") { quote = c; continue; }
    if (c === '#' && (i === 0 || /\s/.test(s[i - 1]))) return s.slice(0, i);
  }
  return s;
}

/**
 * Turns the text into a list of { indent, content, line }.
 * @param {string} text
 * @returns {Array<{indent:number, content:string, line:number}>}
 */
function _scan(text) {
  const out = [];
  const raw = text.split(/\r?\n/);
  for (let i = 0; i < raw.length; i++) {
    if (raw[i].includes('\t')) {
      throw new Error(`YAML 第 ${i + 1} 行：不能用制表符缩进`);
    }
    const stripped = _stripComment(raw[i]).replace(/\s+$/, '');
    if (stripped.trim() === '') continue;
    const trimmed = stripped.trim();
    if (trimmed === '---' || trimmed === '...') continue;
    const indent = stripped.length - stripped.trimStart().length;
    out.push({ indent, content: trimmed, line: i + 1 });
  }
  return out;
}

// ---------------------------------------------------------------- blocks

/**
 * Parses a block (a map or a sequence) at the given indentation.
 * @returns {[any, number]} the value and the index of the first line left
 */
function _block(lines, i, indent) {
  if (i >= lines.length) return [null, i];
  if (_isSeqItem(lines[i].content)) return _seq(lines, i, indent);
  return _map(lines, i, indent);
}

function _isSeqItem(content) {
  return content === '-' || content.startsWith('- ');
}

/**
 * Parses a block map: "key: value" lines at the given indentation.
 */
function _map(lines, i, indent) {
  const out = {};
  while (i < lines.length && lines[i].indent === indent && !_isSeqItem(lines[i].content)) {
    const { content, line } = lines[i];
    const kv = _splitKey(content, line);
    const key = _key(kv.key, line);
    if (Object.prototype.hasOwnProperty.call(out, key)) {
      throw new Error(`YAML 第 ${line} 行：键 "${key}" 重复了`);
    }
    if (kv.rest === '') {
      if (i + 1 < lines.length && lines[i + 1].indent > indent) {
        const [value, next] = _block(lines, i + 1, lines[i + 1].indent);
        out[key] = value;
        i = next;
      } else {
        out[key] = null;
        i += 1;
      }
    } else {
      out[key] = _scalar(kv.rest, line);
      i += 1;
    }
  }
  return [out, i];
}

/**
 * Parses a block sequence: "- item" lines at the given indentation.
 */
function _seq(lines, i, indent) {
  const out = [];
  while (i < lines.length && lines[i].indent === indent && _isSeqItem(lines[i].content)) {
    const { content, line } = lines[i];
    const rest = content === '-' ? '' : content.slice(1).trim();
    if (rest === '') {
      if (i + 1 < lines.length && lines[i + 1].indent > indent) {
        const [value, next] = _block(lines, i + 1, lines[i + 1].indent);
        out.push(value);
        i = next;
      } else {
        out.push(null);
        i += 1;
      }
      continue;
    }
    if (_hasTopLevelColon(rest)) {
      // "- key: value" — the item is a map whose first key sits on this line.
      // The rest of the map follows at the column the key starts at.
      const childIndent = indent + content.indexOf(rest);
      lines[i] = { indent: childIndent, content: rest, line };
      const [value, next] = _map(lines, i, childIndent);
      out.push(value);
      i = next;
      continue;
    }
    out.push(_scalar(rest, line));
    i += 1;
  }
  return [out, i];
}

// ---------------------------------------------------------------- scalars

/**
 * Splits "key: value" at the first top level colon.
 */
function _splitKey(content, line) {
  let quote = null;
  let depth = 0;
  for (let i = 0; i < content.length; i++) {
    const c = content[i];
    if (quote) { if (c === quote) quote = null; continue; }
    if (c === '"' || c === "'") { quote = c; continue; }
    if (c === '{' || c === '[') { depth++; continue; }
    if (c === '}' || c === ']') { depth--; continue; }
    if (c === ':' && depth === 0 && (i + 1 >= content.length || content[i + 1] === ' ')) {
      return { key: content.slice(0, i).trim(), rest: content.slice(i + 1).trim() };
    }
  }
  throw new Error(`YAML 第 ${line} 行：不是「键: 值」的形式`);
}

function _hasTopLevelColon(text) {
  try {
    _splitKey(text, 0);
    return true;
  } catch {
    return false;
  }
}

function _key(raw, line) {
  const k = raw.trim();
  if (k.startsWith('"') || k.startsWith("'")) return _quoted(k, k[0], line);
  if (k === '') throw new Error(`YAML 第 ${line} 行：键是空的`);
  return k;
}

function _scalar(text, line) {
  const t = text.trim();
  if (t.startsWith('{')) return _flowMap(t, line);
  if (t.startsWith('[')) return _flowSeq(t, line);
  if (t.startsWith('"') || t.startsWith("'")) return _quoted(t, t[0], line);
  if (t === 'true' || t === 'True' || t === 'yes') return true;
  if (t === 'false' || t === 'False' || t === 'no') return false;
  if (t === 'null' || t === '~' || t === '') return null;
  if (/^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$/.test(t)) return Number(t);
  if (t.startsWith('&') || t.startsWith('*') || t.startsWith('!')) {
    throw new Error(`YAML 第 ${line} 行：锚点、别名和标签不支持`);
  }
  return t;
}

function _quoted(text, q, line) {
  let out = '';
  for (let i = 1; i < text.length; i++) {
    const c = text[i];
    if (c === '\\' && q === '"') {
      const next = text[++i];
      if (next === 'n') out += '\n';
      else if (next === 't') out += '\t';
      else out += next;
      continue;
    }
    if (c === q) {
      if (q === "'" && text[i + 1] === "'") { out += "'"; i++; continue; }
      return out;
    }
    out += c;
  }
  throw new Error(`YAML 第 ${line} 行：引号没闭上`);
}

function _flowMap(text, line) {
  const end = text.lastIndexOf('}');
  if (end < 0) throw new Error(`YAML 第 ${line} 行：花括号没闭上`);
  const out = {};
  for (const part of _splitFlow(text.slice(1, end), line)) {
    const kv = _splitKey(part.trim(), line);
    out[_key(kv.key, line)] = _scalar(kv.rest, line);
  }
  return out;
}

function _flowSeq(text, line) {
  const end = text.lastIndexOf(']');
  if (end < 0) throw new Error(`YAML 第 ${line} 行：方括号没闭上`);
  return _splitFlow(text.slice(1, end), line).map((p) => _scalar(p.trim(), line));
}

/**
 * Splits a flow collection on the commas that are not nested.
 */
function _splitFlow(text, line) {
  const parts = [];
  let depth = 0;
  let quote = null;
  let start = 0;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quote) { if (c === quote) quote = null; continue; }
    if (c === '"' || c === "'") { quote = c; continue; }
    if (c === '{' || c === '[') { depth++; continue; }
    if (c === '}' || c === ']') { depth--; continue; }
    if (c === ',' && depth === 0) { parts.push(text.slice(start, i)); start = i + 1; }
  }
  const last = text.slice(start);
  if (last.trim() !== '') parts.push(last);
  return parts;
}
