import React, { useMemo, useState } from 'react';
import { downloadKeepsakePng, shareOrDownloadKeepsake } from '../canvas/captureKeepsake';
import { filterGalleryItems, GalleryFilter, GalleryItem } from '../utils/galleryLogic';

interface GalleryModalProps {
  items: GalleryItem[];
  autoSaveEnabled: boolean;
  onToggleAutoSave: () => void;
  onDeleteItem: (id: string) => void;
  onClose: () => void;
}

const FILTER_TABS: readonly { id: GalleryFilter; label: string }[] = [
  { id: 'all', label: 'All' },
  { id: 'coloring', label: 'Coloring' },
  { id: 'freehand', label: 'Freehand' },
  { id: 'learning', label: 'Learning' },
];

export const GalleryModal: React.FC<GalleryModalProps> = ({
  items,
  autoSaveEnabled,
  onToggleAutoSave,
  onDeleteItem,
  onClose,
}) => {
  const [filter, setFilter] = useState<GalleryFilter>('all');
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [confirmDeleteId, setConfirmDeleteId] = useState<string | null>(null);
  const [shareNote, setShareNote] = useState<string | null>(null);

  const filteredItems = useMemo(() => filterGalleryItems(items, filter), [items, filter]);
  const selectedItem = useMemo(
    () => items.find((item) => item.id === selectedId) ?? null,
    [items, selectedId],
  );

  const handleShare = async (item: GalleryItem) => {
    const result = await shareOrDownloadKeepsake(item);
    if (result === 'shared') {
      setShareNote('Shared keepsake!');
    } else if (result === 'downloaded') {
      setShareNote('Saved PNG for sharing!');
    }
    if (result !== 'cancelled') {
      window.setTimeout(() => setShareNote(null), 2400);
    }
  };

  const handleDownload = (item: GalleryItem) => {
    downloadKeepsakePng(item);
    setShareNote('Downloaded PNG!');
    window.setTimeout(() => setShareNote(null), 2400);
  };

  return (
    <div
      data-testid="gallery-modal"
      role="dialog"
      aria-modal="true"
      aria-labelledby="gallery-modal-title"
      className="fixed inset-0 z-50 bg-black/55 flex items-center justify-center p-3 sm:p-5"
      onClick={onClose}
    >
      <div
        className="lc-pop-in bg-[var(--lc-paper)] border-2 border-[var(--lc-border)] rounded-[28px] max-w-[960px] w-full max-h-[90vh] flex flex-col shadow-2xl overflow-hidden text-[var(--lc-ink)]"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <header className="px-4 sm:px-6 py-4 border-b-2 border-[var(--lc-divider)] flex flex-wrap items-center justify-between gap-3 shrink-0">
          <div className="min-w-0">
            <h2
              id="gallery-modal-title"
              className="text-[22px] sm:text-[26px] font-extrabold m-0 leading-tight"
            >
              Keepsake Gallery
            </h2>
            <p className="text-[13px] font-semibold text-[var(--lc-ink-muted)] m-0 mt-0.5">
              {items.length === 0
                ? 'Saved drawings stay privately on this device'
                : `${items.length} memorable ${items.length === 1 ? 'moment' : 'moments'} saved on this device`}
            </p>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            <button
              type="button"
              data-testid="gallery-autosave-toggle"
              aria-pressed={autoSaveEnabled}
              onClick={onToggleAutoSave}
              className={`lc-btn h-[42px] px-3.5 rounded-[14px] text-[13px] font-extrabold cursor-pointer border-0 flex items-center gap-1.5 ${
                autoSaveEnabled ? 'lc-btn-on' : 'lc-btn-soft opacity-80'
              }`}
            >
              <span aria-hidden="true">{autoSaveEnabled ? '✓' : '○'}</span>
              <span>{autoSaveEnabled ? 'Auto-save on' : 'Auto-save off'}</span>
            </button>

            <button
              type="button"
              data-testid="gallery-close-btn"
              aria-label="Close gallery"
              onClick={onClose}
              className="lc-btn lc-btn-primary h-[42px] px-4 rounded-[14px] text-[14px] font-extrabold cursor-pointer border-0"
            >
              Done
            </button>
          </div>
        </header>

        {/* Filter Bar + Feedback */}
        <div className="px-4 sm:px-6 py-3 border-b border-[var(--lc-divider)] flex flex-wrap items-center justify-between gap-2 shrink-0 bg-[var(--lc-well)]">
          <div className="flex items-center gap-1.5 flex-wrap" role="tablist" aria-label="Filter gallery">
            {FILTER_TABS.map((tab) => {
              const active = filter === tab.id;
              return (
                <button
                  key={tab.id}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => setFilter(tab.id)}
                  className={`lc-btn h-[36px] px-3.5 rounded-[12px] text-[13px] font-extrabold cursor-pointer border-0 ${
                    active ? 'lc-btn-primary' : 'lc-btn-soft'
                  }`}
                >
                  {tab.label}
                </button>
              );
            })}
          </div>

          {shareNote && (
            <span
              role="status"
              className="text-[13px] font-extrabold text-[var(--lc-on-fg)] bg-[var(--lc-on-bg)] px-3 py-1 rounded-[10px]"
            >
              {shareNote}
            </span>
          )}
        </div>

        {/* Body: Either Selected Lightbox Detail or Responsive Grid */}
        <div className="flex-1 min-h-0 overflow-y-auto p-4 sm:p-6">
          {selectedItem ? (
            <div className="flex flex-col gap-4">
              <div className="flex items-center justify-between gap-2">
                <button
                  type="button"
                  onClick={() => setSelectedId(null)}
                  className="lc-btn lc-btn-soft h-[40px] px-4 rounded-[14px] text-[14px] font-extrabold cursor-pointer border-0"
                >
                  ‹ All drawings
                </button>
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    data-testid="gallery-detail-share-btn"
                    onClick={() => void handleShare(selectedItem)}
                    className="lc-btn lc-btn-primary h-[40px] px-4 rounded-[14px] text-[14px] font-extrabold cursor-pointer border-0"
                  >
                    Share
                  </button>
                  <button
                    type="button"
                    data-testid="gallery-detail-download-btn"
                    onClick={() => handleDownload(selectedItem)}
                    className="lc-btn lc-btn-soft h-[40px] px-4 rounded-[14px] text-[14px] font-extrabold cursor-pointer border-0"
                  >
                    Download PNG
                  </button>
                </div>
              </div>

              <div className="w-full flex flex-col items-center gap-3">
                <img
                  src={selectedItem.dataUrl}
                  alt={`${selectedItem.title} keepsake`}
                  className="w-full max-w-[680px] rounded-[22px] border-2 border-[var(--lc-border)] shadow-md"
                />
                <div className="text-center">
                  <p className="text-[18px] font-extrabold m-0">{selectedItem.title}</p>
                  <p className="text-[13px] font-semibold text-[var(--lc-ink-muted)] m-0 mt-0.5">
                    {selectedItem.modeLabel} · {selectedItem.timestampLabel}
                  </p>
                </div>
              </div>
            </div>
          ) : filteredItems.length === 0 ? (
            <div className="py-12 px-4 flex flex-col items-center justify-center text-center gap-3">
              <div className="w-[72px] h-[72px] rounded-[22px] bg-[var(--lc-well)] border-2 border-[var(--lc-border)] flex items-center justify-center text-[34px]">
                📷
              </div>
              <h3 className="text-[20px] font-extrabold m-0">No keepsakes here yet</h3>
              <p className="text-[14px] font-semibold text-[var(--lc-ink-muted)] max-w-[400px] m-0 leading-relaxed">
                Tap the camera button anytime during play, finish a coloring page or lesson, or draw
                in Freehand mode to save timestamped moments here for sharing.
              </p>
            </div>
          ) : (
            <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-4">
              {filteredItems.map((item) => {
                const confirming = confirmDeleteId === item.id;
                return (
                  <article
                    key={item.id}
                    data-testid="gallery-card"
                    className="bg-[var(--lc-well)] border-2 border-[var(--lc-well-border)] rounded-[22px] p-3 flex flex-col gap-2.5"
                  >
                    <button
                      type="button"
                      onClick={() => setSelectedId(item.id)}
                      className="w-full aspect-[9/8] rounded-[16px] overflow-hidden border border-[var(--lc-border)] bg-[var(--lc-canvas-paper)] p-0 cursor-pointer block"
                    >
                      <img
                        src={item.dataUrl}
                        alt={`${item.title} drawn on ${item.timestampLabel}`}
                        className="w-full h-full object-contain block"
                      />
                    </button>

                    <div className="px-0.5 min-w-0">
                      <div className="flex items-center justify-between gap-2">
                        <h3 className="text-[16px] font-extrabold m-0 truncate">{item.title}</h3>
                        <span className="text-[11px] font-extrabold text-[var(--lc-lesson-ink)] bg-[var(--lc-purple-soft)] px-2 py-0.5 rounded-[8px] shrink-0">
                          {item.modeLabel}
                        </span>
                      </div>
                      <p className="text-[12px] font-semibold text-[var(--lc-ink-muted)] m-0 mt-0.5">
                        {item.timestampLabel}
                      </p>
                    </div>

                    <div className="flex items-center gap-1.5 pt-0.5">
                      {confirming ? (
                        <>
                          <button
                            type="button"
                            onClick={() => {
                              setConfirmDeleteId(null);
                              onDeleteItem(item.id);
                            }}
                            className="lc-btn flex-1 h-[36px] rounded-[12px] bg-[#dd3d57] text-white text-[13px] font-extrabold cursor-pointer border-0"
                          >
                            Confirm delete
                          </button>
                          <button
                            type="button"
                            onClick={() => setConfirmDeleteId(null)}
                            className="lc-btn lc-btn-soft h-[36px] px-3 rounded-[12px] text-[13px] font-extrabold cursor-pointer border-0"
                          >
                            Cancel
                          </button>
                        </>
                      ) : (
                        <>
                          <button
                            type="button"
                            data-testid="gallery-card-share-btn"
                            onClick={() => void handleShare(item)}
                            className="lc-btn lc-btn-primary flex-1 h-[36px] rounded-[12px] text-[13px] font-extrabold cursor-pointer border-0"
                          >
                            Share
                          </button>
                          <button
                            type="button"
                            aria-label={`Download ${item.title}`}
                            onClick={() => handleDownload(item)}
                            className="lc-btn lc-btn-soft h-[36px] px-3 rounded-[12px] text-[13px] font-extrabold cursor-pointer border-0"
                          >
                            Save
                          </button>
                          <button
                            type="button"
                            aria-label={`Delete ${item.title}`}
                            onClick={() => setConfirmDeleteId(item.id)}
                            className="lc-btn lc-btn-soft h-[36px] px-2.5 rounded-[12px] text-[13px] font-extrabold cursor-pointer border-0"
                          >
                            🗑
                          </button>
                        </>
                      )}
                    </div>
                  </article>
                );
              })}
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
