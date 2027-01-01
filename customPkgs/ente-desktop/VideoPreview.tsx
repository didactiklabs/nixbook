/**
 * nixbook: a video playing in its thumbnail, without sound, while the pointer
 * rests on it. Ente's own streaming version of it where there is one (a few
 * seconds fetched, not the file); else the file when it is small. Anything
 * larger keeps its picture. Fetched and decrypted by Ente's own code, from the
 * same server as when the video is opened; kept in memory only.
 */
import { downloadManager } from "ente-gallery/services/download";
import { hlsPlaylistDataForFile } from "ente-gallery/services/video";
import type { EnteFile } from "ente-media/file";
import "hls-video-element";
import React, { useEffect, useRef } from "react";

/** The pointer rests this long first: crossing the gallery fetches nothing. */
const rest = 350;
/** Downloaded whole at most (bytes). */
const sizeMax = 40 * 1024 * 1024;
/** Files kept in memory to play again at once. */
const kept = 4;

export type PreviewSource = { type: "hls" | "file"; url: string };

const files = new Map<number, string>();

/** The gallery went (a logout too): no decrypted video stays in memory. */
export const forgetPreviews = () => {
  files.forEach((url) => URL.revokeObjectURL(url));
  files.clear();
};

/** undefined: no preview of this one. */
const sourceOf = async (file: EnteFile): Promise<PreviewSource | undefined> => {
  const here = files.get(file.id);
  if (here) return { type: "file", url: here };
  const stream = await hlsPlaylistDataForFile(
    file,
    downloadManager.publicAlbumsCredentials,
  ).catch(() => undefined);
  if (typeof stream == "object")
    return { type: "hls", url: stream.playlistURL };
  const size = file.info?.fileSize;
  if (!size || size > sizeMax) return undefined;
  const blob = await downloadManager.fileBlob(file);
  const url = URL.createObjectURL(blob);
  files.set(file.id, url);
  for (const [id, old] of files) {
    if (files.size <= kept) break;
    files.delete(id);
    URL.revokeObjectURL(old);
  }
  return { type: "file", url };
};

interface VideoPreviewProps {
  file: EnteFile;
  /** Where it comes from (the test page gives its own). */
  source?: (file: EnteFile) => Promise<PreviewSource | undefined>;
}

/** Over the thumbnail; nothing is seen until it plays. */
export const VideoPreview: React.FC<VideoPreviewProps> = ({
  file,
  source = sourceOf,
}) => {
  const holder = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    let video: HTMLVideoElement | undefined;
    let gone = false;
    const start = async () => {
      const found = await source(file);
      const div = holder.current;
      if (!found || gone || !div) return;
      video = document.createElement(
        found.type == "hls" ? "hls-video" : "video",
      ) as HTMLVideoElement;
      video.muted = true;
      video.setAttribute("muted", "");
      video.loop = true;
      video.playsInline = true;
      Object.assign(video.style, {
        position: "absolute",
        inset: "0",
        width: "100%",
        height: "100%",
        objectFit: "cover",
        opacity: "0",
        transition: "opacity 150ms",
        pointerEvents: "none",
      });
      // The custom element's own video fills it.
      video.style.setProperty("--media-object-fit", "cover");
      video.addEventListener("playing", () => {
        if (video) video.style.opacity = "1";
      });
      // Once it can: asked before, a stream's loading cancels it.
      video.addEventListener("canplay", () => {
        video?.play().catch(() => undefined);
      });
      div.append(video);
      video.src = found.url;
    };
    const timer = setTimeout(() => {
      // Left meanwhile, no network, a codec this browser lacks: the
      // picture stays. Nothing logged (Ente's log is a plain file).
      start().catch(() => undefined);
    }, rest);
    return () => {
      gone = true;
      clearTimeout(timer);
      if (!video) return;
      video.pause();
      video.removeAttribute("src");
      video.load();
      video.remove();
    };
  }, [file, source]);

  return (
    <div
      ref={holder}
      style={{
        position: "absolute",
        inset: 0,
        overflow: "hidden",
        pointerEvents: "none",
      }}
    />
  );
};
