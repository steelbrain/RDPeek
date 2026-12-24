# Changelog

## Unreleased

Shared folders, single programs as RemoteApps and the App Sandbox, on
RDPKit 0.11.1.

### Security

- RDPeek runs in the App Sandbox. It can reach the network, its own
  data, the Keychain items it is allowed to read, files copied to the
  clipboard and the folders you share with a PC, but not the rest of your
  files. Thanks to @adamgrav, who added it.
- Saved PCs, settings and trusted certificates move into the sandbox the
  first time this version opens. They are copied once: an older RDPeek
  opened later shows them as they were before, and changes made in it do
  not come over. RDPeek starts in the language last picked in its own
  Settings; one set for it in System Settings has to be set again.
- macOS refuses to run a script copied from a remote computer, or written
  by one into a shared folder, until its quarantine is removed, as with
  files from other sandboxed apps.

### Connecting

- A connection lost while RDPeek was sending, during the TLS handshake or
  just after the credentials went out is reported as lost, rather than as
  the server ending the session or refusing the sign-in, and the server's
  own reason for ending a session is no longer lost when it closes the
  connection at once.
- A server that passes the session on to its session 0, as Azure Virtual
  Desktop's do, no longer gets asked for that session, which it refuses to
  a user who isn't an administrator. Thanks to @mcuelenaere, who fixed it
  in RDPKit.
- A session no longer slows down while RDPeek's windows are covered or
  hidden: macOS put the app to nap then, though the remote computer may
  be copying files. A copy of 20 MB from a shared folder that takes 2
  seconds took 50.
- “Network hiccup — retrying” goes away once the server answers. It stayed
  until the desktop showed.
- xrdp connections no longer end with "The remote computer sent
  something RDPeek cannot handle." before the desktop shows: RDPKit 0.10.0
  ignores a length field that xrdp fills in for data that isn't
  compressed, where Windows leaves it zero. Thanks to @vchaindz, who
  fixed it in RDPKit.
- A Windows Server 2008 that answers with CredSSP 5 no longer refuses
  a correct password with "The remote computer did not accept the
  sign-in.": RDPKit sends CredSSP 6 in each of its messages, as FreeRDP
  does, instead of switching to the server's version partway through.
  Thanks to @BrooklynBanana, who reported, measured and tested it in
  RDPKit.

### Sessions

- Shared Folders, in a PC's settings, gives its sessions folders of this
  Mac. Windows lists them in File Explorer under This PC, and the
  settings show the `\\tsclient` name of each. While connected, the
  remote computer can read, change and delete everything in a shared
  folder, and nothing outside it. A change applies from the next
  connection, and a message says when a folder was not found on the Mac
  or the remote computer refused it.
- “Open a program instead of the desktop”, in a PC's settings and off by
  default, opens one program as a RemoteApp: its windows show among this
  Mac's own, and the session window hides while they do. It comes back
  when the PC needs you at its desktop, such as to sign in or unlock it,
  or with Show Session Window in the Session menu. The session ends
  shortly after the program's last window closes. Windows opens only
  programs its administrator has allowed. Messages that a session's
  window shows, such as for the clipboard, show at the bottom of the
  screen while that window is hidden.
- Alt chords reach a full-screen Microsoft Remote Desktop inside the
  session: RDPeek sends what follows a newly pressed Alt at least 50 ms
  after it, as that client's keyboard hook loses an Alt that arrives with
  the next key. Thanks to @BrooklynBanana, who reported it and found the
  fix in RDPKit.
- A key or mouse button let go while the server resizes the desktop no
  longer stays down on the server.
- The desktop no longer goes black around an update, or misses video,
  when the server moves video between surfaces, and a keyframe RDPeek asks
  for too soon after another is asked for once it is due.
- A click on the edge of a remote pixel lands on that pixel, and the top
  row of the desktop takes the mouse at every window size.
- Match Window Size works with servers built on Weston, which refused
  every size sent without the display's physical size.
- A session whose frames come faster than this Mac shows them no longer
  fills its memory.
- A PC's Options have “Type with this Mac's keyboard layout”, off by
  default. It sends typed text as the Mac's layout types it, for a
  remote session that types other characters, such as a Windows session
  that kept the layout it started with. An input method on the remote
  computer needs it off, and shortcuts with ⌘ or ⌃ go as keys either
  way. A change applies to the PC's open window at once. Help's
  Troubleshooting names it for letters that land on the wrong keys.
  Thanks to @cioxideru, who added it to RDPKit.
- Full-color H.264 (AVC444) frames are rebuilt on the GPU into reused
  pixel buffers instead of a new one each frame. RDPKit measured one
  2560 × 1600 AVC444v2 frame at 0.34 ms instead of 0.70 ms on an M5
  Pro. Thanks to @cioxideru, who made the change in RDPKit.

### Connection Center and Settings

- Reopen Now, after choosing another language in Settings, no longer
  leaves the old RDPeek hanging when a session is open.
- A PC's card says “Last used 1 sec. ago” rather than “in 0 sec.” right
  after connecting, and the time goes on counting while the window is
  open.
- PCs sort by name as Finder sorts files, so “PC 2” comes before “PC 10”.
- Search finds a PC by all that its card shows, the port included.
- Add PC is disabled while the saved PC list can't be read, as the new PC
  could not be saved.
- A Resolution choice that only a newer RDPeek knows is kept when this
  one saves the PC.

### Accessibility

- VoiceOver says why the sign-in asks again and why a session ended.

### Languages

- The certificate warning shows the whole SHA-256 fingerprint. In French,
  Italian, Portuguese (Brazil) and Russian its end was cut off.
- Corrections in every language other than English. Help names the
  keychain prompt's Always Allow button as macOS does in Italian,
  Portuguese (Brazil) and Russian. Italian and Portuguese (Brazil) call
  displays what current macOS calls them, as do Italian and Spanish for
  keyboard shortcuts and Simplified Chinese for Save. Sentences that
  were mistranslated or ambiguous, such as Simplified Chinese text that
  read as shutting the PC down, are reworded.
- Help's Keyboard Shortcuts list shows the Return and Delete keys as ↩
  and ⌫, as menus do, instead of their English names. Its section on
  connecting is titled Connecting to a PC, so it no longer shares its
  wording with the Connecting status.
- The warning for an untrusted certificate, with its SHA-256
  fingerprint, and the reason a refused certificate ended a connection
  are each translated as whole sentences, so Simplified Chinese and
  Japanese no longer show a space after a full stop in them.

## 1.4.0

Seven more languages, a Resolution choice for the remote desktop, and
Remote Desktop Session Host connections, on RDPKit 0.9.2.

### Languages

- RDPeek is in French, Italian, Japanese, Portuguese (Brazil),
  Russian, Simplified Chinese and Spanish as well as English. It
  follows the Mac's language; Language in Settings picks one, which
  shows once RDPeek is opened again, and a language set for RDPeek in
  System Settings later takes over from it. Stats for Nerds stays in
  English, apart from a session's status and why it ended. Thanks to
  @leros1337 for the Russian translation and the Language setting
  (#10).

### Connecting

- A Windows Remote Desktop Session Host that licenses the connection no
  longer fails it as a protocol violation: RDPKit reads the RSA key of
  the server's licensing certificate itself. Thanks to @leros1337, who
  fixed it in RDPKit.

### Sessions

- Settings has a Resolution choice for all PCs: Fast, Balanced or
  Quality. It sets the size a desktop that follows the window asks
  for. Quality, the default, asks for every pixel of the window, as
  before. Balanced asks for up to 1.5 times the window's size in
  points, and Fast for its size in points at 100%; both are scaled up
  to fit. Thanks to @leros1337 for the feature (#9).
- On a Retina display, Balanced asks for a little over half the pixels
  and Fast for a quarter, fewer for the server to encode and send. On a
  display that isn't Retina (HiDPI), or with a PC that can't resize its
  desktop, the three are the same.
- A change reaches an open session without reconnecting while Match
  Window Size is on and the remote desktop has one display, and
  otherwise once it follows the window again. Stats for Nerds names the
  mode each requested size came from.
- Each PC has a Resolution choice of its own, under Options in its
  settings. Default, for new and existing PCs, follows the one in
  Settings; Fast, Balanced or Quality is used for that PC instead, and
  a change saved to it applies to its open window at once.

## 1.3.2

xrdp connections, on RDPKit 0.9.1.

### Connecting

- xrdp no longer closes the connection early in sign-in: RDPeek sends
  a flag xrdp requires.

## 1.3.1

Clipboard files of any size, and their paste progress, on RDPKit 0.9.0.

### Clipboard

- Copied files have no size limit either way; it was 32 MiB. Files are
  read from disk as the remote computer asks for them, and a download
  writes each piece to disk as it arrives, asking for up to 8 MiB at a
  time while the server answers quickly. gnome-remote-desktop 51 can't
  send its files past 2 GiB, which fail with a notice.
- Files copied while connected to a remote computer that doesn't accept
  them, such as KRdp, get a notice; they were offered and dropped. A
  file over 4 GiB, for a server without large-file support, is refused
  with a notice that names it.
- While the remote computer pastes files copied on the Mac, a notice
  says which file it is on, for many files once per tenth of them, and
  another says when it has them all.

## 1.3.0

Connecting, input, session, and clipboard fixes, on RDPKit 0.7.0.

### Connecting

- GNOME Remote Login gets past the system sign-in to the user's
  desktop.
- Windows 11 sessions no longer end when the server confirms graphics
  with both AVC flags, and Network Level Authentication works with
  certificates signed with RSASSA-PSS and SHA-384 or SHA-512.
- A remote computer that signs in with an outdated version of Network
  Level Authentication, CredSSP 2, 3 or 4 without the 2018 update, is
  refused before any password is sent. Connect Anyway, under the
  message, signs in with it for that one connection. A server the
  session is passed on to, such as by a load balancer, is refused
  without that offer.
- A password typed at sign-in is kept only when the server checked it
  before showing the desktop. For servers that don't, such as xrdp,
  save the password in the PC's settings.
- Remember in Keychain on the sign-in sheet applies to the PC's own
  account, and a PC added with just a host takes the account of a
  sign-in the server checked.
- A password changed in a PC's settings is used by its open window
  from the next connection, and unchecking Remember in Keychain at
  sign-in forgets the saved password even when RDPeek couldn't read
  it.
- Connection errors say more: a host that answers as another service,
  such as SSH, is said not to be a Remote Desktop server, one that
  stops answering during setup may be at its connection limit or
  behind a firewall, and a server that closes the connection early in
  sign-in no longer asks for the password again.
- While RDPeek tries again to reach a PC that did not answer, the
  connecting screen says which try it is, such as “retrying (2 of 3)”.

### Remote input

- ⌃ and ⌘ shortcuts land on the keys they are labelled on with
  Turkish F, German – Standard, Slovenian – QWERTZ, ABC – QWERTZ,
  ABC – AZERTY, Romanian, Finnish – Extended, Latvian, Albanian,
  Hungarian – QWERTY, Lithuanian, Lithuanian – ĄŽERTY and
  Kabyle – AZERTY. A Windows session left signed in from before keeps
  its old layout, so sign out of it once.
- With a Japanese input source on the ABC or US layout, the remote
  desktop gets a Japanese keyboard, so 英数 and かな turn its input method
  off and on. On JIS keyboards they no longer type a space, and the
  keypad comma types “,”.
- ⌘-scroll reaches the remote as the Windows key with the wheel.
- Releasing ⌘ or right ⌥ after ⇧, ⌃ or left ⌥, or during a drag, no
  longer taps the Windows key or Alt, and keys held as a menu opens no
  longer stay down on the remote.
- Scrolling a window in the background scrolls what is under the
  pointer, and the desktop's top row of pixels takes the pointer when
  the desktop fills the window.

### Sessions

- A remote desktop with several displays shows all of them, or only
  those you check under Displays in the ⋯ menu or the Session menu.
  Match Window Size pauses while it has more than one display.
- The Session menu also has the ⋯ menu's Share Clipboard, Remote
  Audio, Match Window Size and Performance Overlay toggles.
- When a session's first video fails to decode, the server is asked
  for a fresh picture at once, and with Match Window Size off a video
  glitch no longer resizes the desktop. A session whose video never
  decodes reconnects once.
- Turning Match Window Size back on fits the remote desktop to the
  window again, even when the desktop changed size while it was off.
- Remote audio tells the server when each sample is heard, so it can
  keep video in step with the sound.
- Clicks and scrolls reach the remote desktop as soon as it appears.
- Quitting waits up to two seconds for each session to close, so the
  remote computer sees the session end instead of a dropped
  connection.

### Clipboard

- Once the remote computer copies something, it can no longer read the
  Mac's earlier copy.
- With sharing off too, emptying the remote clipboard, as password
  managers do, clears the Mac clipboard while it still holds that
  remote's copy.
- When clipboard access for RDPeek is off in System Settings, RDPeek
  says so instead of emptying the remote clipboard with each copy.
- A remote copy of more than 1,000 files is refused with a notice, and
  a copy of many files shows its progress a few times instead of once
  per file.
- Copying files is more reliable: pasted files never get hidden or
  clashing names, copies keep coming after one fails or the remote
  clipboard restarts, the newer copy wins over files still being read,
  and a download cut off by a redirect ends at once.

### Connection Center

- Edit PC… (⌘E) and Duplicate PC (⌘D) in the File menu act on the
  selected PC.
- Saving or deleting a PC no longer freezes RDPeek while a Keychain
  prompt waits.
- An unreadable list of saved PCs is reported as kept unchanged,
  instead of showing No PCs Yet.

### Under the hood

- Updated to RDPKit 0.7.0.

## 1.2.0

Security, input, clipboard, and session fixes, on RDPKit 0.5.0.

### Security

- An untrusted server certificate stops the connection before any
  credential is sent, and the banner offers Trust and Connect. PCs set
  to accept untrusted certificates still connect, unless the
  certificate replaced one trusted for that host. Trusting a
  certificate replaces the one trusted before.
- “Hide certificate warnings” is now “Accept untrusted certificates”.
- Files pasted from the remote clipboard are quarantined like
  downloads, so Gatekeeper checks them.
- A password is kept only after the server accepts it, and one it
  rejected is not offered again.

### Connecting

- A wrong user name or password reopens the sign-in sheet, and other
  failures, such as a locked account, an idle timeout, another
  connection taking over, or licensing, are explained in plain words.
- Only a server that could not be reached is retried automatically, so
  a failed sign-in is never repeated. A mistyped host name, a refused
  connection, or one macOS blocked is reported at once, saying which.
- A session that signs in but never shows the desktop reconnects once,
  then says so, instead of showing Connecting forever.
- Servers whose RSA certificate does not allow digital signatures
  connect, using RSA key exchange, except after a server redirection.
- A redirection to a server that cannot be reached names that server,
  and a server that requires a client certificate says so.
- “DOMAIN\user” user names sign in to that domain, an empty sign-in
  asks for a user name and password, and the sign-in sheet names a
  field too long to send.
- Servers that cannot resize no longer show a tiny desktop: sessions
  start at the window's size in points and switch to full Retina
  resolution where the server can resize.
- Servers list sessions under the Mac's name, and a licensing failure
  with a stored client license retries once without it.

### Remote input

- The remote desktop gets the Mac's keyboard layout instead of US
  English, and keys that type the same character there go as
  scancodes, so remote input methods see them.
- Right ⌥ types the character it gives on the Mac, such as @ with ⌥L on
  a German layout, dead keys included; left ⌥ stays Alt. Servers that
  take no Unicode input get scancodes for their own layout, with right
  ⌥ as AltGr, instead of losing the typing.
- ⌘ reaches the remote as the Windows key only with another key or
  click, or when tapped alone, so ⌘-Tab and Spotlight no longer open
  the remote Start menu, and right ⌥ no longer taps a stray Alt that
  opened the app's menu bar.
- A dead key's accent is no longer lost before Return, Tab, or Esc, or
  typed ahead of a ⌘ or ⌃ shortcut.
- Keys pressed with ⌘ are released as they go up, so ⌘W twice quickly
  works, and modifiers released while a menu or Spotlight had the
  keyboard no longer stay held, also while connecting. Keyboards that
  report no left/right modifier bits work.
- Caps Lock and Num Lock follow the Mac when the window regains focus,
  keypad Clear no longer toggles Num Lock, and keypad = types “=”.
- F2, F4, F13–F20, the ISO and JIS keys, and the context-menu key reach
  the remote, and a held key keeps repeating.
- Horizontal scrolling goes the right way, trackpad scrolling keeps its
  fractions, and a drag past the desktop's edge stops on the edge.

### Clipboard

- Clipboard sharing can be turned on during a session, and Share for
  30 Seconds no longer turns off sharing you turned on. RDPeek now
  always joins the remote clipboard, so Windows empties its clipboard
  at connect even with sharing off.
- Pasting large files from Windows and gnome-remote-desktop no longer
  fails, even on slow links, and copying a large or iCloud file no
  longer freezes the window.
- Files with names Windows rejects are renamed, files with the same
  name are numbered, and files copied from folders on Windows arrive
  without their folders, with a notice.
- Sync Now resends the Mac clipboard only when the server lacks it, so
  it no longer strips a server copy's formatting or cancels a download.
- Turning sharing off takes back the Mac's copy only while the server
  still holds it. When the server empties its clipboard, as password
  managers do, the Mac clipboard is cleared too if it still holds that
  server's copy.
- A server copy RDPeek cannot take, such as an image, says so.

### Sessions

- A graphics update that fails to decode no longer ends the session:
  RDPeek asks for a fresh picture, and gives up at the connection
  timeout only if nothing decodes, saying it could not show the
  desktop.
- Many open windows no longer starve video decoding, and a session that
  fails or ends no longer leaves its window on Connecting.
- The remote desktop is drawn on whole pixels, so it is sharp at 1x in
  any window size, and resizing a window back and forth quickly leaves
  the remote at the window's size.
- An idle desktop no longer keeps the display link running, and each
  frame takes far less work.
- A session window follows edits to its PC: the name at once, other
  settings from the next connection. Connect on a PC whose session
  ended reconnects that window.
- The Session menu and the window agree on Connect and Reconnect, and
  the ended screen's buttons can be reached from the keyboard.
- The performance overlay shows only over the live desktop, and its
  rates, like those in Stats for Nerds, fall to zero once the desktop
  goes still.
- Stats for Nerds shows connection details while connected and after
  Disconnect, including the server's warnings, how it ended the
  session, redirections, an issued license, and whether RSA key
  exchange or Unicode input was used.
- The overlays respect Reduce Motion, and VoiceOver announces session
  messages.

### Connection Center

- Return and Delete act on the selected PC only while the grid has
  focus, and the arrow keys move the selection.
- PC cards have VoiceOver actions and read out each card's user, host,
  and last use, and the Connection Center respects Reduce Motion.
- The PC editor can set the connection timeout, opens without waiting
  for the Keychain, shows validation errors in view, and is no longer
  discarded by ⌘N.
- Saved PCs stay readable when one is damaged or from another version,
  an unreadable list is reported instead of shown empty, and settings
  a newer version added survive a save.
- Saved passwords are no longer lost, overwritten, or brought back when
  PCs are edited, duplicated, or deleted, including PCs that share a
  sign-in and passwords saved by RDPeek 1.0.

### Under the hood

- Updated to RDPKit 0.5.0: a time limit on every step before the first
  frame, and faster, more correct video and bitmap decoding for
  Windows, KRdp, and gnome-remote-desktop.

## 1.1.1

Compatibility and reliability improvements for Windows and KDE KRdp
servers through RDPKit 0.3.1.

### Sessions

- Follow server redirections and handle more Windows and KRdp activation,
  reconnect, clipboard, audio, and input flows.
- Render RemoteFX Progressive, classic RemoteFX, ClearCodec, NSCodec,
  bitmap-compressed, and interleaved RLE updates, with more complete
  multi-surface composition and AVC444 reconstruction.
- Keep decoded-frame acknowledgements synchronized with presentation and
  recover the display layer without flushing every frame.
- Save server-issued RDP client licenses in Keychain and reuse them on
  later connections.

### Under the hood

- Updated to RDPKit 0.3.1 for broader graphics capability negotiation,
  stricter protocol validation, and expanded interoperability coverage.

## 1.1.0

Windows support: connect to Windows hosts that require Network Level
Authentication, in addition to the existing servers.

### Sessions

- Windows RDP compatibility through RDPKit 0.2.0 — CredSSP with NTLM for
  hosts that require Network Level Authentication, plus the graphics,
  codec, clipboard, input, and audio paths Windows negotiates.
- Graphics capability negotiation runs in automatic mode, picking the
  best path per host (Windows included) with no profile knobs to set.

### Under the hood

- Updated to RDPKit 0.2.0, which also brings a lighter, faster decode
  path with bounded in-order video buffering.

## 1.0.1

Bug-fix release: remote input, session window, and credential-storage
fixes, plus the project's first unit-test suite.

### Remote input

- Modifier keys no longer get stuck down on the remote. Modifier state
  is reconciled from each event's device flags (so one missed event can
  no longer invert a key permanently), everything held is released when
  the session window loses focus, and the keyUps AppKit swallows while
  ⌘ is held are flushed when ⌘ comes back up.
- ⌘ and ⌃ shortcuts are sent to the remote desktop while controlling
  it, instead of triggering local menu items — ⌘R now opens the remote
  Run dialog rather than reconnecting the session.

### Session windows

- Connecting to a PC that already has a session focuses its window
  without re-maximizing it or churning the remote resolution.
- After a server-side disconnect, clipboard sync and polling stop
  talking to the dead connection and no longer show false success
  toasts.
- Closing a background session window no longer removes the Session
  menu for the focused one, and menu items now enable, disable, and
  title themselves from live session state.
- Quitting with open sessions cancels them cleanly instead of dropping
  the connections mid-stream.

### Devices and credentials

- A corrupted or unreadable saved-PC list can no longer be wiped by the
  next edit: writes fail with a visible error and leave the stored data
  intact.
- Keychain entries survive profile duplication and deletion when
  another profile connects to the same machine, case-only host edits
  keep addressing the same entry (existing items migrate
  automatically), and passwords remembered from the in-session sign-in
  now show up in the device editor.
- Deleting a PC surfaces Keychain errors instead of silently ignoring
  them, and clears the in-memory password cache.
- Saving a PC while it is connecting no longer reverts its Recently
  Used timestamp, and Add PC (⌘N) opens the Connection Center first
  when its window is closed.
- Keychain writes happen off the connection path, so a Keychain
  approval prompt can no longer trigger a spurious connection timeout.

### Testing

- New unit-test target covering remote input key state, the device
  profile store, and keychain account normalization; CI runs the suite
  on every push.

## 1.0.0

Initial release of RDPeek, a native macOS remote desktop client built on
[RDPKit](https://github.com/steelbrain/RDPKit).

### Connection Center

- Searchable grid of saved PCs with per-device gradient tiles, hover
  lift, play-to-connect, context menus, and sort by name or recent use.
- Add/edit sheet with live tile preview; duplicate and delete (with
  Keychain cleanup and confirmation).
- First-run empty state, Devices window keyboard flow (Return to
  connect, Delete to remove), and a Settings window with defaults for
  new PCs.
- No resolution knobs anywhere: the remote desktop starts at the
  screen's size and follows the window as it resizes, HiDPI aware.

### Sessions

- Full-bleed hardware-decoded video (AVC420/AVC444/H.264 and HEVC via
  VideoToolbox) paced on the display link, under a transparent glass
  titlebar that never overlaps the remote desktop's input area.
- Animated connecting overlay, in-window sign-in when no password is
  available, and a reconnect overlay with "Use different credentials…".
- Live TLS certificate trust banner with per-host pinning, surfaced at
  handshake time.
- Two-way clipboard for text and files (up to 32 MiB) with always-on,
  one-shot, and 30-second time-boxed sharing; optional remote audio.
- Titlebar status pill and session menu; performance overlay chip and a
  full Stats for Nerds diagnostics window.

### Reliability

- Credentials resolve from Keychain, then an in-memory per-run cache,
  then the sign-in overlay — without blocking on Keychain approval.
- Transport failures and pre-frame stalls retry automatically (bounded);
  a first-frame watchdog converts silent hangs into clear failures.
  Credential-bearing failures never retry automatically.

### App

- Original vector app icon (frosted window with a warm desktop peeking
  from behind), in-app Help window (⌘?), About panel linking
  [rdpeek.com](https://rdpeek.com), contextual menus that follow window
  focus, and CI running lint and build on every push.
