#!/usr/bin/env node
/**
 * Fail if Centers / internal jargon appears on Protocol public surfaces.
 *
 * Shipped integrator surfaces must not mention SPEC-/INIT-/EXP- IDs, remint Waves,
 * finding labels (F1–F4 as SPEC companions), private npm scopes, or sibling product
 * repo names. Centers metal stays in DevCenter / BizCenter / WorkerOS.
 *
 * Run: npm run lint:public-jargon
 * Wired into: validate:official-addresses (CI) and husky pre-commit.
 */

const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');

/** Patterns banned on public Protocol surfaces (case-sensitive unless noted). */
const BANNED = [
  // Any Centers-style SPEC token (SPEC-2026-0118, SPEC-0118, SPEC-XXX, …).
  { id: 'centers-spec', re: /\bSPEC-[A-Za-z0-9_-]+\b/ },
  { id: 'centers-init', re: /\bINIT-20\d{2}-\d{4}\b/ },
  { id: 'centers-exp', re: /\bEXP-20\d{2}-\d{4}\b/ },
  { id: 'remint-wave', re: /\bWave\s+[ABC]\b/ },
  // Remint finding labels as written in Centers (e.g. "F3)", "F4 /", "F2 —"), not bare letters.
  { id: 'finding-label', re: /\bF[1-4](?=\s*[):,/—-]|\s+overlay|\s+gas)/ },
  { id: 'private-npm', re: /@practicalparticle\b/ },
  { id: 'sibling-ui', re: /\bblox-ui-components\b/i },
  { id: 'sibling-extended', re: /\bBloxchain-ExtendedSDK\b|\bextended[- ]sdk\b/i },
  { id: 'sibling-saas', re: /\bBloxchain-SaaS-App\b|\bBloxchain-SaaS\b/ },
  { id: 'console-product', re: /\bConsole Lab\b|\bstage-internal\b/ },
  { id: 'centers-repos', re: /\bDevCenter\b|\bBizCenter\b|\bResearchCenter\b|\bWorkerOS\b/ },
];

/** Paths relative to repo root that must stay clean. */
const SURFACE_FILES = [
  'official-deployed-addresses.json',
  'package/official-deployed-addresses.json',
  'package/CHANGELOG.md',
  'README.md',
  'sdk/typescript/README.md',
  'sdk/typescript/CHANGELOG.md',
];

const SURFACE_DIRS = [
  // Entire docs tree (including docgen output under docs/core, docs/examples).
  { dir: 'docs', exts: ['.md'], skip: [] },
  {
    dir: 'sdk/typescript',
    exts: ['.ts', '.tsx', '.md'],
    skip: ['sdk/typescript/node_modules', 'sdk/typescript/dist'],
  },
  { dir: 'scripts', exts: ['.md'], skip: [] },
];

function shouldSkip(relPosix) {
  for (const rule of SURFACE_DIRS) {
    for (const s of rule.skip || []) {
      const norm = s.replace(/\\/g, '/');
      if (relPosix === norm || relPosix.startsWith(norm + '/')) return true;
    }
  }
  return false;
}

function walkDir(absDir, exts, out) {
  if (!fs.existsSync(absDir)) return;
  for (const entry of fs.readdirSync(absDir, { withFileTypes: true })) {
    const abs = path.join(absDir, entry.name);
    const rel = path.relative(ROOT, abs).replace(/\\/g, '/');
    if (shouldSkip(rel)) continue;
    if (entry.isDirectory()) {
      if (entry.name === 'node_modules' || entry.name === 'dist' || entry.name === '.git') continue;
      walkDir(abs, exts, out);
      continue;
    }
    if (exts.some((e) => entry.name.endsWith(e))) out.push(rel);
  }
}

function collectFiles() {
  const files = [...SURFACE_FILES];
  for (const { dir, exts } of SURFACE_DIRS) {
    walkDir(path.join(ROOT, dir), exts, files);
  }
  return [...new Set(files)].filter((rel) => fs.existsSync(path.join(ROOT, rel)));
}

function lineOf(text, index) {
  return text.slice(0, index).split(/\r?\n/).length;
}

function main() {
  const problems = [];
  for (const rel of collectFiles()) {
    const text = fs.readFileSync(path.join(ROOT, rel), 'utf8');
    for (const { id, re } of BANNED) {
      re.lastIndex = 0;
      let m;
      const flags = re.flags.includes('g') ? re.flags : re.flags + 'g';
      const global = new RegExp(re.source, flags);
      while ((m = global.exec(text)) !== null) {
        problems.push(`${rel}:${lineOf(text, m.index)}: banned (${id}) '${m[0]}'`);
      }
    }
  }

  if (problems.length) {
    console.error('Public jargon check failed — Centers / internal terms on Protocol public surfaces:\n');
    for (const p of problems) console.error(`  ${p}`);
    console.error(
      '\nKeep SPEC/INIT/EXP, Wave A/B/C, F1–F4, and sibling product names in Centers only.\n' +
        'Fix the notes/docs/SDK comments, then re-run: npm run lint:public-jargon',
    );
    process.exit(1);
  }

  console.log(`Public jargon check passed (${collectFiles().length} files).`);
}

main();
