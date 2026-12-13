import fs from 'node:fs';
import path from 'node:path';
import { COLORING_PAGE_NAMES } from '../src/data/catalog';

const root = 'ios/LittleColorsPackage';
const resources = `${root}/Sources/LittleColorsFeature/Bundled`;
const fixtures = `${root}/Tests/LittleColorsFeatureTests/Fixtures`;
const checking = process.argv.includes('--check');
const expected = new Map<string, Buffer>();
for (const name of ['pages.json', 'lessons.json', 'illustrations.json']) {
  expected.set(`${resources}/${name}`, fs.readFileSync(`src/data/${name}`));
}
expected.set(`${resources}/catalog.json`, Buffer.from(JSON.stringify(COLORING_PAGE_NAMES, null, 2) + '\n'));
expected.set(`${resources}/NOTICE`, fs.readFileSync('NOTICE'));
function copyTree(source: string, destination: string) {
  for (const entry of fs.readdirSync(source, { withFileTypes: true })) {
    const from = path.join(source, entry.name), to = path.join(destination, entry.name);
    if (entry.isDirectory()) copyTree(from, to);
    else if (entry.isFile()) expected.set(to, fs.readFileSync(from));
    else throw new Error(`Unsupported resource: ${from}`);
  }
}
copyTree('public/audio', `${resources}/audio`);
copyTree('public/credits', `${resources}/credits`);
expected.set(`${fixtures}/paint-plan-reference.json`, fs.readFileSync('app/src/test/resources/paint-plan-reference.json'));
const stale: string[] = [];
for (const [destination, bytes] of expected) {
  if (fs.existsSync(destination) && fs.readFileSync(destination).equals(bytes)) continue;
  if (checking) stale.push(destination);
  else {
    fs.mkdirSync(path.dirname(destination), { recursive: true });
    fs.writeFileSync(destination, bytes);
  }
}
if (stale.length) throw new Error(`Stale or missing iOS resources:\n${stale.join('\n')}`);
console.log(`${checking ? 'Verified' : 'Synchronized'} ${expected.size} iOS resources`);
