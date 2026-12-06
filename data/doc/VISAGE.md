<p align="center">
    <a href="https://devinthehood.com"><img src="https://github.com/jul6art/symfony-skeleton-generator/blob/master/public/img/logo.png?raw=true" alt="logo dev in the hood"></a>
</p>

<p align="center">
    <a href="https://opensource.org/licenses/MIT" target="_blank"><img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License"></a>
    <a href="https://github.com/jul6art/macos-utils/releases/tag/visage-v1.0.0"><img src="https://img.shields.io/static/v1?label=version&message=v1.0.0&color=orange" alt="Version"></a>
</p>

MACOS-UTILS
===========
Visage
------

<p align="center">
    <img src="/data/sources/visage/brand/banner-animated.svg" alt="Visage: a face of dots that comes apart into dust" width="720">
</p>

Visage gives a face to the voice of the AI you already talk to. Talk to Claude
in its voice mode, to ChatGPT or to Siri, and a hologram face floats on your
desktop and speaks with that voice: lips in sync, alive between sentences. It
listens while you speak, thinks once you have finished, then answers. Claude
Code, which acts on your Mac but has no voice, gets one too, through Visage's
plugin.

It costs nothing on top of the subscription you already have: no API key, no
server, no account. Visage never talks to the AI app. It only hears the sound
that app plays, and nothing leaves your Mac.

<p align="center">
    <img src="/data/doc/images/visage/speaking.webp" alt="A Visage face speaking, from hologram to real" width="360">
</p>

From a hologram of light points to the photograph, one setting away: *Realism*,
here at 0 %, at 40 % (the first launch's) and at 100 %.

<table align="center">
    <tr>
        <td align="center"><img src="/data/doc/images/visage/realism-0.webp" alt="Nova at 0 % realism: a hologram of light points over the blue rain" width="240"><br>0 %: the hologram</td>
        <td align="center"><img src="/data/doc/images/visage/realism-40.webp" alt="Nova at 40 % realism, the first launch's, over the blue rain" width="240"><br>40 %: the first launch</td>
        <td align="center"><img src="/data/doc/images/visage/realism-100.webp" alt="Nova at 100 % realism: the photograph, over the blue rain" width="240"><br>100 %: the photograph</td>
    </tr>
</table>

Requirements
------------

* **macOS 15+** (Sequoia), on Apple silicon or Intel.
* **Claude Desktop**, installed and signed in, for its
  [voice mode](https://support.claude.com/en/articles/11101966-use-voice-mode).
  The **ChatGPT** app works too, and so does any app that plays a voice, with
  no guarantee.
* Optional: **Claude Code**, with Visage's plugin, to talk to it (see
  *Or talk to Claude Code*); **Siri**, with its voice responses on (see
  *Or talk to Siri*).
* **Command Line Tools** (`xcode-select --install`) to build it. Xcode is
  optional, and neither is needed for the download.

Sources
-------

Visage is far bigger than the other utilities, so it is split into modules
that can be read one at a time. Each one states its job at the top of its main
file.

| Path | Role |
| --- | --- |
| [Sources/AudioSource/](/data/sources/visage/Sources/AudioSource/) | Finds the AI app's audio processes, taps their sound, plays it back delayed |
| [Sources/VoiceAnalysis/](/data/sources/visage/Sources/VoiceAnalysis/) | Energy, pitch, formants, fricatives and closures, 100 times a second, with Accelerate |
| [Sources/FaceAnimation/](/data/sources/visage/Sources/FaceAnimation/) | The 52 ARKit face weights, the head and the gaze, frame by frame: speaking, listening, thinking |
| [Sources/HoloRenderer/](/data/sources/visage/Sources/HoloRenderer/) | The portraits and the hologram, in Metal |
| [Sources/Shared/](/data/sources/visage/Sources/Shared/) | The host clock everything is timed on, the brand's geometry, what Visage shares with Claude Code's voice |
| [Sources/SpokenReply/](/data/sources/visage/Sources/SpokenReply/) | Claude Code's voice: the 🔊 line of its answers, its hooks' input, the choice of a voice |
| [Sources/VisageVoice/](/data/sources/visage/Sources/VisageVoice/) | `visage-voice`, the voice that reads Claude Code's answers, inside Visage.app |
| [claude-code/](/data/sources/visage/claude-code/) | The Claude Code plugin: its hooks hand each answer's 🔊 line to that voice |
| [Sources/VisageApp/](/data/sources/visage/Sources/VisageApp/) | The app: menu bar, welcome, *Connect my AI*, settings, the face's window |
| [Resources/](/data/sources/visage/Resources/) | The faces, and the interface's English and French strings |
| [Tests/](/data/sources/visage/Tests/) | Swift Testing, one folder per module |
| [tools/portraits/](/data/sources/visage/tools/portraits/) | Makes a face from a portrait (see *The faces*) |
| [brand/](/data/sources/visage/brand/) | The brand kit: code that writes the logos and draws the app icon |
| [pilot/](/data/sources/visage/pilot/) | The pilot that measured capture and delayed playback before the app was written |
| [docs/](/data/sources/visage/docs/) | The specification, the brand charter, the pilot's report |
| [Info.plist](/data/sources/visage/Info.plist) | Bundle metadata, and the reasons macOS shows when Visage asks for access |
| [build.sh](/data/sources/visage/build.sh) | Builds `Visage.app` without Xcode |
| [check.sh](/data/sources/visage/check.sh) | The gate: build, tests, format |

No third-party package: Swift and Apple's frameworks only.

Installation
------------

### Option A — from source

```shell
sh data/sources/visage/build.sh --install
```

The app lands in `/Applications/Visage.app`. Open it: the welcome screen comes
up (see *First launch*).

Flags:

| Flag | Effect |
| --- | --- |
| *(none)* | builds `build/Visage.app` for the current architecture |
| `--universal` | builds a fat binary (arm64 + x86_64) |
| `--install` | moves the result to `/Applications`, after asking a running copy to quit |
| `--tests` | builds the modules for testing and runs the tests |

As for [Awake](/data/doc/AWAKE.md), the script compiles with `swiftc`: each
module becomes a static library, then the app links them. It assembles the
bundle by hand, draws the icon, and signs the app ad hoc. There is no
SwiftPM manifest: with the Command Line Tools alone, SwiftPM could not even
link one.

Before a pull request that touches Visage, run its gate and read the count
of tests:

```shell
sh data/sources/visage/check.sh
```

### Option B — a release

The [Releases](https://github.com/jul6art/macos-utils/releases) page has
`Visage-<version>.dmg`, a disk image, and `Visage-<version>.zip`: the same
universal app, for Apple silicon and Intel.

1. Download the disk image and its `.sha256`, then check it:

   ```shell
   shasum -a 256 -c Visage-1.0.0.dmg.sha256
   ```

2. Open it, and drag **Visage** onto **Applications**.
3. Open it. macOS refuses: the app is signed ad hoc, not notarized by Apple,
   so Gatekeeper cannot vouch for it. Click **Done**.
4. Open **System Settings** → **Privacy & Security**, scroll down to the
   message about Visage, click **Open Anyway**, and confirm. macOS remembers
   it: the next launches open normally.

Both are built from the release's tag by
[data/sources/release.sh](/data/sources/release.sh), and the zip is reproducible:
with the same Command Line Tools, building the tag yourself gives the same
archive, byte for byte, and the same checksum. The disk image holds the same
app, but keeps its own dates: it cannot be compared byte for byte.

```shell
git checkout visage-v1.0.0
sh data/sources/release.sh visage    # prints the SHA-256 to compare
```

There is no updater: a new version is a new download that replaces the app.
macOS may then ask for the system audio permission again.

First launch
------------

### 1. The welcome

The first launch opens a welcome screen, large and in front. It asks for four
choices on one page: your AI, your face, where it shows, and where to find
Visage afterwards. Then click **Start**.

<p align="center">
    <img src="/data/doc/images/visage/welcome.webp" alt="Visage's welcome screen" width="640">
</p>

### 2. Choose Claude

In the welcome's first step, or later in *Connect my AI* from the menu bar, the
**Claude** card says whether Claude Desktop is installed and open. Click
**Connect**: Visage opens Claude if needed and connects to it. If Claude is
not installed, the card offers **Download**, which opens Anthropic's download
page in your browser. **ChatGPT** works the same way, and *Another app* lists
every app currently playing sound.

<p align="center">
    <img src="/data/doc/images/visage/connect.webp" alt="Connect my AI, with the Claude, ChatGPT, Siri and Claude Code cards" width="560">
</p>

### 3. Allow system audio

macOS asks, once, whether Visage may record system audio: **allow it**.
That is how Visage hears the AI app. It hears that app only, keeps nothing
and records nothing (see *Privacy*).

If you dismissed the prompt, Visage says it cannot hear Claude yet. Click
**Open System Settings**, then turn Visage on under **Privacy & Security** →
**Screen & System Audio Recording** → *System Audio Recording Only*.

<p align="center">
    <img src="/data/doc/images/visage/permission.webp" alt="Visage waiting for the system audio permission" width="560">
</p>

### 4. Start Claude's voice mode

Visage now says **Connected to Claude**. In Claude Desktop, start the
**voice mode** with the **sound-wave button at the bottom right** of its
window. Anthropic explains it in
[Use voice mode](https://support.claude.com/en/articles/11101966-use-voice-mode).

The voice mode is not the microphone button, which only dictates into the text
field. With dictation, the face still speaks when Claude reads its answer
aloud, but only the voice mode makes a conversation.

From then on, talk to Claude. The face listens while you speak, thinks once you
have finished, and speaks with Claude's voice.

<p align="center">
    <img src="/data/doc/images/visage/connected.webp" alt="Visage connected to Claude, asking to start its voice mode" width="560">
</p>

Visage remembers all of it. On the next launches it shows nothing more: it
reconnects to the same app, even after that app restarts, and puts the face
back as you left it.

### 5. Or talk to Claude Code

[Claude Code](https://code.claude.com/docs/en/overview) acts on your Mac: it
reads and edits files, runs commands, opens apps, and asks before anything
that needs your approval. It listens, with its dictation, but never speaks.
Visage gives it a voice, then a face:

1. In Claude Code, install Visage's plugin, once:

   ```
   /plugin install visage --marketplace jul6art/macos-utils
   ```

2. In Visage, connect to **Claude Code**. Its card says whether Claude Code is
   installed; until the plugin has run, Visage shows the command above.
3. In Claude Code, turn on its dictation with `/voice` (`/voice tap` sends
   what you say on its own), and talk.

Claude Code works as usual, then closes each answer with a line that starts
with 🔊: one or two sentences written to be heard, never code or paths. The
Mac's voice reads that line, and the face speaks it. Your next request hushes
it, and when Claude Code waits for your approval, the voice says so.

<p align="center">
    <img src="/data/doc/images/visage/claude-code.webp" alt="Visage connected to Claude Code, with the command that installs its plugin" width="560">
</p>

* **The voice** is the best one installed for the answer's language, a
  woman's for a woman's face. Premium and enhanced voices sound far better:
  **System Settings** → **Accessibility** → **Spoken Content** → **System
  voice** → **Manage Voices**.
* **Visage still reads no text.** The plugin hands each 🔊 line to Visage's
  own voice, `visage-voice`, inside Visage.app, and Visage hears its sound as
  it hears an app's. Without Visage connected to Claude Code, the plugin does
  nothing.
* **Claude Code's dictation** sends your voice to Anthropic to be transcribed,
  and needs a claude.ai account
  ([Voice dictation](https://code.claude.com/docs/en/voice-dictation)).
* **Why a plugin**, rather than Visage driving Claude Code: Anthropic does not
  let a third-party app use a claude.ai subscription, and an API key is paid.
  With the plugin, Claude Code stays as it is, its permissions included.

### 6. Or talk to Siri

Turn on **Siri among the AIs** in the settings' *Conversation* card: Siri gets
its card in *Connect my AI*. Siri must answer aloud: turn on its voice
responses in **System Settings** → **Siri**. Connect to Siri, then ask it
something, *"Hey Siri…"*: Visage connects at its first spoken answer.

Siri lowers every other sound while it speaks, so Visage cannot mute its voice
and play it back later. The voice plays as it is, and the face follows it live,
a few hundredths of a second behind rather than ahead. Siri does not tell when
it listens, so the face only speaks.

### 7. The settings

Visage lives in the menu bar, top right of the screen, under its sign. Its menu
says whether it is connected, shows or hides the face, switches the face and
the window mode, connects to another AI, and opens **Settings…**. The same menu
opens with a right click on the face.

<p align="center">
    <img src="/data/doc/images/visage/settings.webp" alt="Visage's settings: the preview and the faces" width="720">
</p>

| Card | Setting | What it does |
| --- | --- | --- |
| **Face** | the grid | the faces, and the logo's point head |
| | **Bust** | for a face that has one (Nova, Iris, Vega, Lyra, Aurora, Maia, Luna, Stella, Celeste, Elara): the face with its upper body, leaning on her hand (another pose a minute an hour), a gesture now and then in the silences, in a landscape window; off at first |
| | **Realism** | from a hologram of light points (0 %) to the photograph (100 %); 40 % at first |
| | **Face size** | 50 to 200 % of the default window; 200 % at first, never larger than the screen |
| **Hologram** | colour | Ember (the default), Azure, Mint, Rose or Ivory |
| | **Halo**, **Scanlines** | the glow around the light; the fine lines and the band that sweeps down the face |
| | **Plinth and beam**, **Flicker and glitches** | the projector under the face; the hologram's small accidents |
| **Conversation** | | whether your AI is listening to you right now |
| | **Hear me through the microphone** | off by default. While your AI listens to you, Visage reads how loud your voice is, and nothing else. The face then nods at your pauses and thinks once your sentence ends |
| | **Siri among the AIs** | off by default: shows Siri's card in *Connect my AI* (see *Or talk to Siri*) |
| **Camera** | **Follow me with the camera** | off by default. The gaze rests on you and follows you, and the head turns a little as you move; smile, and it smiles back; wave, and it greets you |
| **Window** | **Floating** | transparent, above every window, on every desktop |
| | **Classic** | the default: a plain window with a title bar and a dark background, to share or record your screen |
| | **A night behind the face** | a city night drawn behind the hologram, so its light shows on any desktop: Neon night, Amber haze, Blue rain (the default), Pink neon, Towers or Studio, or none |
| **Sync** | **Delay** | 150 ms by default (80 to 300): how long the voice waits so the face can read ahead |
| | **Anticipation** | 60 ms by default (0 to 120): how early the lips move before the sound |
| | **Lip offset** | 0 by default (−100 to 300 ms): for Bluetooth headphones, which play the sound later |

<p align="center">
    <img src="/data/doc/images/visage/settings-hologram.webp" alt="The Hologram card" width="420">
    <img src="/data/doc/images/visage/settings-conversation.webp" alt="The Conversation card" width="420">
</p>
<p align="center">
    <img src="/data/doc/images/visage/settings-camera.webp" alt="The Camera card" width="420">
    <img src="/data/doc/images/visage/settings-window.webp" alt="The Window card" width="420">
</p>
<p align="center">
    <img src="/data/doc/images/visage/settings-sync.webp" alt="The Sync card" width="420">
</p>

The faces
---------

Twenty faces, ten women and ten men named after stars: invented people, drawn
by an image generator, in the image of no one. Each speaks, blinks, smiles and
turns its head as a real person would, with the beauty of its portrait. The
realism gauge takes them from a hologram of light points, laid over the
face's relief as the first 3D heads' mesh was and lit as a sculpture would be,
to the photograph:

<p align="center">
    <img src="/data/doc/images/visage/faces.webp" alt="The faces as holograms" width="720">
    <img src="/data/doc/images/visage/faces-real.webp" alt="The faces at full realism" width="720">
</p>

A portrait-animation model,
[LivePortrait](https://github.com/KwaiVGI/LivePortrait) (MIT), made each one's
expressions once, from its still: 32 key mouths, the lips of real people
speaking, the lids half and wholly shut, a smile, the brows raised, and the head
turned over a grid of poses.
[Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN) (BSD-3) enlarged them, and
[Depth Anything V2 Small](https://github.com/DepthAnything/Depth-Anything-V2)
(Apache-2.0) measured each face's relief for the hologram. Visage plays that
small library, about 5.5 MB a face: it brings the expressions the voice asks for
onto one shape, so that the mouth slides from one to the next, shows one set of
teeth behind the lips, the lower ones going down with the jaw, and warps it by
the pose the head is in. The app never runs the models.
[tools/portraits/](/data/sources/visage/tools/portraits/) makes a face:

```shell
sh data/sources/visage/tools/portraits/make.sh data/sources/visage/tools/portraits/sources/nova.png nova
sh data/sources/visage/tools/portraits/make.sh data/sources/visage/tools/portraits/sources/iris.png iris 0.16,0.38,1.0
```

It needs the models and a Python environment for them, about 1.8 GB, listed in
[make.sh](/data/sources/visage/tools/portraits/make.sh): only to make a face,
and deletable afterwards. The faces' names and genders are in
[faces.json](/data/sources/visage/Resources/Faces/faces.json).
[tools/mouth/](/data/sources/visage/tools/mouth/) remakes the key mouths from
the GRID corpus (about 4 GB for the speakers used, deletable afterwards too).

Nova also has a **bust**: the same person from the waist up, clothed, in five
poses (leaning on her hand, a little wave, thoughtful, explaining, a look over
her shoulder), each speaking as a face does, and six gestures, one or two a
pose. She stays leaning on her hand almost all the time; once an hour, at the
end of a sentence or in a silence, she takes one of her other poses for a
minute, then comes back to it. Now and then, in the silences, she lifts her
head or moves her fingers (and, in another pose, waves, moves her hand or her
shoulder), then comes back to her pose; her own face, speaking and blinking,
stays on her through every gesture. The *Bust* switch, under the faces in the settings and
in the face's menu, turns it on; the window turns landscape. Iris, Vega, Lyra,
Aurora, Maia, Luna, Stella, Celeste and Elara have one too: the same poses and
gestures, each drawn from her own portrait, her piping in her own colour.

<p align="center">
    <img src="/data/doc/images/visage/bust.webp" alt="Nova's bust: she speaks leaning on her hand, then moves a little in the silence and comes back to her pose" width="480">
</p>

An image editor,
[Qwen-Image-Edit-2511](https://huggingface.co/Qwen/Qwen-Image-Edit-2511)
(Apache-2.0), drew the poses from her portrait, and a video model,
[Wan2.2-TI2V-5B](https://huggingface.co/Wan-AI/Wan2.2-TI2V-5B) (Apache-2.0),
filmed the gestures, both once, on Apple's GPU;
[bust.sh](/data/sources/visage/tools/portraits/bust.sh) makes a bust from the
prompts in [busts/](/data/sources/visage/tools/portraits/busts/nova/) (about
105 GB of models, deletable afterwards).

How it works
------------

```
 AI app (Claude Desktop, ChatGPT), or Claude Code's voice
        │ that app's sound only, muted at the output while Visage taps it
        ▼
 ┌──────────────────────── Visage ─────────────────────────┐
 │  ring buffer, fixed delay ≈ 150 ms                      │
 │      │                                    │             │
 │      ▼ analysis, ahead of the sound       ▼             │
 │  energy, pitch, formants,           playback of the     │
 │  fricatives, closures, lips         sound, delayed      │
 │      │                                    │             │
 │      ▼                                    │ speakers    │
 │  animation: 52 face weights,              │ or          │
 │  head, gaze, moments                      │ headphones  │
 │      │                                    │             │
 │      ▼                                    │             │
 │  Metal hologram ◀──── one clock ──────────┘             │
 └─────────────────────────────────────────────────────────┘
```

**The trick is the delay.** Visage mutes the AI app's own output, using a
per-process Core Audio tap, and plays the sound back itself about 150 ms
later. Meanwhile the analysis has already seen what comes next, so the lips can
form *before* the sound, as a real speaker's do, instead of always trailing
behind it, which the eye catches at once. In a conversation, 150 ms more before
the answer goes unnoticed.

**Light, and offline.** The voice is analysed with plain signal processing:
energy and voicing, pitch (YIN), vowel formants (LPC), fricatives, lip and
tongue closures. From them a portrait's mouth opens with the jaw, rounds on "o"
and "ou" and shuts on "p", "b" and "m", mixed from four vowels measured on real
faces and drawn by 32 key mouths taken from people filmed speaking (the
[GRID corpus](https://zenodo.org/records/3625687), by Martin Cooke, Jon Barker,
Stuart Cunningham and Xu Shao, CC BY 4.0). It hears sounds, not words, and runs
on every Mac, Intel included: no model runtime, nothing sent anywhere. Each
displayed frame is computed for the sample that will be heard when that frame
shows, Bluetooth latency included (*Lip offset*).

**Alive at rest.** Between sentences the face breathes, blinks, glances away
and comes back, drifts a little, and now and then shows a micro-expression,
never twice the same way. While you speak it listens, its gaze on you. Once
you stop it thinks: the gaze lifts, the lips press together.

**When the AI listens.** Core Audio says whether a process has its microphone
open, without any permission and without hearing it. Visage reads that four
times a second, so it knows when your AI listens to you.

**Claude Code and Siri.** Claude Code's voice is one process, woken by your
request, so that Visage has found it before the answer comes. Siri's voice
passes through: Visage analyses it without muting it.

**Safe to quit.** The tap is private: if Visage quits or crashes, the AI app's
sound comes back on its own.

The full design, with its measurements, is in the
[specification](/data/sources/visage/docs/specs.md).

Privacy
-------

* **Nothing is recorded, nothing is sent.** The AI app's sound passes through a
  buffer of about 150 ms, in memory, and on to your speakers. No sound, image or
  text is written anywhere.
* **No network access.** Visage opens no connection: the sources use no
  networking API. The *Download* links open in your browser.
* **It hears one app.** Only the AI app you chose, never your other apps.
  Visage cannot see the conversation: it never reads a text, an account or a
  token.
* **Claude Code's plugin** hands Visage's voice one sentence per answer, the
  🔊 line, through a socket in your own temporary folder. It is spoken, then
  dropped.
* **The microphone option** reads your voice's level and nothing else, only
  while your AI has its own microphone open. It closes three seconds after your
  AI's.
* **The camera option** finds where your face is, whether you smile and whether
  you wave, ten times a second, on the Mac. Images are never kept, and the
  camera light stays on meanwhile.

Each access is a macOS permission you grant, and can withdraw, in System
Settings → Privacy & Security.

What it touches on the machine
------------------------------

| What | Where |
| --- | --- |
| The app | `/Applications/Visage.app`, with `--install` |
| Settings | preference domain `com.devinthehood.visage`: the AI app, the face and every setting above |
| Permissions | *System Audio Recording*, and *Microphone* or *Camera* if you turn those options on |
| Claude Code's voice | a socket and a lock in your temporary folder, while it runs; the plugin, in Claude Code |

No login item, no `LaunchAgents` entry, nothing else written. **Quit Visage**,
in its menu, stops everything and gives the AI app its sound back.

Removing it
-----------

```shell
rm -rf /Applications/Visage.app
defaults delete com.devinthehood.visage
tccutil reset All com.devinthehood.visage    # forget the permissions
claude plugin uninstall visage               # the Claude Code plugin, if installed
```

The icon
--------

The icon is drawn by code, not stored as an image: `build.sh` runs
[brand/generate.sh](/data/sources/visage/brand/generate.sh) `--iconset`,
which renders every size from the brand's geometry, then packs them with
`iconutil`. The logos in [brand/](/data/sources/visage/brand/) are SVG
written by the same kit: change the kit, never the files.

Gatekeeper
----------

Visage is signed ad hoc, not notarized. Built on your Mac, it just runs.
Downloaded, or copied from another Mac, it is quarantined: allow it once with
**Open Anyway** (see *Option B*), or clear the flag in a terminal:

```shell
xattr -dr com.apple.quarantine /Applications/Visage.app
```

Troubleshooting
---------------

| Symptom | Fix |
| --- | --- |
| *"Apple could not verify Visage is free of malware"* | the download is not notarized: **System Settings** → **Privacy & Security** → **Open Anyway** (see *Option B*) |
| *"Visage cannot hear Claude yet"* | the system audio permission is missing: **Open System Settings**, then turn Visage on under *Screen & System Audio Recording* |
| Visage is allowed in System Settings, yet hears nothing | seen once, with no known cause: `tccutil reset AudioCapture com.devinthehood.visage`, relaunch Visage, allow it again |
| *"Connected to Claude"*, but the face never speaks | Claude is not speaking yet: start its **voice mode**, the sound-wave button at the bottom right of its window |
| The face speaks only when Claude reads an answer aloud | that is dictation, the microphone button: use the voice mode for a conversation |
| An echo, or the AI interrupts itself | none was observed with Claude's voice mode, on speakers and with the 150 ms delay. If it happens with another app, use headphones, or lower **Delay** |
| *"Connected to Claude Code"*, but it never speaks | install the plugin (*Or talk to Claude Code*), then send Claude Code a request: Visage finds its voice at the first one |
| Claude Code's voice sounds robotic | install a premium voice for your language: **System Settings** → **Accessibility** → **Spoken Content** |
| Siri answers in writing, and the face stays still | turn on Siri's voice responses in **System Settings** → **Siri**; asked with the keyboard, Siri may still only write |
| The lips are late, with Bluetooth headphones | raise **Lip offset** |
| The face is gone | the menu bar sign → **Show the face** |
| No sign in the menu bar | the menu bar is full: quit another item, or check that Visage runs with `pgrep Visage` |
| The AI app stays silent after Visage quit | it should not, as the tap is private. Quit and reopen the AI app, and please report it |
| `swiftc: command not found` | `xcode-select --install` |
| `external macro implementation type 'SwiftUIMacros.StateMacro' could not be found` | a source uses `@State`, a macro whose plugin ships with Xcode only. Visage keeps its state in an `@Observable` model for that reason: keep it that way |

License
-------

The MacOS Utils is open-sourced software licensed under the [MIT license](https://opensource.org/licenses/MIT).

&copy; 2026 [jul6art](https://devinthehood.com)
