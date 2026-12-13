import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {
  androidHexToCss,
  buildPaintPlan,
  colorLuminance,
  computePaintLanes,
  FillDistance,
  FILL_TILT,
  getPosTanAt,
  getSubPathPoints,
  INK_HEX,
  isPointInSampledPath,
  orientClosedLoop,
  parseVectorPath,
  samplePaintPlan,
  shouldAutoContinueColor,
  skewSampledPath,
  zigzagPoint,
  TargetCoverage,
} from './pathMath';

test('target coverage accepts far-end entry and reversal without crediting stationary, distant or repeated input', () => {
  const coverage = new TargetCoverage([{ from: { x: 0, y: 0 }, to: { x: 200, y: 0 } }], 20);
  assert.equal(coverage.mark({ x: 180, y: 0 }, { x: 180, y: 0 }), false);
  assert.equal(coverage.mark({ x: 180, y: 80 }, { x: 160, y: 80 }), false);
  assert.equal(coverage.progress, 0);
  assert.equal(coverage.mark({ x: 190, y: 10 }, { x: 160, y: 10 }), true);
  assert.ok(coverage.progress > 0 && coverage.progress < 0.5);
  assert.equal(coverage.cells[0].covered, false);
  assert.equal(coverage.cells.at(-1)?.covered, true);
  const progress = coverage.progress;
  for (let i = 0; i < 20; i++) coverage.mark({ x: 160, y: 10 }, { x: 190, y: 10 });
  assert.equal(coverage.progress, progress);
  assert.equal(coverage.complete, false);
  coverage.mark({ x: 160, y: 0 }, { x: 0, y: 0 });
  assert.equal(coverage.complete, true);
});

test('target coverage keeps disconnected pockets separate and completes at 90 percent unique length', () => {
  const coverage = new TargetCoverage([
    { from: { x: 0, y: 0 }, to: { x: 100, y: 0 } },
    { from: { x: 0, y: 100 }, to: { x: 100, y: 100 } },
  ], 2);
  coverage.mark({ x: 0, y: 100 }, { x: 100, y: 100 });
  assert.equal(coverage.progress, 0.5);
  assert.equal(coverage.cells.some(cell => cell.covered && cell.from.y === 0), false);
  coverage.mark({ x: 0, y: 0 }, { x: 74, y: 0 });
  assert.equal(coverage.progress, 0.88);
  assert.equal(coverage.complete, false);
  coverage.mark({ x: 74, y: 0 }, { x: 78, y: 0 });
  assert.equal(coverage.progress, 0.9);
  assert.equal(coverage.complete, true);
});

test('androidHexToCss converts #AARRGGBB to rgba and normalizes #RRGGBB case', () => {
  assert.equal(androidHexToCss('#ee8093'), '#ee8093');
  assert.equal(androidHexToCss('#BE1931'), '#be1931');
  assert.equal(androidHexToCss('#87bb1a34'), 'rgba(187, 26, 52, 0.529)');
  assert.equal(androidHexToCss('#99fff0dc'), 'rgba(255, 240, 220, 0.6)');
});

test('colorLuminance distinguishes light and dark swatches', () => {
  assert.ok(colorLuminance('#ffffff') > 0.99);
  assert.ok(colorLuminance(INK_HEX) < 0.1);
  assert.ok(colorLuminance('#ffda63') > 0.38);
  assert.ok(colorLuminance('#655099') < 0.38);
});

test('parseVectorPath measures straight line length and midpoint accurately', () => {
  const line = parseVectorPath('M 10 20 L 110 20');
  assert.ok(Math.abs(line.totalLength - 100) < 0.01);
  const mid = getPosTanAt(line, 50);
  assert.ok(Math.abs(mid.x - 60) < 0.01);
  assert.ok(Math.abs(mid.y - 20) < 0.01);
  assert.ok(Math.abs(mid.tx - 1) < 0.01);

  const sub = getSubPathPoints(line, 40);
  assert.equal(sub.length, 1);
  assert.ok(Math.abs(sub[0][sub[0].length - 1].x - 50) < 0.01);
});

test('computePaintLanes finds horizontal extents strictly inside a closed square', () => {
  const square = parseVectorPath('M 100 100 L 200 100 L 200 190 L 100 190 Z');
  const lanes = computePaintLanes(square);
  assert.equal(lanes.length, 5); // ceil(90 / 18) = 5
  for (const lane of lanes) {
    assert.ok(Math.abs(lane.left - 100) < 0.5);
    assert.ok(Math.abs(lane.right - 200) < 0.5);
  }
});

test('FillDistance round-trips progress and distance monotonically', () => {
  const square = parseVectorPath('M 80 80 L 220 80 L 220 200 L 80 200 Z');
  const skewed = skewSampledPath(square, -FILL_TILT);
  const lanes = computePaintLanes(skewed);
  const fd = new FillDistance(lanes, skewed.bounds.height / lanes.length, FILL_TILT);

  assert.ok(fd.length > 0);
  let prev = -1;
  for (let p = 0; p <= 1.0001; p += 0.1) {
    const clamped = Math.min(1, p);
    const d = fd.at(clamped);
    assert.ok(d >= prev, 'distance must be non-decreasing');
    prev = d;
    const back = fd.progressAt(d);
    assert.ok(Math.abs(back - clamped) < 0.01, `expected ${clamped}, got ${back}`);
  }

  const startPt = zigzagPoint(lanes, skewed.bounds, 0);
  assert.ok(Math.abs(startPt.x - lanes[0].left) < 0.01);
});

test('orientClosedLoop starts near entry point and follows swipe direction', () => {
  const oval = parseVectorPath('M 215 54 C 135 54 135 246 215 246 C 295 246 295 54 215 54 Z');
  assert.equal(oval.isClosed, true);
  // Enter near the bottom of the oval (215, 246) and swipe right (230, 246)
  const oriented = orientClosedLoop(oval, 215, 246, 230, 246, 54);
  assert.ok(oriented !== null);
  if (!oriented) return;
  const start = getPosTanAt(oriented, 0);
  assert.ok(Math.hypot(start.x - 215, start.y - 246) < 4);
  const after = getPosTanAt(oriented, 10);
  assert.ok(after.x > start.x, 'loop should advance rightward along swipe direction');
});

test('buildPaintPlan keeps every crayon position strictly inside a concave U-shape', () => {
  // Concave U-shape with a big empty gap in the center [110..210, 40..190]
  const uShape = parseVectorPath(
    'M 60 40 L 110 40 L 110 190 L 210 190 L 210 40 L 260 40 L 260 250 L 60 250 Z',
  );
  const plan = buildPaintPlan(uShape);
  assert.ok(plan.segments.length > 0);
  assert.ok(plan.pocketEnds.length >= 2, 'U-shape should split prongs into separate pockets');

  for (let d = 0; d <= plan.totalLength; d += 3) {
    const pt = samplePaintPlan(plan, d);
    assert.ok(
      isPointInSampledPath(uShape, pt.x, pt.y),
      `Point (${pt.x.toFixed(1)}, ${pt.y.toFixed(1)}) at d=${d} wandered outside U-shape`,
    );
  }
});

test('buildPaintPlan subtracts upper occluding regions so pen skips covered interior', () => {
  const outer = parseVectorPath('M 40 40 L 280 40 L 280 260 L 40 260 Z');
  const innerHole = parseVectorPath('M 100 90 L 220 90 L 220 210 L 100 210 Z');
  const plan = buildPaintPlan(outer, [innerHole]);
  assert.ok(plan.segments.length > 0);

  let pointsInHoleCenter = 0;
  for (let d = 0; d <= plan.totalLength; d += 4) {
    const pt = samplePaintPlan(plan, d);
    assert.ok(isPointInSampledPath(outer, pt.x, pt.y), 'must remain inside outer box');
    // Verify pencil does not travel deep inside the occluded inner square
    if (pt.x > 106 && pt.x < 214 && pt.y > 96 && pt.y < 204) {
      pointsInHoleCenter++;
    }
  }
  assert.equal(pointsInHoleCenter, 0, 'crayon must not color inside occluded upper region');
});

test('all 100 coloring pages generate valid strictly-inside PaintFillPlans with no buried layers', () => {
  const raw = JSON.parse(fs.readFileSync('src/data/pages.json', 'utf8')) as Record<
    string,
    { regions: [string, string][]; marks: [string, string][]; palette: [string, string][] }
  >;
  const pageNames = Object.keys(raw);
  assert.equal(pageNames.length, 100);

  let totalRegionsChecked = 0;
  let totalSamplesChecked = 0;
  let outsideSamples = 0;

  for (const name of pageNames) {
    const regions = raw[name].regions.map(([, d]) => parseVectorPath(d));
    for (let i = 0; i < regions.length; i++) {
      totalRegionsChecked++;
      const plan = buildPaintPlan(regions[i], regions.slice(i + 1));
      assert.ok(plan.segments.length > 0, `${name} region ${i} must have paint segments`);
      assert.ok(plan.totalLength > 0.5, `${name} region ${i} must have visible unoccluded travel`);
      const step = Math.max(8, plan.totalLength / 25);
      for (let d = 0; d <= plan.totalLength; d += step) {
        const pt = samplePaintPlan(plan, d);
        totalSamplesChecked++;
        if (!isPointInSampledPath(regions[i], pt.x, pt.y)) {
          outsideSamples++;
        }
      }
    }
  }

  assert.ok(totalRegionsChecked >= 300);
  assert.ok(totalSamplesChecked > 5000);
  assert.equal(outsideSamples, 0, 'Every crayon sample across all 100 pages must stay inside its region');
});

test('shouldAutoContinueColor skips color picker only when next region shares the same recommended color', () => {
  const colors = ['#31373d', '#dd2e44', '#DD2E44', '#ffbf46'];
  // Finished region 0 (#31373d), next is region 1 (#dd2e44) -> different -> show picker
  assert.equal(shouldAutoContinueColor(colors, 0), false);
  // Finished region 1 (#dd2e44), next is region 2 (#DD2E44) -> same (case-insensitive) -> skip picker
  assert.equal(shouldAutoContinueColor(colors, 1), true);
  // Finished region 2 (#DD2E44), next is region 3 (#ffbf46) -> different -> show picker
  assert.equal(shouldAutoContinueColor(colors, 2), false);
  // Finished last region 3 -> no next region -> false
  assert.equal(shouldAutoContinueColor(colors, 3), false);
  // Out-of-bounds guards
  assert.equal(shouldAutoContinueColor(colors, -1), false);
  assert.equal(shouldAutoContinueColor([], 0), false);

  // Verify real multi-region catalog pages (e.g. Ladybird, Peas) trigger auto-continue
  const raw = JSON.parse(fs.readFileSync('src/data/pages.json', 'utf8')) as Record<
    string,
    { regions: [string, string][] }
  >;
  const ladybirdColors = raw['Ladybird'].regions.map(([c]) => c);
  assert.equal(shouldAutoContinueColor(ladybirdColors, 0), false);
  assert.equal(shouldAutoContinueColor(ladybirdColors, 1), true);
  const peasColors = raw['Peas'].regions.map(([c]) => c);
  assert.equal(shouldAutoContinueColor(peasColors, 1), true);
});

