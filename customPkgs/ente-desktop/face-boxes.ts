/**
 * nixbook: the people found in a photo, in the viewer: as the pointer moves
 * over it, a thin square on each face, and the name of the one under the
 * pointer, which a click opens. Gone when the pointer rests.
 *
 * All of it is what Ente already found and keeps on this computer: nothing is
 * looked for, fetched or sent here.
 */
import type { EnteFile } from "ente-media/file";
import type { FacesInFile } from "ente-new/photos/services/ml";
import type PhotoSwipe from "photoswipe";
import { faceAt, facePlaces, type Rect } from "./face-places";

export interface FaceBoxesOptions {
  /** The faces known in a file, if any. */
  load: (file: EnteFile) => Promise<FacesInFile | undefined>;
  /** Open a person. Undefined where that can't be done. */
  onSelectPerson: () => ((personID: string) => void) | undefined;
  /** Make a face the person's picture. False when it couldn't be. */
  onUseAsPicture: (personID: string, faceID: string) => Promise<boolean>;
}

const restAfter = 2000;
/** Zoom and slide animations of PhotoSwipe last about this long. */
const movingFor = 350;
/** Between a face and its name, and a little more (photoswipe.css). */
const gap = 12;

const icon = (path: string) =>
  `<svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor"><path d="${path}"/></svg>`;
/** Material's "account circle" and "check". */
const pictureIcon = icon(
  "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20M7.35 18.5a8 8 0 0 1 9.3 0 7.9 7.9 0 0 1-9.3 0m10.79-1.38a9.95 9.95 0 0 0-12.28 0A7.96 7.96 0 0 1 12 4a8 8 0 0 1 6.14 13.12M12 6a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7m0 5a1.5 1.5 0 1 1 0-3 1.5 1.5 0 0 1 0 3",
);
const doneIcon = icon("M9 16.17 4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z");

export const showFaceBoxes = (
  pswp: PhotoSwipe,
  currentFile: () => EnteFile | undefined,
  { load, onSelectPerson, onUseAsPicture }: FaceBoxesOptions,
) => {
  const layer = document.createElement("div");
  layer.className = "nixbook-faces";

  let fileID: number | undefined;
  let known: FacesInFile | undefined;
  let boxes: HTMLElement[] = [];
  let places: Rect[] = [];
  let pointed = -1;
  let movingUntil = 0;
  let restTimer: ReturnType<typeof setTimeout> | undefined;

  const hide = () => {
    clearTimeout(restTimer);
    layer.classList.remove("shown");
  };

  const forget = () => {
    hide();
    fileID = undefined;
    known = undefined;
    boxes = [];
    places = [];
    pointed = -1;
    layer.replaceChildren();
  };

  /** Called at each move: looks once for each file shown. */
  const learn = () => {
    const file = currentFile();
    if (file?.id === fileID) return;
    forget();
    if (!file) return;
    fileID = file.id;
    void load(file)
      .catch(() => undefined)
      .then((found) => {
        if (fileID != file.id || !found) return;
        known = found;
        boxes = found.faces.map(({ faceID, personID, name }) => {
          const box = document.createElement("div");
          box.className = "nixbook-face";
          const label = document.createElement("div");
          const person = document.createElement("button");
          person.textContent = name ?? "Name this person";
          person.tabIndex = -1;
          person.addEventListener("click", () => onSelectPerson()?.(personID));
          label.append(person);
          // Where a person can be opened, they can be changed
          if (name && onSelectPerson()) {
            const use = document.createElement("button");
            use.className = "use";
            use.title = "Use as their profile picture";
            use.tabIndex = -1;
            use.innerHTML = pictureIcon;
            use.addEventListener("click", () => {
              use.disabled = true;
              void onUseAsPicture(personID, faceID).then((done) => {
                use.disabled = false;
                use.classList.toggle("done", done);
                if (done) use.innerHTML = doneIcon;
              });
            });
            label.append(use);
          }
          box.append(label);
          return box;
        });
        layer.replaceChildren(...boxes);
      });
  };

  /** The picture, unless a video is playing in its place. */
  const picture = () => {
    const slide = pswp.currSlide;
    const element = slide?.content.element;
    if (!(element instanceof HTMLImageElement)) return undefined;
    const video = slide?.container.querySelector("video");
    if (video && video.style.display != "none") return undefined;
    return element;
  };

  const place = () => {
    const image = picture();
    places = [];
    if (!image || !known) return;
    const origin = layer.getBoundingClientRect();
    const { x, y, width, height } = image.getBoundingClientRect();
    places = facePlaces(
      known.faces.map(({ box }) => box),
      known,
      { width: image.naturalWidth, height: image.naturalHeight },
      { x: x - origin.x, y: y - origin.y, width, height },
    );
  };

  const pointerMoved = (event: MouseEvent) => {
    learn();
    const target = event.target as Element | null;
    const overLabel = target?.closest?.(".nixbook-face");
    if (
      event.buttons ||
      performance.now() < movingUntil ||
      !(overLabel ?? target?.closest?.(".pswp__scroll-wrap"))
    ) {
      hide();
      return;
    }

    place();
    if (!places.length) {
      hide();
      return;
    }

    const origin = layer.getBoundingClientRect();
    const x = event.clientX - origin.x;
    const y = event.clientY - origin.y;
    const last = places[pointed];
    if (overLabel) {
      pointed = boxes.indexOf(overLabel as HTMLElement);
    } else {
      const found = faceAt(places, x, y);
      // On the way from a face to its name: still that face
      const between =
        found < 0 &&
        last &&
        layer.classList.contains("shown") &&
        x >= last.x &&
        x <= last.x + last.width &&
        y >= last.y - gap &&
        y <= last.y + last.height + gap;
      if (!between) pointed = found;
    }
    const opens = !!onSelectPerson();
    boxes.forEach((box, i) => {
      const p = places[i]!;
      box.style.transform = `translate(${p.x}px, ${p.y}px)`;
      box.style.width = `${p.width}px`;
      box.style.height = `${p.height}px`;
      box.classList.toggle("pointed", i == pointed);
      // No room for the name under a face at the foot of the window
      box.classList.toggle("above", p.y + p.height > origin.height - 90);
      box.classList.toggle("opens", opens);
      // Nobody to name where a person can't be opened
      box.classList.toggle("nameless", !opens && !known!.faces[i]!.name);
    });
    layer.classList.add("shown");
    clearTimeout(restTimer);
    if (!overLabel) restTimer = setTimeout(hide, restAfter);
  };

  const moving = () => {
    movingUntil = performance.now() + movingFor;
    hide();
  };

  pswp.on("initialLayout", () => {
    pswp.element!.append(layer);
    pswp.element!.addEventListener("mousemove", pointerMoved);
    pswp.element!.addEventListener("mouseleave", hide);
  });
  pswp.on("zoomPanUpdate", moving);
  pswp.on("moveMainScroll", moving);
  pswp.on("resize", hide);
  // A person named or a photo looked at meanwhile: asked again at each visit
  pswp.on("change", forget);
  pswp.on("destroy", () => {
    forget();
    layer.remove();
  });
};
