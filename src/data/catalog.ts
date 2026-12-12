import pagesJson from './pages.json';
import lessonsJson from './lessons.json';
import illustrationsJson from './illustrations.json';
import {
  androidHexToCss,
  parseVectorPath,
  SampledPath,
} from '../utils/pathMath';
import { LearningBookId } from '../utils/preferences';

export interface ColoredPath {
  color: string;
  rawColor: string;
  path: SampledPath;
}

export interface Swatch {
  name: string;
  color: string;
}

export interface Picture {
  name: string;
  regions: SampledPath[];
  outlines: SampledPath[];
  swatches: Swatch[];
  previewColors: string[];
  marks: ColoredPath[];
}

export interface LearningLesson {
  book: LearningBookId;
  symbol: string;
  caption: string;
  revealCaption: string;
  illustration: Picture;
  count: number;
  strokes: SampledPath[];
  introAudio: string;
  revealAudio: string;
}

// Exact ordered catalog of all 100 coloring pages from ColoringPages.kt
export const COLORING_PAGE_NAMES: readonly string[] = [
  'Balloon',
  'Apple',
  'Sailboat',
  'Moon',
  'Sunshine',
  'Kite',
  'Little House',
  'Pear',
  'Water Drop',
  'Shooting Star',
  'Carrot',
  'Peas',
  'Cherries',
  'Pineapple',
  'Strawberry',
  'Orange Slice',
  'Radish',
  'Mushroom',
  'Ice Pop',
  'Ice Cream',
  'Cupcake',
  'Pizza Slice',
  'Cookie',
  'Birthday Cake',
  'Tea Cup',
  'Lemonade',
  'Jam Jar',
  'Picnic Basket',
  'Frying Pan',
  'Fork',
  'Teapot',
  'Fish',
  'Whale',
  'Jellyfish',
  'Turtle',
  'Crab',
  'Seahorse',
  'Starfish',
  'Snail',
  'Butterfly',
  'Ladybird',
  'Bee',
  'Dragonfly',
  'Caterpillar',
  'Rabbit',
  'Bear',
  'Fox',
  'Cat',
  'Dog',
  'Mouse',
  'Owl',
  'Duck',
  'Frog',
  'Elephant',
  'Lion',
  'Penguin Chick',
  'Pine Tree',
  'Oak Tree',
  'Tulip',
  'Daisy',
  'Cactus',
  'Acorn',
  'Leaf',
  'Mountain',
  'Island',
  'Snowman',
  'Cloud',
  'Thunderstorm',
  'Snowflake',
  'Volcano',
  'Planet',
  'Rocket',
  'Robot',
  'Train',
  'Bus',
  'Truck',
  'Airplane',
  'Helicopter',
  'Submarine',
  'Hot Air Balloon',
  'Tractor',
  'Lighthouse',
  'Tent',
  'Castle',
  'Windmill',
  'Umbrella',
  'Rain Boot',
  'Mitten',
  'Beanie',
  'Bow Tie',
  'Backpack',
  'Drum',
  'Guitar',
  'Bell',
  'Toy Blocks',
  'Camera',
  'Clock',
  'Treasure Chest',
  'Crown',
  'Celebration Cake',
];

type RawPage = {
  regions: [string, string][];
  marks: [string, string][];
  palette: [string, string][];
};

const rawPages = pagesJson as unknown as Record<string, RawPage>;
const rawIllustrations = illustrationsJson as unknown as Record<string, [string, string][]>;
const rawLessons = lessonsJson as unknown as Record<
  string,
  [string, string, string, string[]][]
>;

function readColoredPaths(items: [string, string][]): ColoredPath[] {
  return items.map(([rawColor, d]) => ({
    rawColor,
    color: androidHexToCss(rawColor),
    path: parseVectorPath(d),
  }));
}

let cachedPictures: Picture[] | null = null;

export function getPictures(): Picture[] {
  if (cachedPictures) return cachedPictures;
  cachedPictures = COLORING_PAGE_NAMES.map((name) => {
    const page = rawPages[name];
    if (!page) {
      throw new Error(`Missing artwork data for coloring page: ${name}`);
    }
    const regions = readColoredPaths(page.regions);
    const marks = readColoredPaths(page.marks);
    const swatches: Swatch[] = page.palette.map(([swatchName, hex]) => ({
      name: swatchName,
      color: androidHexToCss(hex),
    }));
    const regionPaths = regions.map((r) => r.path);
    return {
      name,
      regions: regionPaths,
      outlines: regionPaths,
      swatches,
      previewColors: regions.map((r) => r.color),
      marks,
    };
  });
  return cachedPictures;
}

let cachedLearningBooks: Record<LearningBookId, LearningLesson[]> | null = null;

export function getLearningBooks(): Record<LearningBookId, LearningLesson[]> {
  if (cachedLearningBooks) return cachedLearningBooks;

  const picturesByName = new Map<string, Picture>();
  for (const pic of getPictures()) {
    picturesByName.set(pic.name, pic);
  }
  for (const [name, layers] of Object.entries(rawIllustrations)) {
    const colored = readColoredPaths(layers);
    const paths = colored.map((c) => c.path);
    picturesByName.set(name, {
      name,
      regions: paths,
      outlines: paths,
      swatches: [],
      previewColors: colored.map((c) => c.color),
      marks: [],
    });
  }

  const buildBook = (book: LearningBookId): LearningLesson[] => {
    const rows = rawLessons[book] ?? [];
    return rows.map(([symbol, caption, illustrationName, guides]) => {
      const illustration = picturesByName.get(illustrationName);
      if (!illustration) {
        throw new Error(`Missing learning illustration: ${illustrationName}`);
      }
      const lower = symbol.toLowerCase();
      const base =
        (typeof import.meta !== 'undefined' &&
          (import.meta as unknown as { env?: { BASE_URL?: string } }).env?.BASE_URL) ||
        '/';
      const prefix = base.endsWith('/') ? base : `${base}/`;
      return {
        book,
        symbol,
        caption,
        revealCaption: book === LearningBookId.ABC ? `${symbol} ${lower} · ${caption}` : caption,
        illustration,
        count: book === LearningBookId.ABC ? 1 : parseInt(symbol, 10),
        strokes: guides.map((g) => parseVectorPath(g)),
        introAudio: `${prefix}audio/learning/speech/${book}_${lower}_intro.wav`,
        revealAudio: `${prefix}audio/learning/speech/${book}_${lower}_reveal.wav`,
      };
    });
  };

  cachedLearningBooks = {
    [LearningBookId.ABC]: buildBook(LearningBookId.ABC),
    [LearningBookId.NUMBERS]: buildBook(LearningBookId.NUMBERS),
  };
  return cachedLearningBooks;
}
