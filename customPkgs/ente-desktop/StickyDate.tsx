/**
 * nixbook: the day of the photos at the top of the gallery, kept there while
 * they scroll; the next day's date pushes it away. Moved without a React
 * render (`update`), like the timeline.
 */
import { styled } from "@mui/material";
import React, {
  useCallback,
  useEffect,
  useImperativeHandle,
  useRef,
} from "react";

/** A date's row in the list. */
export interface DateRow {
  /** From the top of the list (px). */
  offset: number;
  label: string;
}

export interface StickyDateHandle {
  update: (scrollOffset: number) => void;
}

interface StickyDateProps {
  ref?: React.Ref<StickyDateHandle>;
  rows: DateRow[];
  /** The height of a date's row (px). */
  height: number;
  paddingInline: number;
  /** The list's width (px). */
  width: number;
}

export const StickyDate: React.FC<StickyDateProps> = ({
  ref,
  rows,
  height,
  paddingInline,
  width,
}) => {
  const element = useRef<HTMLDivElement | null>(null);
  const offsetRef = useRef(0);

  const draw = useCallback(
    (scrollOffset: number) => {
      offsetRef.current = scrollOffset;
      const div = element.current;
      if (!div) return;
      // The last date at or above the top.
      let low = -1;
      let high = rows.length - 1;
      while (low < high) {
        const middle = Math.ceil((low + high) / 2);
        if (rows[middle]!.offset < scrollOffset) low = middle;
        else high = middle - 1;
      }
      const row = rows[low];
      if (!row) {
        div.style.visibility = "hidden";
        return;
      }
      const next = rows[low + 1];
      const y = next ? Math.min(0, next.offset - scrollOffset - height) : 0;
      if (div.textContent != row.label) div.textContent = row.label;
      div.style.transform = `translateY(${y}px)`;
      div.style.visibility = "visible";
    },
    [rows, height],
  );

  useImperativeHandle(ref, () => ({ update: draw }), [draw]);
  useEffect(() => draw(offsetRef.current), [draw]);

  return (
    <Clip style={{ height, width }} aria-hidden>
      <Label
        ref={element}
        style={{ height, paddingInline, visibility: "hidden" }}
      />
    </Clip>
  );
};

const Clip = styled("div")({
  position: "absolute",
  top: 0,
  left: 0,
  overflow: "hidden",
  pointerEvents: "none",
});

const Label = styled("div")(({ theme }) => ({
  display: "flex",
  alignItems: "center",
  whiteSpace: "nowrap",
  color: theme.vars.palette.text.base,
  backgroundColor: theme.vars.palette.background.default,
}));
