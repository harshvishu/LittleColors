import { GalleryItem, sortGalleryItemsNewestFirst } from './galleryLogic';

const DB_NAME = 'little-colors-gallery';
const DB_VERSION = 1;
const STORE_NAME = 'artworks';

let memoryFallback: GalleryItem[] = [];

function openGalleryDb(): Promise<IDBDatabase | null> {
  if (typeof indexedDB === 'undefined') {
    return Promise.resolve(null);
  }
  return new Promise((resolve) => {
    try {
      const req = indexedDB.open(DB_NAME, DB_VERSION);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(STORE_NAME)) {
          db.createObjectStore(STORE_NAME, { keyPath: 'id' });
        }
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => resolve(null);
    } catch {
      resolve(null);
    }
  });
}

export async function listGalleryItems(): Promise<GalleryItem[]> {
  const db = await openGalleryDb();
  if (!db) return sortGalleryItemsNewestFirst(memoryFallback);

  return new Promise((resolve) => {
    try {
      const tx = db.transaction(STORE_NAME, 'readonly');
      const store = tx.objectStore(STORE_NAME);
      const req = store.getAll();
      req.onsuccess = () => {
        const items = (req.result as GalleryItem[]) ?? [];
        resolve(sortGalleryItemsNewestFirst(items));
      };
      req.onerror = () => resolve(sortGalleryItemsNewestFirst(memoryFallback));
    } catch {
      resolve(sortGalleryItemsNewestFirst(memoryFallback));
    }
  });
}

export async function saveGalleryItem(item: GalleryItem): Promise<void> {
  // Always update in-memory mirror first so rapid reads stay consistent
  const existingIdx = memoryFallback.findIndex((x) => x.id === item.id);
  if (existingIdx >= 0) {
    memoryFallback[existingIdx] = item;
  } else {
    memoryFallback = [item, ...memoryFallback];
  }

  const db = await openGalleryDb();
  if (!db) return;

  return new Promise((resolve) => {
    try {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      tx.objectStore(STORE_NAME).put(item);
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
    } catch {
      resolve();
    }
  });
}

export async function deleteGalleryItem(id: string): Promise<void> {
  memoryFallback = memoryFallback.filter((x) => x.id !== id);
  const db = await openGalleryDb();
  if (!db) return;

  return new Promise((resolve) => {
    try {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      tx.objectStore(STORE_NAME).delete(id);
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
    } catch {
      resolve();
    }
  });
}
