"use client";

import { useEffect, useId, useRef, useState, type RefObject } from "react";
import {
  EXAMPLE_FOLDERS,
  RESOLUTIONS,
  TIMEOUT_RANGE,
  deviceGradient,
  monogram,
  programName,
  type DeviceDraft,
  type SharedFolder,
} from "@/lib/devices";
import { useI18n } from "../I18n";
import { FormSection, PopUpRow, Row, StepperRow, SwitchRow } from "./MacForm";
import { FolderIcon, MinusCircleIcon } from "./MacUI";

/** Stands in for the saved password the app reads from the Keychain, which shows as dots. */
const SAVED_PASSWORD = "saved-password";

/** The limits of a RemoteApp's program and directory, and of its arguments (RemoteAppSettings). */
const MAX_PATH_LENGTH = 260;
const MAX_ARGUMENTS_LENGTH = 8000;

/**
 * The Add PC / Edit PC sheet, after DeviceEditorSheet.swift: the same
 * fields, prompts and validation, and a tile preview that follows the name
 * (or the host) as you type.
 */
export function DeviceEditorSheet({
  initial,
  hue,
  isNew,
  isModal = false,
  takesFocus = isModal ? "name" : undefined,
  onCancel,
  onSave,
  onSaveAndConnect,
  className = "",
}: {
  initial: DeviceDraft;
  hue: number;
  isNew: boolean;
  /** Whether it is over a window it takes over, as in the app, rather than on the page by itself. */
  isModal?: boolean;
  /** What gets the keyboard as it opens: the first field, as in the app, or the sheet itself. */
  takesFocus?: "name" | "sheet";
  onCancel: () => void;
  onSave: (draft: DeviceDraft) => void;
  onSaveAndConnect: (draft: DeviceDraft) => void;
  className?: string;
}) {
  const { ui, demo: text } = useI18n();
  const [name, setName] = useState(initial.name);
  const [host, setHost] = useState(initial.host);
  const [portText, setPortText] = useState(String(initial.port));
  const [username, setUsername] = useState(initial.username);
  const [domain, setDomain] = useState(initial.domain);
  const [password, setPassword] = useState(initial.rememberPassword ? SAVED_PASSWORD : "");
  const [rememberPassword, setRememberPassword] = useState(initial.rememberPassword);
  const [clipboard, setClipboard] = useState(initial.clipboard);
  const [audio, setAudio] = useState(initial.audio);
  const [macLayout, setMacLayout] = useState(initial.macLayout);
  const [resolution, setResolution] = useState(initial.resolution);
  const [acceptUntrusted, setAcceptUntrusted] = useState(initial.acceptUntrusted);
  const [timeout, setTimeoutSeconds] = useState(initial.timeout);
  const [sharedFolders, setSharedFolders] = useState(initial.sharedFolders);
  const [remoteApp, setRemoteApp] = useState(initial.remoteApp);
  const [validationMessage, setValidationMessage] = useState<string | null>(null);
  const nameRef = useRef<HTMLInputElement>(null);
  const sheetRef = useRef<HTMLDivElement>(null);
  const shareButtonRef = useRef<HTMLButtonElement>(null);
  const nextFolder = EXAMPLE_FOLDERS.find((folder) => !sharedFolders.some((shared) => shared.path === folder.path));

  useEffect(() => {
    if (takesFocus) (takesFocus === "name" ? nameRef : sheetRef).current?.focus({ preventScroll: true });
    // Only as the sheet opens.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const previewName = name.trim() || host.trim() || ui("New PC");
  const canSave = host.trim().length > 0;

  function draft(): DeviceDraft | null {
    const port = /^\d+$/.test(portText.trim()) ? Number(portText.trim()) : NaN;
    if (!(port > 0 && port <= 65535)) {
      setValidationMessage(ui("Port must be a number between 1 and 65535."));
      return null;
    }
    const program = remoteApp.program.trim();
    const workingDirectory = remoteApp.workingDirectory.trim();
    if (remoteApp.enabled && (!program || !programName(program))) {
      setValidationMessage(ui("Enter the program to open, or turn off “Open a program instead of the desktop”."));
      return null;
    }
    if (
      remoteApp.enabled &&
      (program.length > MAX_PATH_LENGTH ||
        remoteApp.arguments.length > MAX_ARGUMENTS_LENGTH ||
        workingDirectory.length > MAX_PATH_LENGTH)
    ) {
      setValidationMessage(
        ui(
          "The program, its arguments or its working directory is too long. A path can have 260 characters, and the arguments 8000.",
        ),
      );
      return null;
    }
    const account = `${domain.trim()}\\${username.trim()}`;
    const keepsSavedPassword =
      initial.rememberPassword && account === `${initial.domain.trim()}\\${initial.username.trim()}`;
    if (rememberPassword && !username.trim()) {
      setValidationMessage(ui("A username is required to remember the password in Keychain."));
      return null;
    }
    if (rememberPassword && !password && !keepsSavedPassword) {
      setValidationMessage(ui("Enter a password to remember, or turn off “Remember password in Keychain”."));
      return null;
    }
    setValidationMessage(null);
    return {
      name,
      host: host.trim(),
      port,
      username,
      domain,
      rememberPassword,
      clipboard,
      audio,
      macLayout,
      acceptUntrusted,
      timeout,
      resolution,
      sharedFolders,
      remoteApp: { ...remoteApp, program, workingDirectory },
    };
  }

  function save(andConnect: boolean) {
    if (!canSave) return;
    const result = draft();
    if (!result) return;
    if (andConnect) onSaveAndConnect(result);
    else onSave(result);
  }

  return (
    <div
      ref={sheetRef}
      role="dialog"
      aria-modal={isModal || undefined}
      tabIndex={-1}
      aria-label={isNew ? ui("Add PC") : ui("Edit PC")}
      onKeyDown={(event) => {
        // Return and Escape also end what an input method is composing;
        // Safari sends that Return as key code 229, after the composition.
        if (event.nativeEvent.isComposing || event.keyCode === 229) return;
        if (event.key === "Escape") {
          event.stopPropagation();
          onCancel();
        } else if (event.key === "Enter" && !(event.target instanceof HTMLButtonElement)) {
          event.preventDefault();
          save(true);
        }
      }}
      className={`mac flex h-[540px] w-full max-w-[460px] flex-col overflow-hidden rounded-[12px] bg-mac-sheet shadow-[var(--mac-shadow)] focus:outline-none ${className}`}
    >
      <div className="flex items-center gap-3.5 px-5 pb-3 pt-5">
        <div
          className="device-tile-color grid size-14 shrink-0 place-items-center rounded-[12px]"
          style={{ background: deviceGradient(hue) }}
        >
          <span className="font-rounded text-[20px] font-semibold text-white">{monogram(previewName, ui("PC"))}</span>
        </div>
        <div className="min-w-0">
          <p className="truncate text-[15px] font-semibold">{previewName}</p>
          <p className="text-[11px] text-mac-label-2">{isNew ? ui("New PC") : ui("Edit PC")}</p>
        </div>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto px-5 pb-5">
        <FormSection title={ui("PC")}>
          <TextRow
            label={ui("Name")}
            value={name}
            onChange={setName}
            placeholder={ui("Optional, e.g. Build Server")}
            inputRef={nameRef}
          />
          <TextRow label={ui("Host")} value={host} onChange={setHost} placeholder={ui("hostname or IP address")} />
          <TextRow label={ui("Port")} value={portText} onChange={setPortText} inputMode="numeric" />
        </FormSection>

        <FormSection title={ui("Credentials")}>
          <TextRow label={ui("Username")} value={username} onChange={setUsername} />
          <TextRow label={ui("Domain")} value={domain} onChange={setDomain} placeholder={ui("Optional")} />
          <TextRow label={ui("Password")} value={password} onChange={setPassword} secure />
          <SwitchRow
            label={ui("Remember password in Keychain")}
            checked={rememberPassword}
            onChange={setRememberPassword}
          />
        </FormSection>

        <FormSection title={ui("Options")}>
          <SwitchRow label={ui("Share clipboard")} checked={clipboard} onChange={setClipboard} />
          <SwitchRow label={ui("Play remote audio")} checked={audio} onChange={setAudio} />
          <SwitchRow
            label={ui("Type with this Mac's keyboard layout")}
            checked={macLayout}
            onChange={setMacLayout}
            help={ui(
              "Sends the text you type as this Mac's keyboard layout types it, instead of as keys the remote computer's own layout turns into text. Turn it on when typing gives other characters on the remote desktop, as in a Windows session that kept the layout it started with. Leave it off for an input method on the remote computer, which needs the keys. Shortcuts go as keys either way, and a change applies to this PC's open window at once.",
            )}
          />
          <PopUpRow
            label={ui("Resolution")}
            value={resolution ?? "default"}
            options={[
              { value: "default", title: ui("Default") },
              ...RESOLUTIONS.map(({ mode, title }) => ({ value: mode, title: ui(title) })),
            ]}
            onChange={(value) => setResolution(value === "default" ? null : value)}
            help={ui(
              "Default follows Resolution in Settings. Fast, Balanced or Quality is this PC's own, and applies to its open window at once.",
            )}
          />
          <SwitchRow
            label={ui("Accept untrusted certificates")}
            checked={acceptUntrusted}
            onChange={setAcceptUntrusted}
            help={ui(
              "Connect even when neither this Mac nor RDPeek trusts the server's certificate, and send your credentials without asking. Anyone able to intercept the connection could pose as the server and capture them. A certificate that replaced one you trusted is still refused.",
            )}
          />
          <StepperRow
            label={ui("Connection timeout: %llds", timeout)}
            value={timeout}
            range={TIMEOUT_RANGE}
            onChange={setTimeoutSeconds}
            increaseLabel={text.sheet.increaseTimeout}
            decreaseLabel={text.sheet.decreaseTimeout}
          />
        </FormSection>

        <FormSection
          title={ui("Shared Folders")}
          footer={ui(
            "While connected, the remote computer can read, change and delete everything in these folders. Windows lists them in File Explorer under This PC. A change applies from the next connection.",
          )}
        >
          {sharedFolders.map((folder) => (
            <SharedFolderRow
              key={folder.path}
              folder={folder}
              onRemove={() => {
                setSharedFolders(sharedFolders.filter((shared) => shared.path !== folder.path));
                shareButtonRef.current?.focus({ preventScroll: true });
              }}
            />
          ))}
          <Row>
            {/* aria-disabled, so the last click doesn't lose the keyboard. */}
            <button
              ref={shareButtonRef}
              type="button"
              className="mac-button aria-disabled:text-mac-label-3"
              aria-disabled={!nextFolder}
              onClick={() => {
                if (nextFolder) setSharedFolders([...sharedFolders, nextFolder]);
              }}
            >
              {ui("Share a Folder…")}
            </button>
          </Row>
        </FormSection>

        <FormSection
          title="RemoteApp"
          footer={ui(
            "Shows the program's windows among this Mac's own. Enter its path on the PC, or || and the alias it is published under. Windows opens only programs its administrator has allowed. If the windows are half their size, as with xrdp, set Resolution to Fast.",
          )}
        >
          <SwitchRow
            label={ui("Open a program instead of the desktop")}
            checked={remoteApp.enabled}
            onChange={(enabled) => setRemoteApp({ ...remoteApp, enabled })}
          />
          {remoteApp.enabled ? (
            <>
              <TextRow
                label={ui("Program")}
                value={remoteApp.program}
                onChange={(program) => setRemoteApp({ ...remoteApp, program })}
                placeholder="||WordPad"
              />
              <TextRow
                label={ui("Arguments")}
                value={remoteApp.arguments}
                onChange={(value) => setRemoteApp({ ...remoteApp, arguments: value })}
                placeholder={ui("Optional")}
              />
              <TextRow
                label={ui("Working Directory")}
                value={remoteApp.workingDirectory}
                onChange={(workingDirectory) => setRemoteApp({ ...remoteApp, workingDirectory })}
                placeholder={ui("Optional")}
              />
            </>
          ) : null}
        </FormSection>
      </div>

      <div className="border-t border-mac-sep bg-mac-bar p-4">
        {validationMessage ? (
          <p role="alert" className="mb-3 flex items-center gap-1.5 text-[12px]">
            <span className="text-[#ffcc00]" aria-hidden="true">
              ▲
            </span>
            {validationMessage}
          </p>
        ) : null}
        {/* On a phone, the longer languages' buttons take two lines. */}
        <div className="flex flex-wrap items-center justify-end gap-2">
          <button type="button" className="mac-button mr-auto" onClick={onCancel}>
            {ui("Cancel")}
          </button>
          <button type="button" className="mac-button" disabled={!canSave} onClick={() => save(false)}>
            {ui("Save")}
          </button>
          <button type="button" className="mac-button mac-button-prominent" disabled={!canSave} onClick={() => save(true)}>
            {ui("Save & Connect")}
          </button>
        </div>
      </div>
    </div>
  );
}

/** One shared folder: where it is on the Mac, and the name the remote computer finds it under. */
function SharedFolderRow({ folder, onRemove }: { folder: SharedFolder; onRemove: () => void }) {
  const { ui } = useI18n();
  return (
    <Row>
      <span className="flex min-w-0 items-center gap-2.5">
        <FolderIcon className="size-4 shrink-0 text-mac-label-2" />
        <span className="min-w-0">
          <span className="block truncate">{folder.path}</span>
          <span className="block truncate text-[11px] text-mac-label-2">{`\\\\tsclient\\${folder.drive}`}</span>
        </span>
      </span>
      <button
        type="button"
        title={ui("Stop sharing this folder")}
        aria-label={ui("Stop sharing this folder")}
        onClick={onRemove}
        className="grid size-[22px] shrink-0 place-items-center rounded-[5px] text-mac-label-2 hover:text-mac-label"
      >
        <MinusCircleIcon className="size-4" />
      </button>
    </Row>
  );
}

function TextRow({
  label,
  value,
  onChange,
  placeholder,
  secure = false,
  inputMode,
  inputRef,
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
  placeholder?: string;
  secure?: boolean;
  inputMode?: "numeric";
  inputRef?: RefObject<HTMLInputElement | null>;
}) {
  const id = useId();
  return (
    <Row>
      <label htmlFor={id} className="shrink-0">
        {label}
      </label>
      <input
        ref={inputRef}
        id={id}
        type={secure ? "password" : "text"}
        value={value}
        onChange={(event) => onChange(event.target.value)}
        placeholder={placeholder}
        inputMode={inputMode}
        autoComplete="off"
        autoCapitalize="off"
        autoCorrect="off"
        spellCheck={false}
        data-1p-ignore
        data-lpignore="true"
        className="min-w-0 flex-1 bg-transparent text-right text-[13px] text-mac-label placeholder:text-mac-label-3 focus:outline-none"
      />
    </Row>
  );
}
