"use client";

import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import {
  EMPTY_DRAFT,
  displayName,
  initialDevices,
  newDeviceDisplays,
  type DemoDevice,
  type DeviceDraft,
} from "@/lib/devices";
import { useI18n } from "../I18n";

/** "hidden": the session window was closed while a program shows in windows of its own, which leaves the program open. */
export type SessionPhase = "connecting" | "active" | "ended" | "closed" | "hidden";

export interface SessionState {
  /** The PC as it was when the session started, so deleting it leaves the window as is. */
  device: DemoDevice;
  phase: SessionPhase;
  /** Bumped by every connect, so the connection starts over. */
  attempt: number;
  /** Bumped when another window opens; what is chosen in its menu lasts as long as it. */
  windowId: number;
}

/** Defaults for New PCs, in Settings, which a new PC's sheet starts with (NewDeviceDefaults). */
export type NewDeviceDefaults = Pick<DeviceDraft, "clipboard" | "audio" | "acceptUntrusted" | "timeout">;

interface DemoValue {
  devices: DemoDevice[];
  /** Seconds since the page loaded, a few seconds coarse. */
  elapsed: number;
  session: SessionState;
  newDeviceDefaults: NewDeviceDefaults;
  setNewDeviceDefaults: (defaults: NewDeviceDefaults) => void;
  addDevice: (draft: DeviceDraft, hue: number) => DemoDevice;
  updateDevice: (id: string, draft: DeviceDraft) => DemoDevice | undefined;
  duplicateDevice: (id: string) => void;
  deleteDevice: (id: string) => void;
  recolor: (id: string) => void;
  connect: (device: DemoDevice) => void;
  cancelSession: () => void;
  reconnect: () => void;
  closeSession: () => void;
}

const DemoContext = createContext<DemoValue | null>(null);

const CONNECT_DURATION_MS = 1700;
const TICK_SECONDS = 5;

let nextDeviceNumber = 1;

export function DemoProvider({ children }: { children: ReactNode }) {
  const { ui } = useI18n();
  const [devices, setDevices] = useState(initialDevices);
  const [elapsed, setElapsed] = useState(0);
  const [session, setSession] = useState<SessionState>({
    device: initialDevices[0],
    phase: "active",
    attempt: 0,
    windowId: 0,
  });
  const [newDeviceDefaults, setNewDeviceDefaults] = useState<NewDeviceDefaults>({
    clipboard: EMPTY_DRAFT.clipboard,
    audio: EMPTY_DRAFT.audio,
    acceptUntrusted: EMPTY_DRAFT.acceptUntrusted,
    timeout: EMPTY_DRAFT.timeout,
  });

  useEffect(() => {
    const started = Date.now();
    const timer = window.setInterval(() => {
      setElapsed(Math.floor((Date.now() - started) / 1000));
    }, TICK_SECONDS * 1000);
    return () => window.clearInterval(timer);
  }, []);

  const connectingAttempt = session.phase === "connecting" ? session.attempt : null;
  useEffect(() => {
    if (connectingAttempt === null) return;
    const timer = window.setTimeout(() => {
      setSession((current) =>
        current.attempt === connectingAttempt && current.phase === "connecting"
          ? { ...current, phase: "active" }
          : current,
      );
    }, CONNECT_DURATION_MS);
    return () => window.clearTimeout(timer);
  }, [connectingAttempt]);

  const connect = useCallback(
    (device: DemoDevice) => {
      // Connecting to a PC that is connected only brings its window
      // forward, or back when it hides behind its program's windows.
      const isSamePC = session.device.id === device.id;
      if (isSamePC && session.phase !== "ended" && session.phase !== "closed") {
        if (session.phase === "hidden") setSession((current) => ({ ...current, phase: "active" }));
        return;
      }
      setDevices((current) =>
        current.map((candidate) =>
          candidate.id === device.id ? { ...candidate, lastUsedAt: elapsed } : candidate,
        ),
      );
      setSession((current) => ({
        device,
        phase: "connecting",
        attempt: current.attempt + 1,
        windowId: isSamePC && session.phase === "ended" ? current.windowId : current.windowId + 1,
      }));
    },
    [elapsed, session],
  );

  const value = useMemo<DemoValue>(
    () => ({
      devices,
      elapsed,
      session,
      newDeviceDefaults,
      setNewDeviceDefaults,
      addDevice(draft, hue) {
        const device: DemoDevice = {
          ...draft,
          id: `added-${nextDeviceNumber++}`,
          hue,
          lastUsedAt: null,
          displays: newDeviceDisplays(),
        };
        setDevices((current) => [...current, device]);
        return device;
      },
      updateDevice(id, draft) {
        const existing = devices.find((device) => device.id === id);
        if (!existing) return undefined;
        const updated = { ...existing, ...draft };
        setDevices((current) => current.map((device) => (device.id === id ? updated : device)));
        return updated;
      },
      duplicateDevice(id) {
        const original = devices.find((device) => device.id === id);
        if (!original) return;
        const copy: DemoDevice = {
          ...original,
          id: `added-${nextDeviceNumber++}`,
          name: ui("%@ Copy", displayName(original)),
          hue: Math.random(),
          lastUsedAt: null,
        };
        setDevices((current) => [...current, copy]);
      },
      deleteDevice(id) {
        setDevices((current) => current.filter((device) => device.id !== id));
      },
      recolor(id) {
        setDevices((current) =>
          current.map((device) =>
            device.id === id ? { ...device, hue: (device.hue + 0.12 + Math.random() * 0.76) % 1 } : device,
          ),
        );
      },
      connect,
      cancelSession() {
        setSession((current) =>
          current.phase === "connecting" || current.phase === "active" ? { ...current, phase: "ended" } : current,
        );
      },
      reconnect() {
        // With the PC's settings as they are now, or as they were if it was deleted.
        connect(devices.find((device) => device.id === session.device.id) ?? session.device);
      },
      closeSession() {
        setSession((current) => ({
          ...current,
          phase: current.phase === "active" && current.device.remoteApp.enabled ? "hidden" : "closed",
        }));
      },
    }),
    [devices, elapsed, session, newDeviceDefaults, connect, ui],
  );

  return <DemoContext.Provider value={value}>{children}</DemoContext.Provider>;
}

export function useDemo(): DemoValue {
  const value = useContext(DemoContext);
  if (!value) throw new Error("useDemo needs a DemoProvider");
  return value;
}
