/**
 * nixbook: the proportions (width / height) of the gallery's photos: Ente's
 * own, known before anything is drawn, but missing or turned on their side
 * for some; those are learnt from their thumbnail the first time it is seen,
 * and kept on this computer (a file's number and its proportions, nothing of
 * the photo), until the logout: Ente then clears its local storage.
 */
import type { EnteFile } from "ente-media/file";

const key = "nixbook.thumbnailRatios";
/** Ids kept: the oldest go first. */
const kept = 50000;

let learnt: Map<number, number> | undefined;
const listeners = new Set<() => void>();
let timer: ReturnType<typeof setTimeout> | undefined;

const all = () => {
  if (!learnt) {
    learnt = new Map();
    try {
      const saved: unknown = JSON.parse(localStorage.getItem(key) ?? "[]");
      if (Array.isArray(saved))
        for (const pair of saved)
          if (
            Array.isArray(pair) &&
            typeof pair[0] == "number" &&
            typeof pair[1] == "number"
          )
            learnt.set(pair[0], pair[1]);
    } catch {
      // Learnt again.
    }
  }
  return learnt;
};

/** undefined: not known yet. */
export const thumbnailRatio = (file: EnteFile) => {
  const seen = all().get(file.id);
  if (seen) return seen;
  const { w, h } = file.pubMagicMetadata?.data ?? {};
  return w && h ? w / h : undefined;
};

/** A thumbnail was drawn: its real proportions. */
export const sawThumbnail = (file: EnteFile, image: HTMLImageElement) => {
  const { naturalWidth: w, naturalHeight: h } = image;
  if (!w || !h) return;
  const known = thumbnailRatio(file);
  if (known && Math.abs(w / h / known - 1) < 0.04) return;
  all().set(file.id, Math.round((w / h) * 1000) / 1000);
  clearTimeout(timer);
  timer = setTimeout(() => {
    if (!listeners.size) return; // the gallery went meanwhile
    try {
      localStorage.setItem(
        key,
        JSON.stringify([...all().entries()].slice(-kept)),
      );
    } catch {
      // No room: for this time only.
    }
    listeners.forEach((listener) => listener());
  }, 400);
};

/** Called once some were learnt. Returns what stops it. */
export const onThumbnailRatios = (listener: () => void) => {
  // The gallery opens: what is kept now, not another account's.
  learnt = undefined;
  listeners.add(listener);
  return () => void listeners.delete(listener);
};
