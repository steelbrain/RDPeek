"use client";

import { useEffect, useLayoutEffect, useRef, useState, type KeyboardEvent, type ReactNode, type RefObject } from "react";
import { displayName, hostLabel, programName, type RemoteDisplay } from "@/lib/devices";
import { fill, rich } from "@/lib/i18n/format";
import { useI18n } from "../I18n";
import { useDemo, type SessionPhase, type SessionState } from "./DemoState";
import {
  ArrowClockwiseIcon,
  DisplayIcon,
  EllipsisCircleIcon,
  MacMenu,
  TrafficLights,
  WindowIcon,
  XmarkCircleIcon,
  type MenuEntry,
} from "./MacUI";
import { RemoteDesktop } from "./RemoteDesktop";

const TEMPORARY_SHARING_SECONDS = 30;

interface Metrics {
  fps: number;
  decodeMs: number;
  rxMbps: number;
  frames: number;
  wireBytes: number;
  decodedBytes: number;
}

const initialMetrics: Metrics = {
  fps: 60,
  decodeMs: 2.1,
  rxMbps: 3.2,
  frames: 18_412,
  wireBytes: 61_800_000,
  decodedBytes: 4_120_000_000,
};

/** What is chosen in a session window's menu, which lasts as long as the window, over disconnects too. */
interface WindowChoices {
  clipboard: boolean;
  audio: boolean;
  matchWindowSize: boolean;
  overlay: boolean;
  statsOpen: boolean;
  hiddenDisplays: number[];
}

/** The choices, with what they were made for: the window, and the PC's settings its latest attempt started with. */
interface HeldChoices {
  session: SessionState;
  choices: WindowChoices;
}

function choicesFor(session: SessionState, held: HeldChoices | null): HeldChoices {
  const { clipboard, audio } = session.device;
  if (!held || held.session.windowId !== session.windowId) {
    return {
      session,
      choices: { clipboard, audio, matchWindowSize: true, overlay: false, statsOpen: false, hiddenDisplays: [] },
    };
  }
  // A setting saved for the PC since the last connection applies from this one.
  const last = held.session.device;
  return {
    session,
    choices: {
      ...held.choices,
      clipboard: clipboard === last.clipboard ? held.choices.clipboard : clipboard,
      audio: audio === last.audio ? held.choices.audio : audio,
    },
  };
}

/**
 * Keeps the keyboard in the window when the control that had it goes with
 * the screen it was on: the element marked `data-takes-focus` gets it.
 */
function useKeptFocus(ref: RefObject<HTMLDivElement | null>, screen: string) {
  const hasFocus = useRef(false);
  useEffect(() => {
    const track = (event: Event) => {
      hasFocus.current = ref.current?.contains(event.target as Node) ?? false;
    };
    document.addEventListener("focusin", track);
    document.addEventListener("pointerdown", track);
    return () => {
      document.removeEventListener("focusin", track);
      document.removeEventListener("pointerdown", track);
    };
  }, [ref]);
  useLayoutEffect(() => {
    const active = document.activeElement;
    if (!hasFocus.current || (active && active !== document.body)) return;
    ref.current?.querySelector<HTMLElement>("[data-takes-focus]")?.focus({ preventScroll: true });
  }, [ref, screen]);
}

type Readout =
  | { kind: "keys"; mac: string; remote: string }
  | { kind: "note"; text: string };

/**
 * A session window, redrawn: the titlebar's status pill and ⋯ menu with
 * the app's items, the connecting and ended screens, the performance
 * overlay and Stats for Nerds. While the remote desktop has focus, the
 * keys you press are translated the way RDPeek sends them.
 */
export function SessionWindow() {
  const { session } = useDemo();
  const containerRef = useRef<HTMLDivElement>(null);
  const [heldChoices, setHeldChoices] = useState(() => choicesFor(session, null));
  let held = heldChoices;
  if (held.session.attempt !== session.attempt) {
    held = choicesFor(session, held);
    setHeldChoices(held);
  }
  useKeptFocus(containerRef, `${session.attempt} ${session.phase}`);
  return (
    <div ref={containerRef}>
      <SessionWindowOrPlaceholder
        choices={held.choices}
        onChoose={(changes) =>
          setHeldChoices((current) => ({ ...current, choices: { ...current.choices, ...changes } }))
        }
      />
    </div>
  );
}

function SessionWindowOrPlaceholder({
  choices,
  onChoose,
}: {
  choices: WindowChoices;
  onChoose: (changes: Partial<WindowChoices>) => void;
}) {
  const { session, devices, connect, reconnect } = useDemo();
  const { demo: text } = useI18n();
  // As in the app, a session outlives its PC being deleted, but once its
  // window closes there is nothing left to reconnect to.
  const savedDevice = devices.find((device) => device.id === session.device.id);
  const deviceDeleted = !savedDevice;
  // A PC renamed since it connected gives its window the new name at once.
  const name = displayName(savedDevice ?? session.device);
  if (session.phase === "closed" || session.phase === "hidden") {
    return (
      <div className="grid aspect-[16/11] place-items-center rounded-[12px] border border-dashed border-rule p-6 text-center">
        <div>
          <p className="text-ink-3">{text.session.closed}</p>
          {deviceDeleted ? (
            <p className="mt-2 text-ink-3 focus:outline-none" tabIndex={-1} data-takes-focus="">
              {text.session.openAnother}
            </p>
          ) : (
            <button
              type="button"
              data-takes-focus=""
              onClick={() => (session.phase === "hidden" ? connect(session.device) : reconnect())}
              className="text-link mt-2"
            >
              {fill(text.session.connectAgain, { name })}
            </button>
          )}
        </div>
      </div>
    );
  }
  return (
    <SessionWindowContent
      key={session.attempt}
      session={session}
      name={name}
      deviceDeleted={deviceDeleted}
      choices={choices}
      onChoose={onChoose}
    />
  );
}

function SessionWindowContent({
  session,
  name,
  deviceDeleted,
  choices,
  onChoose,
}: {
  session: SessionState;
  name: string;
  deviceDeleted: boolean;
  choices: WindowChoices;
  onChoose: (changes: Partial<WindowChoices>) => void;
}) {
  const demo = useDemo();
  const { ui, demo: text } = useI18n();
  const { device, phase } = session;
  // The program the PC opens in place of its desktop: it has no displays to
  // choose from, and its desktop has the screen's size, not the window's.
  const program = device.remoteApp.enabled ? programName(device.remoteApp.program) : null;
  const { clipboard, audio, matchWindowSize, overlay, statsOpen, hiddenDisplays } = choices;
  // The layout comes with the first frame and goes with the connection.
  const severalDisplays = device.displays.length > 1 && program === null && phase === "active";
  const canMatchWindowSize = !severalDisplays && (program === null || phase === "ended");

  const [menuOpen, setMenuOpen] = useState(false);
  const [temporarySharingEnds, setTemporarySharingEnds] = useState<number | null>(null);
  const [clock, setClock] = useState(0);
  const [metrics, setMetrics] = useState(initialMetrics);
  const [run, setRun] = useState({ open: false, text: "" });
  const [focused, setFocused] = useState(false);
  const [readout, setReadout] = useState<Readout | null>(null);
  const menuButtonRef = useRef<HTMLButtonElement>(null);
  const desktopRef = useRef<HTMLDivElement>(null);
  const heldKeys = useRef(new Set<string>());

  const isActive = phase === "active";
  useEffect(() => {
    if (!isActive) return;
    const timer = window.setInterval(() => {
      setClock(Date.now());
      setMetrics((current) => {
        const fps = 59.4 + Math.random() * 0.8;
        const rxMbps = 1.4 + Math.random() * 4.2;
        return {
          fps,
          decodeMs: 1.6 + Math.random() * 1.3,
          rxMbps,
          frames: current.frames + Math.round(fps),
          wireBytes: current.wireBytes + Math.round((rxMbps * 1_000_000) / 8),
          decodedBytes: current.decodedBytes + Math.round(fps * 230_000),
        };
      });
    }, 1000);
    return () => window.clearInterval(timer);
  }, [isActive]);

  const sharingSecondsLeft =
    temporarySharingEnds !== null && clock > 0
      ? Math.min(TEMPORARY_SHARING_SECONDS, Math.ceil((temporarySharingEnds - clock) / 1000))
      : temporarySharingEnds !== null
        ? TEMPORARY_SHARING_SECONDS
        : null;
  const temporarySharing = sharingSecondsLeft !== null && sharingSecondsLeft > 0 && isActive && !clipboard;
  const isSharing = clipboard || temporarySharing;

  const visibleDisplays = device.displays.filter((display) => !hiddenDisplays.includes(display.number));
  // Sizes go in as text, as the app writes them, so no locale groups their digits.
  const displayTitle = (display: RemoteDisplay) =>
    display.primary
      ? ui("Display %lld — %@ × %@ (Primary)", display.number, String(display.width), String(display.height))
      : ui("Display %lld — %@ × %@", display.number, String(display.width), String(display.height));

  const startTitle =
    phase === "connecting" ? ui("Connecting") : phase === "active" ? ui("Connected") : ui("Reconnect");
  const menuEntries: MenuEntry[] = [
    { type: "item", label: startTitle, disabled: phase !== "ended", onSelect: demo.reconnect },
    { type: "item", label: ui("Disconnect"), disabled: phase === "ended", onSelect: demo.cancelSession },
    { type: "separator" },
    {
      type: "item",
      label: ui("Share Clipboard"),
      checked: isSharing,
      onSelect: () => {
        onChoose({ clipboard: !isSharing });
        setTemporarySharingEnds(null);
      },
    },
    { type: "item", label: ui("Sync Clipboard Now"), disabled: !(isSharing && isActive) },
    {
      type: "item",
      label: temporarySharing
        ? ui("Sharing for %llds", sharingSecondsLeft ?? 0)
        : ui("Share Clipboard for %lld Seconds", TEMPORARY_SHARING_SECONDS),
      // Choosing it again while it runs starts the time over.
      disabled: clipboard || !isActive,
      onSelect: () => {
        const now = Date.now();
        setClock(now);
        setTemporarySharingEnds(now + TEMPORARY_SHARING_SECONDS * 1000);
      },
    },
    { type: "separator" },
    { type: "item", label: ui("Remote Audio"), checked: audio, onSelect: () => onChoose({ audio: !audio }) },
    {
      type: "item",
      label: ui("Match Window Size"),
      checked: matchWindowSize && canMatchWindowSize,
      disabled: !canMatchWindowSize,
      onSelect: () => onChoose({ matchWindowSize: !matchWindowSize }),
    },
    ...(severalDisplays
      ? ([
          {
            type: "item",
            label: ui("Displays"),
            submenu: [
              {
                type: "item",
                label: ui("All Displays"),
                checked: hiddenDisplays.length === 0,
                onSelect: () => onChoose({ hiddenDisplays: [] }),
              },
              { type: "separator" },
              ...device.displays.map(
                (display): MenuEntry => ({
                  type: "item",
                  label: displayTitle(display),
                  checked: !hiddenDisplays.includes(display.number),
                  disabled: visibleDisplays.length === 1 && !hiddenDisplays.includes(display.number),
                  onSelect: () =>
                    onChoose({
                      hiddenDisplays: hiddenDisplays.includes(display.number)
                        ? hiddenDisplays.filter((number) => number !== display.number)
                        : [...hiddenDisplays, display.number],
                    }),
                }),
              ),
            ],
          },
        ] satisfies MenuEntry[])
      : []),
    { type: "separator" },
    { type: "item", label: ui("Performance Overlay"), checked: overlay, onSelect: () => onChoose({ overlay: !overlay }) },
    { type: "item", label: ui("Stats for Nerds"), onSelect: () => onChoose({ statsOpen: true }) },
  ];

  function handleKeyDown(event: KeyboardEvent<HTMLDivElement>) {
    if (!isActive || event.key === "Tab") return;
    event.preventDefault();
    if (MODIFIER_CODES.has(event.code)) {
      heldKeys.current.add(event.code);
      return;
    }
    const key = keyName(event.code, event.key);
    const mac = `${event.ctrlKey ? "⌃" : ""}${event.altKey ? "⌥" : ""}${event.shiftKey ? "⇧" : ""}${event.metaKey ? "⌘" : ""}${key}`;
    const rightOptionOnly = heldKeys.current.has("AltRight") && !heldKeys.current.has("AltLeft");

    if (event.metaKey || event.ctrlKey) {
      const remote = [
        event.metaKey && "Win",
        event.ctrlKey && "Ctrl",
        event.altKey && "Alt",
        event.shiftKey && "Shift",
        key,
      ]
        .filter(Boolean)
        .join(" + ");
      setReadout({ kind: "keys", mac, remote });
      if (event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey && event.code === "KeyR") {
        setRun({ open: true, text: "" });
      }
      return;
    }

    if (run.open) {
      if (event.key === "Escape" || event.key === "Enter") setRun({ open: false, text: "" });
      else if (event.key === "Backspace") setRun((current) => ({ ...current, text: current.text.slice(0, -1) }));
      else if (event.key.length === 1) setRun((current) => ({ ...current, text: (current.text + event.key).slice(-40) }));
    }

    if (event.altKey && !(rightOptionOnly && event.key.length === 1)) {
      setReadout({ kind: "keys", mac, remote: ["Alt", event.shiftKey && "Shift", key].filter(Boolean).join(" + ") });
    } else if (event.key.length === 1) {
      setReadout({ kind: "keys", mac, remote: `“${event.key}”` });
    } else {
      setReadout({ kind: "keys", mac, remote: [event.shiftKey && "Shift", key].filter(Boolean).join(" + ") });
    }
  }

  function closeStats() {
    onChoose({ statsOpen: false });
    menuButtonRef.current?.focus({ preventScroll: true });
  }

  function handleBlur() {
    setFocused(false);
    if (heldKeys.current.size > 0) {
      setReadout({
        kind: "note",
        text: text.session.keysReleased,
      });
    }
    heldKeys.current.clear();
  }

  return (
    <div>
      <div className="mac mac-window relative z-10">
        <div className="flex h-[32px] items-center gap-3 rounded-t-[12px] border-b border-black/60 bg-[#1e1e23] pl-[12px] pr-[10px] text-white">
          <TrafficLights onClose={demo.closeSession} closeLabel={text.session.closeWindow} />
          <span className="min-w-0 flex-1 truncate text-[13px] font-semibold text-white/85">{name}</span>
          <StatusPill phase={phase} />
          <div className="relative">
            <button
              ref={menuButtonRef}
              type="button"
              data-takes-focus={isActive ? "" : undefined}
              title={ui("Session options")}
              aria-label={ui("Session options")}
              aria-haspopup="menu"
              aria-expanded={menuOpen}
              onClick={() => setMenuOpen((open) => !open)}
              className={`grid size-[24px] place-items-center rounded-[6px] text-white/70 hover:bg-white/10 hover:text-white ${
                menuOpen ? "bg-white/10 text-white" : ""
              }`}
            >
              <EllipsisCircleIcon className="size-[16px]" />
            </button>
            {menuOpen ? (
              <MacMenu
                label={ui("Session options")}
                entries={menuEntries}
                anchorRef={menuButtonRef}
                onClose={() => setMenuOpen(false)}
                className="right-0 top-full mt-1.5 text-mac-label"
                submenuSide="left"
              />
            ) : null}
          </div>
        </div>

        <div
          ref={desktopRef}
          className="relative aspect-[16/10] overflow-hidden rounded-b-[12px] bg-[linear-gradient(to_bottom,rgb(23,26,38),rgb(10,10,18))]"
        >
          {phase === "active" && program !== null ? (
            <ProgramOverlay name={name} program={program} onDisconnect={demo.cancelSession} />
          ) : null}

          {phase === "active" && program === null ? (
            <div
              role="application"
              aria-label={fill(text.session.desktop, { name })}
              tabIndex={0}
              onKeyDown={handleKeyDown}
              onKeyUp={(event) => heldKeys.current.delete(event.code)}
              onFocus={() => setFocused(true)}
              onBlur={handleBlur}
              onPointerDown={() => desktopRef.current?.querySelector<HTMLElement>('[role="application"]')?.focus()}
              className="group absolute inset-0 focus:outline-none"
            >
              <RemoteDesktop
                displays={visibleDisplays}
                run={run}
                onCloseRun={() => setRun({ open: false, text: "" })}
              />
              <span
                aria-hidden="true"
                className="pointer-events-none absolute inset-0 hidden rounded-b-[12px] shadow-[inset_0_0_0_3px_color-mix(in_srgb,var(--mac-accent)_55%,transparent)] group-focus-visible:block"
              />
            </div>
          ) : null}

          {phase === "connecting" ? (
            <ConnectingOverlay name={name} host={hostLabel(device)} onCancel={demo.cancelSession} />
          ) : null}
          {phase === "ended" ? (
            <EndedOverlay onClose={demo.closeSession} onReconnect={demo.reconnect} />
          ) : null}

          {overlay && isActive && program === null ? (
            <MetricsChip metrics={metrics} />
          ) : null}

          {statsOpen ? (
            <StatsWindow name={name} phase={phase} metrics={metrics} onClose={closeStats} />
          ) : null}
        </div>
      </div>

      {deviceDeleted && phase !== "ended" ? (
        <p className="mt-3 text-[14px] text-ink-3">
          {fill(text.session.deviceDeleted, { name })}
        </p>
      ) : null}
      <div className="mt-3 min-h-[1.75em] text-[14px] text-ink-3" aria-live="polite">
        {isActive && program !== null ? (
          text.session.program
        ) : (
          <KeyReadout phase={phase} focused={focused} readout={readout} name={name} />
        )}
      </div>
    </div>
  );
}

function MetricsChip({ metrics }: { metrics: Metrics }) {
  return (
    <span className="fade-in pointer-events-none absolute bottom-3 right-3 whitespace-pre rounded-[7px] bg-black/55 px-2.5 py-1.5 font-mono text-[11px] text-white/85 max-sm:text-[9px]">
      {`${metrics.fps.toFixed(1)} fps  ·  decode ${metrics.decodeMs.toFixed(1)} ms  ·  rx ${metrics.rxMbps.toFixed(1)} Mbps  ·  120 Hz`}
    </span>
  );
}

function StatusPill({ phase }: { phase: SessionPhase }) {
  const { ui } = useI18n();
  const { text, color } =
    phase === "connecting"
      ? { text: ui("Connecting"), color: "#ffd60a" }
      : phase === "active"
        ? { text: ui("Connected"), color: "#30d158" }
        : { text: ui("Cancelled"), color: "rgba(255,255,255,0.35)" };
  return (
    <span className="flex shrink-0 items-center gap-1.5 rounded-full bg-white/[0.06] px-[9px] py-[3px]">
      <span className="size-[7px] rounded-full" style={{ background: color, boxShadow: `0 0 3px ${color}` }} />
      <span className="text-[11px] font-medium text-white/55">{text}</span>
    </span>
  );
}

function ConnectingOverlay({ name, host, onCancel }: { name: string; host: string; onCancel: () => void }) {
  const { ui } = useI18n();
  const word = ui("Connecting");
  const [dots, setDots] = useState(1);
  useEffect(() => {
    const timer = window.setInterval(() => setDots((count) => (count % 3) + 1), 450);
    return () => window.clearInterval(timer);
  }, []);

  return (
    <div className="fade-in absolute inset-0 grid place-items-center p-4 text-center">
      <div className="flex flex-col items-center gap-7 max-sm:gap-3">
        <div className="relative grid size-[104px] place-items-center max-sm:size-[60px]">
          {[0, 1, 2].map((ring) => (
            <span
              key={ring}
              className="beacon-ring absolute inset-0 rounded-full border-[1.5px] border-white/35"
              style={{ animationDelay: `${ring * 0.85}s` }}
            />
          ))}
          <span className="absolute inset-0 rounded-full bg-white/[0.06] shadow-[inset_0_0_0_1px_rgba(255,255,255,0.12)]" />
          <DisplayIcon className="relative size-10 text-white/90 [stroke-width:1] max-sm:size-6" />
        </div>
        <div className="space-y-1.5 max-sm:space-y-0.5">
          <p className="text-[17px] font-semibold text-white max-sm:text-[14px]">{name}</p>
          <p className="relative text-white/65 max-sm:text-[11px]">
            <span className="invisible">{word}...</span>
            <span className="absolute inset-y-0 left-0">
              {word}
              {".".repeat(dots)}
            </span>
          </p>
          <p className="text-[12px] text-white/40 max-sm:text-[10px]">{host}</p>
        </div>
        <button
          type="button"
          data-takes-focus=""
          onClick={onCancel}
          className="h-[28px] min-w-[84px] rounded-[7px] bg-white/15 px-4 text-white hover:bg-white/20 max-sm:h-[22px]"
        >
          {ui("Cancel")}
        </button>
      </div>
    </div>
  );
}

/** What the session window shows while a program is open in windows of its own (SessionProgramOverlay). */
function ProgramOverlay({
  name,
  program,
  onDisconnect,
}: {
  name: string;
  program: string;
  onDisconnect: () => void;
}) {
  const { ui } = useI18n();
  return (
    <div className="fade-in absolute inset-0 grid place-items-center p-4 text-center">
      <div className="flex flex-col items-center gap-6 max-sm:gap-3">
        <span className="grid size-[104px] place-items-center rounded-full bg-white/[0.06] shadow-[inset_0_0_0_1px_rgba(255,255,255,0.12)] max-sm:size-[60px] max-[360px]:hidden">
          <WindowIcon className="size-10 text-white/90 [stroke-width:1] max-sm:size-6" />
        </span>
        <div className="space-y-2 max-sm:space-y-0.5">
          <p className="text-[17px] font-semibold text-white max-sm:text-[14px]">{name}</p>
          <p className="max-w-[420px] text-white/60 max-sm:text-[11px]">
            {ui("“%@” is open in windows of its own. Closing this window leaves it open.", program)}
          </p>
        </div>
        <button
          type="button"
          onClick={onDisconnect}
          className="h-[28px] min-w-[84px] rounded-[7px] bg-white/15 px-4 text-white hover:bg-white/20 max-sm:h-[22px]"
        >
          {ui("Disconnect")}
        </button>
      </div>
    </div>
  );
}

function EndedOverlay({ onClose, onReconnect }: { onClose: () => void; onReconnect: () => void }) {
  const { ui } = useI18n();
  return (
    <div className="fade-in absolute inset-0 grid place-items-center p-4 text-center">
      <div className="flex flex-col items-center gap-6 max-sm:gap-3">
        <span className="grid size-[104px] place-items-center rounded-full bg-white/[0.06] shadow-[inset_0_0_0_1px_rgba(255,255,255,0.12)] max-sm:size-[60px]">
          <XmarkCircleIcon className="size-10 text-white/85 [stroke-width:1] max-sm:size-6" />
        </span>
        <div className="space-y-2 max-sm:space-y-0.5">
          <p className="text-[17px] font-semibold text-white max-sm:text-[14px]">{ui("Disconnected")}</p>
          <p className="text-white/60 max-sm:text-[11px]">{ui("Connection cancelled by user.")}</p>
        </div>
        <div className="flex gap-3">
          <button
            type="button"
            onClick={onClose}
            className="h-[28px] min-w-[84px] rounded-[7px] bg-white/15 px-4 text-white hover:bg-white/20 max-sm:h-[22px]"
          >
            {ui("Close")}
          </button>
          <button
            type="button"
            data-takes-focus=""
            onClick={onReconnect}
            className="flex h-[28px] min-w-[110px] items-center justify-center gap-1.5 rounded-[7px] bg-mac-accent px-4 text-white max-sm:h-[22px]"
          >
            <ArrowClockwiseIcon className="size-[13px]" />
            {ui("Reconnect")}
          </button>
        </div>
      </div>
    </div>
  );
}

function StatsWindow({
  name,
  phase,
  metrics,
  onClose,
}: {
  name: string;
  phase: SessionPhase;
  metrics: Metrics;
  onClose: () => void;
}) {
  const { ui, demo: text } = useI18n();
  const dialogRef = useRef<HTMLDivElement>(null);
  useEffect(() => dialogRef.current?.focus({ preventScroll: true }), []);
  const receiving = phase === "active";
  const hasFrames = phase !== "connecting";
  const known = (value: string) => (hasFrames ? value : "none");
  const fps = receiving ? `${metrics.fps.toFixed(1)} fps` : hasFrames ? "0.0 fps" : "none";
  const rx = receiving ? `${metrics.rxMbps.toFixed(1)} Mbps` : hasFrames ? "0.00 Mbps" : "none";
  // Stats for Nerds stays in English, apart from why a session ended.
  const status = [
    receiving ? "Receiving" : phase === "connecting" ? "Connecting" : ui("Cancelled"),
    phase === "connecting" ? "x224-rdp-negotiation" : "rdp-graphics-dynamic-channel",
    fps,
    rx,
  ].join(" - ");
  const rows: [string, string][] = [
    ["Presentation Clock", "window display link"],
    ["Display", "Built-in Retina Display"],
    ["Display Max", "120 Hz"],
    ["Display Link", "120.0 fps"],
    ["Refresh Range", "8.3 ms-41.7 ms, step 4.2 ms"],
    ["Wire RX", rx],
    ["Wire RX Average", known("3.4 Mbps")],
    ["Wire RX Total", formatBytes(hasFrames ? metrics.wireBytes : 0)],
    ["First Frame Latency", known("412.6 ms")],
    ["Rolling FPS", fps],
    ["Average FPS", known("59.8 fps")],
    ["Decode Last", known(`${metrics.decodeMs.toFixed(1)} ms`)],
    ["Decode Average", known("2.2 ms")],
    ["Decode Max", known("9.3 ms")],
    ["Hardware Decoder", hasFrames ? "yes" : "unknown"],
    ["Decoded Frames", String(hasFrames ? metrics.frames : 0)],
    ["Decoded Bytes", formatBytes(hasFrames ? metrics.decodedBytes : 0)],
    ["Skipped Presentation Frames", "0"],
    ["Decode Failures", "0"],
  ];
  return (
    <div
      ref={dialogRef}
      role="dialog"
      aria-label={`${name} Stats for Nerds`}
      tabIndex={-1}
      className="mac mac-window fade-in focus:outline-none absolute right-3 top-3 flex max-h-[calc(100%-24px)] w-[min(300px,calc(100%-24px))] flex-col overflow-hidden"
      onKeyDown={(event) => {
        if (event.key === "Escape") onClose();
      }}
    >
      <div className="flex h-[28px] shrink-0 items-center gap-2.5 border-b border-mac-sep bg-mac-bar px-[10px]">
        <TrafficLights onClose={onClose} closeLabel={text.session.closeStats} />
        <span className="truncate text-[12px] font-semibold text-mac-label-2">{name} Stats for Nerds</span>
      </div>
      <div className="min-h-0 overflow-y-auto p-3 text-[11px]">
        <p className="text-[15px]">{name}</p>
        <p className="mt-0.5 text-mac-label-2">{status}</p>
        <p className="mt-3 text-[12px] font-semibold">Performance</p>
        <dl className="mt-1.5 grid grid-cols-[auto_1fr] gap-x-4 gap-y-[3px]">
          {rows.map(([label, value]) => (
            <Row key={label} label={label} value={value} />
          ))}
        </dl>
      </div>
    </div>
  );
}

function Row({ label, value }: { label: string; value: string }) {
  return (
    <>
      <dt className="text-mac-label-2">{label}</dt>
      <dd className="tabular-nums">{value}</dd>
    </>
  );
}

function KeyReadout({
  phase,
  focused,
  readout,
  name,
}: {
  phase: SessionPhase;
  focused: boolean;
  readout: Readout | null;
  name: string;
}): ReactNode {
  const { demo: text } = useI18n();
  if (phase !== "active") return text.session.keysWaiting;
  if (readout?.kind === "note") return readout.text;
  if (readout?.kind === "keys") {
    return (
      <span className="leading-[1.9]">
        {rich(
          text.session.keysPressed,
          { kbd: (children) => <kbd className="mx-0.5">{children}</kbd> },
          { mac: readout.mac, remote: readout.remote, name },
        )}
      </span>
    );
  }
  if (focused) return text.session.keysFocused;
  return text.session.keysHint;
}

const MODIFIER_CODES = new Set([
  "MetaLeft",
  "MetaRight",
  "ControlLeft",
  "ControlRight",
  "AltLeft",
  "AltRight",
  "ShiftLeft",
  "ShiftRight",
  "CapsLock",
  "Fn",
]);

const NAMED_CODES: Record<string, string> = {
  Space: "Space",
  Enter: "Enter",
  NumpadEnter: "Enter",
  Escape: "Esc",
  Backspace: "Backspace",
  Delete: "Delete",
  ArrowUp: "↑",
  ArrowDown: "↓",
  ArrowLeft: "←",
  ArrowRight: "→",
  Minus: "-",
  Equal: "=",
  BracketLeft: "[",
  BracketRight: "]",
  Backslash: "\\",
  Semicolon: ";",
  Quote: "'",
  Comma: ",",
  Period: ".",
  Slash: "/",
  Backquote: "`",
  Home: "Home",
  End: "End",
  PageUp: "Page Up",
  PageDown: "Page Down",
};

/** The key's name on a US keyboard, from its position, as a scancode names it. */
function keyName(code: string, key: string): string {
  if (code.startsWith("Key")) return code.slice(3);
  if (code.startsWith("Digit")) return code.slice(5);
  if (/^F\d+$/.test(code)) return code;
  return NAMED_CODES[code] ?? (key.length === 1 ? key.toUpperCase() : key);
}

function formatBytes(bytes: number): string {
  if (bytes === 0) return "Zero KB";
  if (bytes >= 1e9) return `${(bytes / 1e9).toFixed(2)} GB`;
  if (bytes >= 1e6) return `${(bytes / 1e6).toFixed(1)} MB`;
  return `${Math.round(bytes / 1e3)} KB`;
}
