/**
 * nixbook: "3 photos moved to the trash — Undo", for a few seconds (longer
 * while the pointer is on it), over the viewer too. Ctrl+Z does the same.
 */
import { Button, Paper, Typography } from "@mui/material";
import React, { useCallback, useEffect, useRef, useState } from "react";
import type { UndoResult } from "./undo-trash";

const shown = 10000;

interface UndoBarProps {
  /** How many were moved; the bar is there while there is a number. */
  count: number | undefined;
  onUndo: () => Promise<UndoResult>;
  onClose: () => void;
}

const photos = (n: number) => `${n} photo${n == 1 ? "" : "s"}`;

const said = ({ restored, left, albumMissed }: UndoResult) => {
  if (!restored) return "Not restored: still in the trash";
  if (left) return `${photos(restored)} restored, ${left} still in the trash`;
  return albumMissed
    ? `${photos(restored)} restored, but not to every album`
    : `${photos(restored)} restored`;
};

export const UndoBar: React.FC<UndoBarProps> = ({ count, onUndo, onClose }) => {
  const [message, setMessage] = useState<string | undefined>(undefined);
  const [held, setHeld] = useState(false);
  const busy = useRef(false);

  // Another lot: the offer anew.
  useEffect(() => {
    if (!busy.current) setMessage(undefined);
    setHeld(false);
  }, [count]);

  useEffect(() => {
    if (count === undefined || held || message == "Restoring…") return;
    const timer = setTimeout(
      () => {
        setMessage(undefined);
        onClose();
      },
      message ? 4000 : shown,
    );
    return () => clearTimeout(timer);
  }, [count, held, message, onClose]);

  const undo = useCallback(async () => {
    if (busy.current || message) return;
    busy.current = true;
    setMessage("Restoring…");
    try {
      setMessage(said(await onUndo()));
    } catch {
      setMessage("Not restored: still in the trash");
    } finally {
      busy.current = false;
    }
  }, [message, onUndo]);

  useEffect(() => {
    if (count === undefined || message) return;
    const handleKeyDown = (e: KeyboardEvent) => {
      const typing =
        e.target instanceof HTMLElement &&
        (e.target.isContentEditable ||
          !!e.target.closest("input:not([type=checkbox]), textarea"));
      if (e.key != "z" || e.shiftKey || !(e.ctrlKey || e.metaKey)) return;
      if (typing) return;
      e.preventDefault();
      void undo();
    };
    document.addEventListener("keydown", handleKeyDown);
    return () => document.removeEventListener("keydown", handleKeyDown);
  }, [count, message, undo]);

  if (count === undefined) return <></>;
  return (
    <Paper
      role="status"
      onPointerEnter={() => setHeld(true)}
      onPointerLeave={() => setHeld(false)}
      sx={(theme) => ({
        position: "fixed",
        bottom: 24,
        left: "50%",
        transform: "translateX(-50%)",
        // Over the photo viewer's own (100000).
        zIndex: 100001,
        display: "flex",
        alignItems: "center",
        gap: 2,
        minHeight: 48,
        paddingBlock: 1,
        paddingInline: "20px 12px",
        borderRadius: "12px",
        backgroundColor: "background.elevatedPaper",
        backgroundImage: "none",
        boxShadow: theme.vars.palette.boxShadow.menu,
      })}
    >
      <Typography>
        {message ?? `${photos(count)} moved to the trash`}
      </Typography>
      {!message && (
        <Button
          color="accent"
          size="small"
          title="Ctrl+Z"
          onClick={() => void undo()}
        >
          Undo
        </Button>
      )}
    </Paper>
  );
};
