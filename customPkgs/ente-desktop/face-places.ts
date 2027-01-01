/**
 * nixbook: where the faces of a photo are on the screen (FaceBoxes). Plain
 * arithmetic, tested at each build (face-places.test.mjs).
 */

export interface Rect {
  x: number;
  y: number;
  width: number;
  height: number;
}

interface Size {
  width: number;
  height: number;
}

/**
 * The places of faces on a photo shown at {@link shown}.
 *
 * @param faces Each face's box, as shares (0 to 1) of the photo Ente looked at.
 *
 * @param looked The size of that photo.
 *
 * @param natural The size of the picture shown, possibly a smaller version.
 *
 * Nothing for a picture of another shape: turned or cropped since, its faces
 * are elsewhere.
 */
export const facePlaces = (
  faces: Rect[],
  looked: Size,
  natural: Size,
  shown: Rect,
): Rect[] => {
  const shape = looked.width / looked.height;
  const other = natural.width / natural.height;
  if (!(shape > 0 && other > 0) || Math.abs(shape / other - 1) > 0.03)
    return [];

  return faces.map((face) => {
    // A little around it: the box is tight on the features
    const around = 0.12;
    const left = Math.max(0, face.x - face.width * around);
    const top = Math.max(0, face.y - face.height * around);
    const right = Math.min(1, face.x + face.width * (1 + around));
    const bottom = Math.min(1, face.y + face.height * (1 + around));
    return {
      x: shown.x + left * shown.width,
      y: shown.y + top * shown.height,
      width: Math.max(0, right - left) * shown.width,
      height: Math.max(0, bottom - top) * shown.height,
    };
  });
};

/**
 * The index of the face at a point: the smallest, where one is before another.
 */
export const faceAt = (places: Rect[], x: number, y: number) => {
  let found = -1;
  places.forEach((p, i) => {
    if (x < p.x || y < p.y || x > p.x + p.width || y > p.y + p.height) return;
    const best = places[found];
    if (!best || p.width * p.height < best.width * best.height) found = i;
  });
  return found;
};
