/**
 * nixbook: a timeline beside the gallery, as Immich has: the years and months
 * of what the list shows, where they are in it. Click or drag to go there, the
 * date under the pointer said beside it; while scrolling, the date reached.
 *
 * It replaces the list's own scrollbar. Scrolling moves its mark without a
 * React render (`update`), the gallery calls it at each scroll event.
 */
import { styled } from "@mui/material";
import i18n from "i18next";
import React, {
  useCallback,
  useEffect,
  useImperativeHandle,
  useMemo,
  useRef,
  useState,
} from "react";

/** The room it takes at the right of the gallery (px). */
export const timelineBarWidth = 56;

/** Where a month starts in the list. */
export interface TimelineMonth {
  year: number;
  /** 0 to 11. */
  month: number;
  /** From the top of the list (px). */
  offset: number;
}

export interface TimelineBarHandle {
  /** The list scrolled to {@link scrollOffset} (px). */
  update: (scrollOffset: number) => void;
}

interface TimelineBarProps {
  ref?: React.Ref<TimelineBarHandle>;
  height: number;
  months: TimelineMonth[];
  /** The height of all the list's content (px). */
  contentHeight: number;
  onScrollTo: (scrollOffset: number) => void;
}

/** Above and under the line, so its ends' labels aren't cut (px). */
const inset = 14;

export const TimelineBar: React.FC<TimelineBarProps> = ({
  ref,
  height,
  months,
  contentHeight,
  onScrollTo,
}) => {
  const barRef = useRef<HTMLDivElement | null>(null);
  const markRef = useRef<HTMLDivElement | null>(null);
  const bubbleRef = useRef<HTMLDivElement | null>(null);
  const offsetRef = useRef(0);
  const pointerRef = useRef<number | undefined>(undefined);
  const hideRef = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const frameRef = useRef(0);
  const [dragging, setDragging] = useState(false);

  const track = Math.max(1, height - 2 * inset);
  const scrollable = Math.max(1, contentHeight - height);

  const monthFormat = useMemo(
    () =>
      new Intl.DateTimeFormat(i18n.language || undefined, {
        month: "long",
        year: "numeric",
      }),
    [],
  );

  const place = useCallback(
    (offset: number) =>
      inset + Math.min(1, Math.max(0, offset / scrollable)) * track,
    [scrollable, track],
  );

  /** The month shown at the top of the list at {@link offset}. */
  const monthAt = useCallback(
    (offset: number) => {
      let low = 0;
      let high = months.length - 1;
      while (low < high) {
        const middle = Math.ceil((low + high) / 2);
        if (months[middle]!.offset <= offset + 1) low = middle;
        else high = middle - 1;
      }
      return months[low];
    },
    [months],
  );

  const say = useCallback(
    (offset: number, y: number) => {
      const bubble = bubbleRef.current;
      const month = monthAt(offset);
      if (!bubble || !month) return;
      bubble.textContent = monthFormat.format(
        new Date(month.year, month.month, 1),
      );
      const clamped = Math.min(height - 18, Math.max(18, y));
      bubble.style.transform = `translateY(${clamped}px) translateY(-50%)`;
      bubble.style.opacity = "1";
    },
    [height, monthAt, monthFormat],
  );

  const hideSoon = useCallback((delay: number) => {
    clearTimeout(hideRef.current);
    hideRef.current = setTimeout(() => {
      if (bubbleRef.current && pointerRef.current === undefined)
        bubbleRef.current.style.opacity = "0";
    }, delay);
  }, []);

  const draw = useCallback(
    (scrollOffset: number, spoken: boolean) => {
      offsetRef.current = scrollOffset;
      const y = place(scrollOffset);
      if (markRef.current)
        markRef.current.style.transform = `translateY(${y}px)`;
      // Under the pointer, the bubble says what is there instead.
      if (spoken && pointerRef.current === undefined) {
        say(scrollOffset, y);
        hideSoon(900);
      }
    },
    [hideSoon, place, say],
  );

  useImperativeHandle(
    ref,
    () => ({
      update: (scrollOffset) =>
        draw(scrollOffset, scrollOffset != offsetRef.current),
    }),
    [draw],
  );

  // The list changed (photos added, the window resized).
  useEffect(() => draw(offsetRef.current, false), [draw]);
  useEffect(
    () => () => {
      clearTimeout(hideRef.current);
      cancelAnimationFrame(frameRef.current);
    },
    [],
  );

  const offsetOf = (event: React.PointerEvent) => {
    const top = barRef.current!.getBoundingClientRect().top;
    const y = Math.min(height - inset, Math.max(inset, event.clientY - top));
    return { y, offset: ((y - inset) / track) * scrollable };
  };

  const handleMove = (event: React.PointerEvent) => {
    const { y, offset } = offsetOf(event);
    pointerRef.current = y;
    say(offset, y);
    if (!dragging) return;
    // Once a frame, however many events come.
    cancelAnimationFrame(frameRef.current);
    frameRef.current = requestAnimationFrame(() => onScrollTo(offset));
  };

  const handleDown = (event: React.PointerEvent) => {
    if (event.button != 0) return;
    event.preventDefault();
    event.currentTarget.setPointerCapture(event.pointerId);
    setDragging(true);
    const { y, offset } = offsetOf(event);
    pointerRef.current = y;
    say(offset, y);
    onScrollTo(offset);
  };

  const handleUp = () => setDragging(false);

  const handleLeave = () => {
    if (dragging) return;
    pointerRef.current = undefined;
    hideSoon(150);
  };

  // Years where they fit, a dot for the months between them.
  const marks = useMemo(() => {
    const years: { key: string; y: number; label: string }[] = [];
    const dots: { key: string; y: number }[] = [];
    let lastYear: number | undefined;
    let lastLabelY = -Infinity;
    let lastDotY = -Infinity;
    for (const { year, month, offset } of months) {
      const y = place(offset);
      if (year != lastYear && y - lastLabelY >= 18) {
        years.push({ key: `${year}-${month}-${offset}`, y, label: `${year}` });
        lastLabelY = y;
        lastYear = year;
      } else if (y - lastDotY >= 7 && y - lastLabelY >= 7) {
        dots.push({ key: `${year}-${month}-${offset}`, y });
        lastDotY = y;
      }
    }
    return {
      years,
      dots,
    };
  }, [months, place]);

  return (
    <Bar
      ref={barRef}
      style={{ height }}
      data-dragging={dragging || undefined}
      aria-hidden
      onPointerDown={handleDown}
      onPointerMove={handleMove}
      onPointerUp={handleUp}
      onPointerCancel={handleUp}
      onPointerLeave={handleLeave}
      onLostPointerCapture={handleUp}
    >
      {marks.years.map(({ key, y, label }) => (
        <Year key={key} style={{ top: y }}>
          {label}
        </Year>
      ))}
      {marks.dots.map(({ key, y }) => (
        <Dot key={key} style={{ top: y }} />
      ))}
      <Mark ref={markRef} />
      <Bubble ref={bubbleRef} />
    </Bar>
  );
};

const Bar = styled("div")(({ theme }) => ({
  position: "absolute",
  top: 0,
  right: 0,
  width: timelineBarWidth,
  cursor: "ns-resize",
  userSelect: "none",
  touchAction: "none",
  color: theme.vars.palette.text.faint,
  transition: "color 120ms",
  "&:hover, &[data-dragging]": { color: theme.vars.palette.text.muted },
}));

const Year = styled("div")({
  position: "absolute",
  right: 20,
  transform: "translateY(-50%)",
  fontSize: 12,
  lineHeight: "16px",
  fontWeight: 600,
  fontVariantNumeric: "tabular-nums",
  pointerEvents: "none",
});

const Dot = styled("div")({
  position: "absolute",
  right: 8,
  width: 4,
  height: 4,
  marginTop: -2,
  borderRadius: 2,
  backgroundColor: "currentColor",
  opacity: 0.6,
  pointerEvents: "none",
});

/** Where the list is, beside the labels. */
const Mark = styled("div")(({ theme }) => ({
  position: "absolute",
  top: -2,
  right: 2,
  width: 16,
  height: 4,
  borderRadius: 2,
  backgroundColor: theme.vars.palette.accent.main,
  pointerEvents: "none",
}));

const Bubble = styled("div")(({ theme }) => ({
  position: "absolute",
  top: 0,
  right: timelineBarWidth - 2,
  padding: "6px 12px",
  borderRadius: 8,
  whiteSpace: "nowrap",
  fontSize: 14,
  lineHeight: "20px",
  fontWeight: 600,
  color: theme.vars.palette.text.base,
  backgroundColor: theme.vars.palette.background.elevatedPaper,
  boxShadow: theme.vars.palette.boxShadow.menu,
  opacity: 0,
  transition: "opacity 120ms",
  pointerEvents: "none",
  zIndex: 1,
}));
