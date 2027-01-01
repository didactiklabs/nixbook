/**
 * nixbook: photos moved to the trash put back where they were. Ente's trash
 * takes a photo out of all its albums, and its "restore" puts it in one: here
 * each goes back in every album it was in. No React nor network of its own
 * (undo-trash.test.mjs runs it alone): Ente's functions are given to it.
 */

interface HasID {
  id: number;
}

interface Album {
  id: number;
  /** Ente's collection type ("album", "folder", "favorites"…). */
  type: string;
  owner: { id: number };
}

export interface Trashed<F extends HasID> {
  files: F[];
  /** The albums of each file, by its id, as they were. */
  albumsOf: Map<number, number[]>;
}

/** Two lots, one after the other, as one (a photo in both counted once). */
export const together = <F extends HasID>(
  a: Trashed<F> | undefined,
  b: Trashed<F>,
): Trashed<F> => {
  if (!a) return b;
  const known = new Set(a.files.map(({ id }) => id));
  return {
    files: [...a.files, ...b.files.filter(({ id }) => !known.has(id))],
    // What was known first: the albums are gone once it is in the trash.
    albumsOf: new Map([...b.albumsOf, ...a.albumsOf]),
  };
};

export interface RestorePlan<A extends Album, F extends HasID> {
  /** Out of the trash, each file once, into an album of the user's. */
  restore: [A, F[]][];
  /** Then into the others it was in. */
  add: [A, F[]][];
  /** In no album of the user's left: they stay in the trash. */
  left: F[];
}

export const restorePlan = <A extends Album, F extends HasID>(
  { files, albumsOf }: Trashed<F>,
  albums: A[],
  userID: number,
): RestorePlan<A, F> => {
  const byID = new Map(albums.map((album) => [album.id, album]));
  const restore = new Map<number, F[]>();
  const add = new Map<number, F[]>();
  const left: F[] = [];
  const put = (to: Map<number, F[]>, id: number, file: F) => {
    const there = to.get(id);
    if (there) there.push(file);
    else to.set(id, [file]);
  };
  for (const file of files) {
    const were = [...new Set(albumsOf.get(file.id) ?? [])].filter((id) =>
      byID.has(id),
    );
    const own = were.filter((id) => byID.get(id)!.owner.id == userID);
    // Favourites only when it was nowhere else.
    const first = own.find((id) => byID.get(id)!.type != "favorites") ?? own[0];
    if (first === undefined) {
      left.push(file);
      continue;
    }
    put(restore, first, file);
    for (const id of were) if (id != first) put(add, id, file);
  }
  const lots = (from: Map<number, F[]>): [A, F[]][] =>
    [...from].map(([id, there]) => [byID.get(id)!, there]);
  return { restore: lots(restore), add: lots(add), left };
};

export interface UndoResult {
  /** Files out of the trash. */
  restored: number;
  /** Files still in it. */
  left: number;
  /** An album some couldn't go back to. */
  albumMissed: boolean;
}

/** Each step on its own: one album that fails doesn't keep the others out. */
export const undoTrash = async <A extends Album, F extends HasID>(
  plan: RestorePlan<A, F>,
  restoreTo: (album: A, files: F[]) => Promise<unknown>,
  addTo: (album: A, files: F[]) => Promise<unknown>,
): Promise<UndoResult> => {
  const out = new Set<number>();
  let left = plan.left.length;
  let albumMissed = false;
  for (const [album, files] of plan.restore) {
    try {
      await restoreTo(album, files);
      files.forEach(({ id }) => out.add(id));
    } catch {
      left += files.length;
    }
  }
  for (const [album, files] of plan.add) {
    // Only what is out of the trash can go in an album.
    const there = files.filter(({ id }) => out.has(id));
    if (!there.length) continue;
    try {
      await addTo(album, there);
    } catch {
      albumMissed = true;
    }
  }
  return { restored: out.size, left, albumMissed };
};
