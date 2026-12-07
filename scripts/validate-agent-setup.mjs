#!/usr/bin/env node
// Standalone validator. Uses only node builtins so it survives removal of the CLI.
import { existsSync, lstatSync, readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { join } from 'node:path';

const root = process.cwd();
const errors = [];
const warnings = [];
const fail = (message) => errors.push(`error: ${message}`);
const warn = (message) => warnings.push(`warn: ${message}`);
const read = (path) => (existsSync(join(root, path)) ? readFileSync(join(root, path), 'utf8') : null);

let manifest = null;
try {
  manifest = JSON.parse(read('.agent-setup-manifest.json') ?? 'null');
  if (!manifest) fail('missing .agent-setup-manifest.json');
} catch {
  fail('manifest is not valid JSON');
}

for (const path of ['AGENTS.md', 'scripts/validate-agent-setup.mjs']) {
  if (!existsSync(join(root, path))) fail(`missing required file ${path}`);
}

const skills = manifest?.skills ?? [];
if (skills.length < 2) fail('fewer than two skills in the manifest');
const ids = new Set();
for (const skill of skills) {
  if (ids.has(skill.id)) fail(`duplicate skill id ${skill.id}`);
  ids.add(skill.id);
  const skillMd = read(`${skill.path}/SKILL.md`);
  if (skillMd === null) { fail(`missing ${skill.path}/SKILL.md`); continue; }
  const match = skillMd.match(/^---\nname: ([a-z0-9-]+)\ndescription: Use when .+\n---\n/);
  if (!match) fail(`bad frontmatter in ${skill.path}/SKILL.md`);
  else if (match[1] !== skill.id) fail(`skill id mismatch in ${skill.path}`);
  for (const ref of [...skillMd.matchAll(/\]\((references\/[^)]+)\)/g)].map((m) => m[1])) {
    if (!existsSync(join(root, skill.path, ref))) fail(`missing reference ${skill.path}/${ref}`);
  }
}

const reviewer = read('.opencode/agents/reviewer.md');
if (reviewer) {
  if (!/action: edit[\s\S]*?effect: deny/.test(reviewer)) fail('reviewer is not read-only (edit)');
  if (!/action: shell[\s\S]*?effect: deny/.test(reviewer)) fail('reviewer is not read-only (shell)');
}

const secretPatterns = [/ghp_[A-Za-z0-9]{30,}/, /sk-ant-[A-Za-z0-9_-]{20,}/, /AKIA[0-9A-Z]{16}/, /-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/];
for (const file of manifest?.files ?? []) {
  if (!existsSync(join(root, file.path))) { warn(`manifest file missing: ${file.path}`); continue; }
  const text = read(file.path);
  if (text && secretPatterns.some((pattern) => pattern.test(text))) fail(`secret pattern in ${file.path}`);
  if (file.hash?.startsWith('sha256:') && file.kind === 'file') {
    const actual = createHash('sha256').update(text ?? '').digest('hex');
    if (actual !== file.hash.slice(7)) warn(`hash differs for ${file.path}`);
  }
}

for (const link of manifest?.symlinks ?? []) {
  const abs = join(root, link.path);
  if (!existsSync(abs) && !lstatSyncSafe(abs)) warn(`missing symlink ${link.path}`);
}

for (const message of warnings) console.log(message);
for (const message of errors) console.log(message);
if (errors.length) process.exit(1);
console.log('ok: agent setup is valid');
process.exit(0);

function lstatSyncSafe(path) {
  try { return lstatSync(path).isSymbolicLink(); } catch { return false; }
}
