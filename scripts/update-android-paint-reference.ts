import fs from 'node:fs';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { buildPaintPlan, parseVectorPath, samplePaintPlan } from '../src/utils/pathMath';

const referenceCommit = 'ac1b44448b60dace2671119a53afc462e3935252';
for (const path of ['src/utils/pathMath.ts', 'src/data/pages.json']) {
  const pinned = execFileSync('git', ['show', `${referenceCommit}:${path}`]);
  if (!pinned.equals(fs.readFileSync(path))) {
    throw new Error(`${path} differs from ${referenceCommit}; deliberately retarget the reference before regenerating`);
  }
}
const pages = JSON.parse(fs.readFileSync('src/data/pages.json', 'utf8')) as Record<
  string, { regions: [string, string][] }
>;
const fractions = [0, 0.1, 0.25, 0.5, 0.75, 0.9, 1];
const regions = Object.entries(pages).flatMap(([page, value]) => {
  const paths = value.regions.map(([, raw]) => parseVectorPath(raw));
  return paths.map((path, region) => {
    const plan = buildPaintPlan(path, paths.slice(region + 1));
    return {
      page, region, length: plan.totalLength, pocketEnds: plan.pocketEnds,
      samples: fractions.map((fraction) => {
        const distance = plan.totalLength * fraction;
        return { fraction, ...samplePaintPlan(plan, distance) };
      }),
    };
  });
});
const digest = (path: string) =>
  crypto.createHash('sha256').update(fs.readFileSync(path)).digest('hex');
const output = 'app/src/test/resources/paint-plan-reference.json';
fs.mkdirSync('app/src/test/resources', { recursive: true });
fs.writeFileSync(output, JSON.stringify({
  referenceCommit,
  geometrySha256: digest('src/utils/pathMath.ts'),
  artworkSha256: digest('src/data/pages.json'),
  regions,
}, null, 2) + '\n');
console.log(`Wrote ${regions.length} pinned web paint plans to ${output}`);
