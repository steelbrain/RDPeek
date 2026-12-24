"use client";

import { useState } from "react";
import { EMPTY_DRAFT, displayName } from "@/lib/devices";
import { fill } from "@/lib/i18n/format";
import { useI18n } from "../I18n";
import { DeviceEditorSheet } from "./DeviceEditorSheet";
import { useDemo } from "./DemoState";

/** The Add PC sheet on its own; what it saves joins the grid at the top of the page. */
export function AddPCDemo() {
  const demo = useDemo();
  const { demo: text } = useI18n();
  const [form, setForm] = useState({
    key: 0,
    hue: 0.62,
    defaults: demo.newDeviceDefaults,
    edited: false,
    // Not as the page loads, but once one is saved and the next opens.
    takesFocus: false,
  });
  const [status, setStatus] = useState<string | null>(null);

  // New defaults from Settings show in a sheet nothing was done in yet; one
  // being filled in keeps its own, as a sheet that is open in the app does.
  if (!form.edited && form.defaults !== demo.newDeviceDefaults) {
    setForm({ ...form, key: form.key + 1, defaults: demo.newDeviceDefaults, takesFocus: false });
  }

  function reset() {
    setForm((current) => ({
      key: current.key + 1,
      hue: Math.random(),
      defaults: demo.newDeviceDefaults,
      edited: false,
      takesFocus: true,
    }));
  }

  function markEdited() {
    setForm((current) => (current.edited ? current : { ...current, edited: true }));
  }

  return (
    // Typing is noted as the event bubbles: in the capture phase the sheet
    // would render before its field has the new text, and drop it. A click is
    // noted before the sheet's buttons act on it, so Cancel's reset comes last.
    <div onInput={markEdited} onClickCapture={markEdited}>
      <DeviceEditorSheet
        key={form.key}
        initial={{ ...EMPTY_DRAFT, ...form.defaults }}
        hue={form.hue}
        isNew
        takesFocus={form.takesFocus ? "sheet" : undefined}
        onCancel={() => {
          reset();
          setStatus(null);
        }}
        onSave={(draft) => {
          demo.addDevice(draft, form.hue);
          setStatus(fill(text.addPC.added, { name: displayName(draft) }));
          reset();
        }}
        onSaveAndConnect={(draft) => {
          demo.connect(demo.addDevice(draft, form.hue));
          setStatus(fill(text.addPC.addedAndConnecting, { name: displayName(draft) }));
          reset();
        }}
      />
      <p className="mt-3 min-h-[1.5em] text-[14px] text-ink-3" aria-live="polite">
        {status ?? text.addPC.caption}
      </p>
    </div>
  );
}
