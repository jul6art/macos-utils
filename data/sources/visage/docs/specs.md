# Visage — specification

> **Status**: written on 2026-11-26, the app built from it the same day. The questions it started from are
> settled (§ 0); the pilot lifted the risks that could stop it (§ 12).
> **In one sentence**: a free Mac app that gives a hologram face, moving to the rhythm of its voice, to the
> AI you already talk to (Claude, ChatGPT, Siri, or Claude Code, given a voice), for nothing more than
> your subscription.
> The app is given away as open source, in `macos-utils`.

---

## 0. Decisions of 2026-11-26

| # | Question | Decision |
|---|---|---|
| Q1 | Where do the heads come from? | **Portraits animated from a still** (2026-11-28, § 8.1): invented people drawn by an image generator, made to speak and turn by a portrait-animation model (LivePortrait) once, at build time; the app plays the result. Until then, ten **MakeHuman** heads (2026-11-26): never better than a game character, they were dropped. |
| Q2 | How many faces? | **Two for now**, Nova and Iris (2026-11-28), from a sheet of twenty invented people (ten women, ten men): more can be made the same way, each a few MB. It was **10** MakeHuman heads, 5 men and 5 women. |
| Q3 | Which window? | **Two modes**: floating (the default) and classic (§ 9.1). There were three at first; the one transparent among the other windows went on 2026-11-26: on the first try, the face slipped behind Claude at the first click. |
| Q4 | Which repository? | **Public, under the MIT licence**: a gift. Visage joins **`macos-utils`** (public, MIT), in `data/sources/visage/` (§ 10.1). |
| Q5 | A browser mode? | **No**: the official app only. |
| Q6 | Which identity? | **C4 "Poussière"** (dust): a face of dots that comes apart into dust, in ember light. Charter in `docs/charter.md`, files in `brand/`. |
| Q8 | Siri? (2026-11-27) | **Yes, a card shown from the settings** ("Siri among the AIs", off at first): Siri speaks only once its voice responses are on. Its voice plays as it is, neither muted nor played back (§ 4.5). |
| Q7 | Talking with Claude Code, which acts on the Mac? (2026-11-27) | **Yes, through a plugin**: Claude Code listens (`/voice`) but never speaks. Visage's plugin has the Mac's voice read a sentence written for the ear at the end of each reply, and Visage taps that voice like an app's (§ 4.4). Visage does not drive Claude Code itself (§ 4.4). |

## 1. The goal

When you talk to Claude (or ChatGPT) in voice mode on the Mac, a hologram face floats on the desktop and
speaks with its voice. It is accurate enough that **you believe it is the one speaking**. You pick it among
the portraits: invented people, as real as a photograph.

## 2. Principles

| Principle | What it demands |
|---|---|
| **Free to run** | No paid API, no server. Visage uses the voice mode of the official app, included in the subscription. |
| **As few dependencies as possible** | No third-party package: Swift and Apple's frameworks only. The gate's tools come with Swift. Blender only rebuilds the faces, never the app. |
| **Nothing leaves the Mac** | Visage opens no network connection. It sees no credential, no token, no text: only the sound of the chosen app. Claude Code's voice, the helper its plugin runs, reads only the sentence Claude Code's hook hands it (§ 4.4). |
| **You believe it** | The sync, the lips' anticipation and the face's life come before everything else (§ 7). |
| **A real hologram** | An effect built in layers, not a plain blue filter (§ 8.2). |
| **A gift** | Code under MIT in `macos-utils`; faces made from CC0 assets and two CC-BY hairstyles, then portraits of invented people (2026-11-28); lips learnt from the GRID corpus, CC BY 4.0 (2026-11-29). Everything Visage adds to the repository can be redistributed freely, with the credit the CC-BY works require (`data/doc/VISAGE.md`). |
| **Claude, ChatGPT, Claude Code** | One mechanism for all: Visage follows a sound, not an interface. Claude Code's sound is the Mac's voice, which its plugin has read its replies (§ 4.4). |

## 3. How it works

```
 Official app (Claude Desktop or ChatGPT), voice mode
        │ that app's sound only, muted at the output while captured (Core Audio "tap")
        ▼
 ┌──────────────────────── Visage ─────────────────────────┐
 │  ring buffer, fixed delay D ≈ 150 ms                    │
 │      │                                    │             │
 │      ▼ analysis "ahead"                   ▼             │
 │  energy, pitch, formants,           playback of the     │
 │  fricatives, closures, lips         sound, delayed by D │
 │      │                                    │             │
 │      ▼                                    │             │
 │  animation: 52 ARKit shapes,              │ speakers    │
 │  head, gaze, states                       │ or headset  │
 │      │                                    │             │
 │      ▼                                    │             │
 │  Metal hologram rendering ◀── one clock ──┘             │
 └─────────────────────────────────────────────────────────┘
```

**The key**: Visage mutes the AI app's sound and plays it back itself about 150 ms later. Meanwhile, the
analysis already sees what comes next. The mouth can therefore **anticipate** the sound, as a human's does,
instead of always trailing it, which the brain notices at once. In a conversation, 150 ms more before the
answer go unheard.

## 4. "Connect my AI"

### 4.1 Why not a real connection to the account

- An API key would be **paid**, per minute of conversation.
- Anthropic does not allow a third-party app to offer the claude.ai sign-in or to use a subscription's limits
  (terms recalled in the Claude Agent SDK documentation).
- Each app's voice mode is already well made (voice, interruption, choice of model): it is not redone.

"Connect my AI" is therefore **plugging into the official app**, already signed in to your account.

### 4.2 The path

1. On the first launch, **the welcome** opens large and in front, in the charter's colours, the animated
   logo at the top. Four steps on one page: the AI, the face (grid, realism gauge, size, next to a preview),
   where it shows, and where to find Visage in the menu bar; then "Start". The AI step shows two cards,
   **Claude** and **ChatGPT**, which say whether the app is installed and open, and "Another app" lists the
   apps playing sound. Without a welcome, Visage started as a mere sign in the menu bar, which nobody saw.
2. Click on **Claude**: if the app is not installed, the card leads to its official download page.
   Otherwise, Visage opens it.
3. macOS asks, once, for the permission to record system audio.
4. Visage connects. Its state becomes **"Connected to Claude"**, and the head materialises (§ 8.2), then
   moves at rest (breathing, blinks).
5. In Claude Desktop, the **voice mode** opens with the sound-wave button at the bottom right of the window
   (Anthropic's documentation): hands-free, Claude listens and answers aloud, and the face listens, thinks,
   then speaks (§ 7.2). It is not **dictation** (the microphone), which only fills the input field: on the
   first try, dictation was taken for it, with "Read aloud" on the answer, and the face speaks that way too
   (pilot, § 4). Visage's state says it: "Connected to Claude. Start its voice mode: the sound-wave button,
   at the bottom right of its window." ChatGPT's voice mode holds a conversation too.

The choices are remembered: on the next launches, Visage shows nothing more, reconnects on its own and puts
the face back as it was left (shown or hidden, same mode, same size). It also reconnects when the AI app
restarts.

### 4.3 The sources

| Source | Voice mode on the Mac | Worth knowing |
|---|---|---|
| **Claude Desktop** (the main source) | Yes, in beta, on every plan | Languages other than English are in beta. Voice counts in the subscription's usage limits. Not every model is available in voice mode. |
| **ChatGPT** (Mac app) | Yes | Both bundle IDs are recognised, the current app's and the former one's. |
| **Siri** (shown from the settings) | Yes, once its voice responses are on (System Settings, Siri) | Its voice plays as it is: the face follows it live, without the lead (§ 4.5). |
| **Claude Code** (the terminal, the native installer or Homebrew) | No: it listens (`/voice`), Visage's plugin has the Mac's voice answer | It acts on the Mac, with its own permissions; § 4.4. |
| **Another app** | Depends on the app | Any app that plays sound: same mechanism, no guarantee. |

Apps only: no browser mode (Q5).

### 4.4 Claude Code (2026-11-27)

Claude Code acts on the Mac (files, commands, apps) and listens: its dictation, `/voice`, writes what you say
into the prompt, in French among other languages, and its tap mode sends it on its own. It never speaks.
Visage gives it a voice, then a face:

```
 you speak ──/voice──▶ Claude Code ── works, asks for its approvals in the terminal ──▶ reply … 🔊 a sentence
                            │ hooks of Visage's plugin (claude-code/)
     UserPromptSubmit ──────┤ visage-voice prompt: wakes the voice, tells Claude Code about the 🔊 line
     Stop ──────────────────┘ visage-voice stop: hands the 🔊 line to the voice
                            ▼
 visage-voice serve (com.devinthehood.visage.voice) ── the Mac's voice ──▶ tapped by Visage (§ 5)
```

- **The plugin**, `claude-code/`, listed by the repository's marketplace (`.claude-plugin/marketplace.json`
  at its root): `/plugin install visage --marketplace jul6art/macos-utils`. Its hooks run `bin/visage-hook`,
  which runs the helper of the Visage running now, wherever it is installed; without Visage, nothing.
- **A sentence for the ear**: Claude Code writes for a terminal (lists, code, paths), which sounds wrong
  read out. While Visage listens to Claude Code, each prompt carries a short context, worded as facts
  (Claude Code's hooks documentation warns that imperative wording can trip its defences against prompt
  injection): Visage reads aloud the line of the final reply that starts with 🔊, one or two sentences in
  the conversation's language, written to be heard, and only that line. A short reply without it (280
  characters, no code) is read whole. Tried on 2026-11-27: « Il y a quarante-six fichiers Swift dans les
  sources de Visage, dont dix-neuf dans le dossier de l'application. »
- **The voice**, `visage-voice` in `Visage.app/Contents/Helpers`, its bundle ID embedded in the executable:
  Visage taps it like an app and never sees the text. It speaks with the best voice installed for the
  sentence's language, of the face's gender when one is installed, premium before enhanced. A new prompt
  hushes it; a permission prompt has it say that Claude Code waits for an answer in the terminal.
- **One conversation speaks**: every session of Claude Code on the Mac runs the plugin. On 2026-11-28,
  another one, finishing its own work, spoke over the conversation, and the user's dictation took its
  sentence down. The prompt hook notes its session (`session_id`, in the temporary folder): only the
  session last prompted speaks, the one the user talks to.
- **One process, alive while Visage listens**: a helper born with each reply was caught late, as a tap by
  bundle ID missed it, then stayed blocked once it was gone (2026-11-27). The prompt therefore wakes the
  voice, which opens the sound output once, so that Core Audio lists it, and waits 2.5 seconds before its
  first sentence; the hooks hand it the sentences through a socket in the user's temporary folder. It
  leaves once Visage no longer listens to Claude Code, or after 30 minutes without a sentence. Visage
  follows its process, as on macOS 15, even on macOS 26: measured, it plays the voice back 0.22 s after
  its first sound, the delay D included.
- **The face listens**: the dictation records in the `claude` process
  (`~/.local/share/claude/versions/<version>` for the native installer), whose open microphone is the AI
  listening (§ 7.2).
- **Visage does not drive Claude Code.** It could have run `claude -p` itself, with its own speech
  recognition: Anthropic does not allow a third-party app to use a claude.ai subscription (Agent SDK
  documentation), and an API key is paid (§ 2, "Free to run"). The plugin leaves Claude Code as it is,
  permissions included: nothing runs on the Mac without the user's approval in the terminal.

### 4.5 Siri (2026-11-27)

- **Its voice** comes from `com.apple.sirittsd`, Siri's speech service, a launch agent started on demand:
  the same process carried two answers twenty seconds apart (seen on macOS 27). With the keyboard, or its
  voice responses off, Siri only writes: nothing to give a face to. "Siri among the AIs", in the
  conversation's settings, shows its card; off at first.
- **Visage waits for its first answer**, then taps it by its bundle ID: a tap by bundle ID made before the
  service exists blocked (seen with Claude Code's voice, § 4.4).
- **Passed through, not played back**: Siri lowers every other sound while it speaks, Visage's playback
  with it. Muted then played back 150 ms later, its voice was not heard at all; the face moved alone. Its
  voice therefore plays as it is, unmuted (`CATapDescription` `.unmuted`), and Visage plays nothing: the
  face follows the last frame analysed, without the lead that the delay D gives (§ 3), a few tens of
  milliseconds late. Tried on 2026-11-27: the voice heard as usual, the lips with it.
- **Listening**: no process of Siri's opens the microphone when it listens, only `corespeechd`, which
  listens all the time for "Hey Siri": the face does not know when Siri listens.

## 5. Capturing and playing back the sound

- **API**: Core Audio's per-process "taps" (macOS 14.2 and later). A `CATapDescription` on the AI app's
  audio processes, with `muteBehavior` set to `.mutedWhenTapped`, then an aggregate device that carries the
  tap, and a callback (`IOProc`) that reads 32-bit float frames. The tap is **private**: a public tap
  outlives the process that created it (pilot, § 2.2).
- **Finding the right process**: the list `kAudioHardwarePropertyProcessObjectList`, filtered by bundle ID
  (`kAudioProcessPropertyBundleID`). Claude Desktop is an Electron app whose sound comes from a helper
  process: the filter is a bundle ID prefix and the responsible PID. The exact identifiers of both apps
  were taken from the pilot (lot 0), not guessed. On macOS 26, Core Audio follows exactly the identifiers
  given to the tap: a helper born after connecting (Claude's audio service, which carries its voice and its
  microphone) makes the tap be redone.
- **Mute without loss**: while the tap is active, the AI app's sound no longer reaches the speakers, and
  Visage plays it back.
- **Passing through while the app listens**: a voice mode runs macOS's voice processing (a
  `CADefaultDeviceAggregate` on the speakers), which lowers every other sound, Visage's playback with it.
  With Claude Desktop's voice mode, on 2026-11-28, the face spoke and nothing was heard. As soon as the app
  opens its microphone, Visage remakes its tap unmuted and plays nothing: the voice plays as it is, and the
  face follows it live, without the lead (as Siri's, always, § 4.5). The playback comes back once the
  microphone has stayed closed ten seconds, a voice mode closing its own between turns. "Read aloud",
  without the microphone, keeps the lead.
- **Buffer**: a lock-free ring buffer (one producer: the `IOProc`; one consumer: the playback). The delay
  **D is 150 ms by default, adjustable from 80 to 300 ms**. No allocation and no lock on the real-time
  thread.
- **Playback**: in the same `IOProc`, on the output of the aggregate, whose main device is the default
  output: capture and playback share a clock, with no drift (validated by the pilot). When the default
  output changes (headphones plugged in, AirPods), Visage rebuilds the aggregate.
- **Starting off the main thread**: until the permission is given, `AudioDeviceStart` stays blocked (90 s
  in the pilot). The interface says it is waiting for the permission.
- **Missing permission**: the app has been playing for six seconds, and nothing non-zero came from it since
  connecting. Visage then offers the *Screen & System Audio Recording* pane of System Settings. Neither the
  app's silence nor the absence of audio cycles proves anything: on macOS 26, a capture by bundle ID does
  not run while the app is silent. A sound heard proves the permission. A tap inert despite the permission
  being ticked, nothing muted and zeros, was seen once with the pilot; its cause is not established (pilot,
  § 4).
- **One clock**: everything is timed in host time (`mHostTime`): capture, playback, displayed frame.
- **Safety**: if Visage quits or crashes, the AI's sound must come back on its own: the mute lasts only
  while the tap is read, and the aggregate dies with the process. **Blocking** (criterion 6, § 11.3):
  measured at the microphone by the pilot (tests 2 and 3). At launch, Visage destroys any public tap named
  "Visage" left by a version that crashed.
- **The AI app's microphone**: Core Audio says, without any permission, when a process of the app has its
  microphone open (`kAudioProcessPropertyIsRunningInput`), never what it hears. Visage reads it four times
  a second: its voice mode or its dictation is listening (§ 7.2).
- **Microphone (option)**: only while the AI app holds its own open, Visage opens the microphone, measures
  each buffer of 1,024 frames (root mean square) and drops it; it closes it three seconds after the app. A
  voice is 12 dB above the room (the lowest level of the last three seconds) and at least −55 dBFS, held
  250 ms through the gaps between syllables. Nothing is recorded or sent.

## 6. Analysing the voice

### 6.1 V1: no model, signal processing

Windows of 25 ms, a hop of 10 ms (100 frames a second), all in Accelerate (`vDSP`):

| Measure | Method | Drives |
|---|---|---|
| Energy, voicing | RMS in dB, zero-crossing rate | speaking or silent, the jaw's opening |
| Intonation (F0) | YIN | brows, nods, questions |
| Vowels, continuously | formants F1, F2, F3 by LPC (Levinson-Durbin), peaks of the envelope | F1 gives the opening; F2 front or back (lips spread or rounded); a lowered F3 the rounding (French "u" and "eu") |
| Fricatives | spectral centroid, energy above 4 kHz | "s/z" lips spread and teeth; "sh/zh" lips forward; "f/v" lower lip under the teeth |
| Closures | an energy drop followed by a burst; nasal murmur (strong lows, weak highs) | "b/p": lips shut before the sound; "m": lips shut |

**Automatic normalisation**: Visage learns the range of F0, F1 and F2 of the voice during the first minute
(sliding percentiles), then remembers it per source and per voice. No manual calibration.

**Why no model first**: no dependency, no heavy file, independent of the language (French works as well as
English), and a few percent of one core are enough.

**Lips or tongue?** It is not the height of F2 that tells p, b, m from t, d, n, k, g: it is its motion. It
falls into a lip closure and rises out of it; the tongue pulls it up, or leaves it flat. Visage weighs both
slopes (a drift under 60 Hz does not count), then the height of F2 at the edges. It guesses on entering the
closure, and confirms 60 ms after leaving it, still within the lead the delay gives. Its traps, met and
settled:

- F1 and F2 merge when they come close (an "a" before a "p"): the next peak is then F3. No vowel has both a
  high F1 and a high F2: such a pair is a merge;
- the frame next to a closure overlaps the silence: its formants lie, it is set aside;
- the voicing bar of a "b" flickers between murmur and vowel: the closure is stitched back together;
- a vowel fading at the end of a sentence is not a murmur: its level falls too fast.

**Measured on 2026-11-26**, on macOS's French synthetic voices (`say`, files only, no sound played), with
`Visage --analyse`:

| Measure | Result |
|---|---|
| Pitch (YIN) | Jacques 127 Hz, Eddy 112 Hz, Flo 243 Hz: plausible; within 3 % on synthetic signals |
| Formants of synthesised a, i, u | F1 within 15–20 %, F2 within 12–20 %; a opens, i spreads, u rounds |
| Closures: lips or tongue | **46 out of 48** (16 VCV syllables — apa, aba, ata… amma, anna — × 3 voices), against 41 before the tuning above. Left: Flo's "m" and one of Eddy's "ibi" |

These settings were tuned on macOS voices; Claude's own voice was then tried through the pilot (§ 4 of its
report) and in the app.

### 6.2 V2, only if V1 misses the criteria of § 11.3

A multilingual phoneme recognition model (the wav2vec2 family), converted once to Core ML outside the app
and run on the Neural Engine. It is a model file, not a code dependency. Its licence must allow
redistribution in an MIT repository. The output stays the same (§ 7): the rest of the app does not change.

### 6.3 The lips, learnt from people speaking (2026-11-29)

**Why.** The rules of § 6.1 read a vowel's opening and roundness, the closures and the fricatives: a mouth that
opened and shut in time, but not as a person's does ("the sync is good, the mouth's movements are not
realistic", 2026-11-29). On 50 sentences of a speaker Visage never heard (GRID's s20), the portrait's opening
followed the real lips' with a correlation of 0.57.

**What.** A small network reads the lips from the voice (`LipReader`): four dilated convolutions, 160 channels,
450,000 weights (1.8 MB, `Resources/Mouth`). Every 10 ms, it says where the mouth stands among the speaking
mouth's six main modes, the space of the portraits' key mouths (§ 8.1). Each mouth hears 500 ms of the voice
before it and 100 ms after: it comes 100 ms late, within the delay D (§ 3). It runs hop by hop in the analysis'
thread, with Accelerate: a few matrix products, no model runtime, on every Mac, Intel included. On the same 50
sentences: **0.794**, and on time. Around the "b" and "p" of 314 words of sentences it never heard, the lips
shut (within 15 % of their range from their lowest) on **89 %**, against 42 % with the rules (299 words, three
speakers) and 95 % for the real lips.

**Learnt from.** The GRID corpus (34 speakers filmed reading short English sentences, CC BY 4.0): four speakers,
3,470 sentences, nearly three hours (s11's alignments name other sentences: its silences are found in its sound,
by the level's gate). On each frame, LivePortrait's own lip keypoints (§ 8.1), against the speaker's rest (the
median of their silent frames): what the network says is what LivePortrait draws, but for the drawing's scale
(§ 8.1). The spectrum is stretched or squeezed by up to 15 % (a longer or shorter vocal tract) and the level
moved by ±4 dB, so that other voices sound like these. It never heard French: the sounds it hears are the same,
but a French "u" was never shown to it.

**In.** The log-mel spectrum: 80 bands from 50 Hz to 7.6 kHz, 25 ms windows every 10 ms, the power over the
window's energy and the transform's length, which no sample rate changes (the system's voices at 44.1 and
48 kHz: nine hops in ten within 6 % of the mouth's range of where they put it at 16 kHz); less the voice's
level. The level is one known live: from −12 (in nats, a voice's usual level), it rises with the loud frames in
0.2 s and falls in 3 s, a frame more than 6 below it (a silence) leaving it be. The training takes the same rule
(`mouthlib.level`): the first network learnt a sentence's 95th percentile, which nothing live can know before
the sentence ends. Settled, two voices 6 dB apart open the mouth alike; the analysis lives as long as the
capture, so the level is learnt once. Never below a floor per band, the quietest GRID gets (its 1st percentile
against the level): a synthetic voice falls as silent as no room ever is, a tenth of its sound below anything
GRID has, and the network, which never heard such silences, left the mouth open in them (2026-11-29).

**Out.** Each voice's mouth, recentred on the people's. The network reads how a mouth moves better than where it
sits: it read some synthetic voices wide open throughout (a mean of −3.7 on the opening, against −1.3 for GRID's
speakers as they speak). A voice's own mean mouth is followed over its spoken hops in 4 s and brought back onto
theirs (`mouthlib.adapt`); the movements stay the network's. On five system voices, every mean lands at −1.3,
and four of them shut the lips in 37 to 49 % of their sound's dips, against 0 to 12 % (2026-11-29).

**Heard as it is captured.** Siri's sound always passes through, and an app's in a voice mode (§ 5): Visage hears
it as it is captured, with no delay D to read 100 ms ahead in. The portraits' lips then stayed at rest ("their
lips no longer move when Siri or Claude speaks", 2026-11-30). A second network, the same but hearing 600 ms of
the past and nothing ahead (`lips-now`, trained with `VISAGE_LIPS_AHEAD=0`), gives each hop's mouth with the hop;
the face takes it whenever the first's is not there yet, never past the analysis. On s20's 50 sentences:
**0.738**, 10 ms behind the real lips (the first: 0.794, on time).

**Checked** (`LipReaderTests`): on a probe sound written by `export.py` (`lips-probe.json`, `lips-now-probe.json`),
the app's lips are the training code's within 10⁻⁵; the sample rates, the level and the recentring as above; a
hop has the second network's lips as soon as it is read, the first's 100 ms later.

**The chain**, outside the app, once (`tools/mouth`; the models and the data in `~/.cache/visage-lab`, the
corpus deleted once the network is made):

```
tools/mouth/
  extract-fast.py      for each GRID sentence, LivePortrait's motion frame by frame, and the sound (16 kHz)
  extract.py           the same, with the 203 landmarks (the inner lips), slower: a tenth of the sentences
  eval-lips.py         the yardstick: a speaker kept apart (s20), 50 sentences, their lips' real opening
  mouthlib.py          what the scripts share: the features, the voice's level, the network
  train.py             the network, about two minutes on Apple's GPU; VISAGE_LIPS_AHEAD=0, the one hearing
                       nothing ahead
  eval.py              the rules (sim.py replays them from `Visage --analyse`) against the network, on the
                       yardstick
  keys.py              the key mouths (§ 8.1), into tools/portraits/mouths.npz
  export.py            Resources/Mouth: the weights, their head turned into the key mouths' coordinates, the
                       level's rule (lips, or lips-now); and the tests' probe
  regen.sh             the faces' key mouths made again, their poses kept
```

## 7. Animation: what makes you believe it

At every frame, the animation produces **the 52 ARKit weights**, the **head's pose** (three rotations) and
the **gaze** (the eyes' rotation).

### 7.1 While it speaks

1. **Anticipation**: the mouth's shape at time *t* comes from the analysis of *t* + 60 ms (adjustable). The
   lips form before the sound, never after.
2. **Jaw and lips apart**: the jaw follows the energy and F1; the lips follow F2, F3, the fricatives and the
   closures. These rules move the point head; a portrait's mouth is the lips the network reads (§ 6.3),
   jaw and lips together, as people move them, which the rules still shut on "p", "b" and "m" (point 4).
3. **Smooth transitions**: a damped spring per channel, a fast attack and a slower release. No jump from
   one shape to the next.
4. **Closures first**: on "b", "p" and "m", the lips' closure wins over the jaw for 40 to 80 ms. That is
   what the eye checks.
5. **The voice moves the whole face**: a rising intonation lifts the brows; a stressed syllable (a peak of
   energy and F0) gives a small nod; at the end of a sentence, the head settles and a blink becomes likely.
6. **Four states**: *speaking* (this § 7.1), *listening*, *thinking* and *waiting*, detailed in § 7.2.
7. **Gaze**: towards the camera by default. As an option, Vision finds your face in the camera's image, and
   the gaze, then the head, follow you. Nothing is recorded.
   - **Your smile and your wave** (camera option): Vision reads your lips and your hands ten times a second.
     A smile (the mouth wider than at your own rest, learnt over a few seconds, its corners lifted) is
     answered after a beat with a short smile, about two seconds whatever yours lasts, and none again for
     fifteen seconds: Vision can take a word or a head come closer for a smile, and a face that answered
     every smile it thought it saw, as long as it saw it, grinned on, teeth showing, at someone who did not
     smile (2026-11-29). A "smile" seen six seconds on is your rest after all, learnt anew; a camera that
     stops sending images (turned off, taken, the lid shut) sees nobody after a second and a half. A wave
     (an open hand raised to the shoulder's height or above, three fingers up, three readings out of six) is
     answered with a broad smile held almost three seconds, the brows raised and a nod; the next one counts
     four seconds later. Speaking, the face smiles only through its words
     (`SmileReader`, `WaveReader`, `FaceAnimator.answer`).
8. **Never mechanical**: coherent noise (simplex), drawn at random at every launch. Two blinks never fall at
   the same interval.
9. **Sync to the display**: each frame is computed for the sample that will be **heard** at the moment the
   frame is **displayed**. That moment is the display time (macOS 14's `CADisplayLink`), plus the device's
   output latency (Core Audio), plus a **"lip offset"** setting from −100 to 300 ms, for Bluetooth
   headphones.

### 7.2 At rest: alive, even when it does not speak

A frozen face gives the machine away at once. At rest, Visage stays alive on three layers that add up: the
face, the moment of the conversation, and the hologram. Everything is drawn at random (coherent noise,
random intervals), so that nothing repeats.

**The face**

| Movement | Rhythm | Detail |
|---|---|---|
| Breathing | 12 to 16 a minute | the head barely rises and falls, the nostrils open a little |
| Blinks | every 2 to 6 s | 100 to 150 ms; sometimes double; more frequent just after a sentence |
| Micro-saccades | every 0.5 to 2 s | tiny jumps of the gaze, which keep the eye from looking painted |
| The gaze wanders | every 5 to 15 s | it rests elsewhere for a second or two, then comes back to you (or to the camera) |
| Head drift | continuous | slow, a few degrees, never periodic |
| Micro-expressions | every 20 to 60 s | the start of a smile, a moving brow, pressed lips; never two at once |

**The moment of the conversation**

- *listening* (the AI app has its microphone open, § 5): the gaze stays on you, without wandering; with the
  microphone option, the head often nods at the pauses in your sentence (after 0.5 s of voice and 0.2 s of
  silence, never while you speak), without it now and then. Brows that follow your intonation will wait: it
  would take analysing your voice, not only its level;
- *thinking* (between the end of your sentence and its answer): the gaze rises or moves aside, the head
  tilts slightly, the lips press together. Your sentence is over after 0.7 s of silence, if you spoke for
  0.3 s at least (microphone option); a dictation is over when the app closes its microphone after 1 to
  90 s (longer, it was a voice mode being closed). With no answer, thinking stops after 15 s;
- *speaking*: the AI's voice, its pauses under 0.8 s included. For 0.4 s more, the microphone hears its
  voice through the speakers: that is not you;
- *waiting* (nobody speaks): the movements of the table, alone.

**The hologram**

- a glow lower than when speaking (about −30 %), a slow flicker;
- the scanlines always scroll, but the scan band passes only every 6 to 12 s;
- dust floats in the projector's beam;
- a very rare glitch, at most once a minute;
- in halftone rendering, the light falling on the face turns very slowly: the screen breathes.

**The transitions**

- *rest → speech*: the mouth opens slightly before the first sound (anticipation, § 7.1), the glow rises in
  150 ms;
- *speech → rest*: back in 300 to 500 ms, the mouth closes, a blink becomes likely;
- *standby*: after 5 minutes without a voice (adjustable), the eyelids grow heavy, the light dims, and the
  face comes apart into dust down to a cloud of points that breathes. It forms again as soon as the voice
  returns, or when the mouse hovers over it;
- *signal lost* (the AI app is closed, or the capture dropped): the face freezes into an unlit cloud of
  points, and the menu bar icon says so.

**Economy**: 30 frames a second at rest, 15 in standby, no rendering while the window is hidden.

## 8. Faces and hologram rendering

### 8.1 The faces: portraits animated from a still

**Why.** Visage's first faces were ten MakeHuman heads (MPFB2, CC0), drawn as points and, towards the
realistic end, as textured surfaces. However they were dressed (community skins, irises, hair), they stayed
game characters, and their hair a helmet; a still put on the depth of a fitted head (2026-11-28) kept the
photograph's beauty but tore at the lips and stretched when it turned. The faces are now **portraits**: an
image generator draws invented people, and a portrait-animation model, run once by `tools/portraits`, makes
them speak, blink and turn. The app never runs the model: it plays a small library made from it.

**Who.** Invented people only (synthetic, in the image of no real person), drawn for Visage: never a photo
of someone. The twenty faces, ten women and ten men, come from a sheet of twenty portraits
(`tools/portraits/sources`), named after stars; Iris's hair was turned blue by `recolour.py`.

**The chain** (`sh tools/portraits/make.sh <portrait> <id> [<hair r,g,b>]`, about a minute a face):

```
tools/portraits/
  sources/<id>.png     the still, cut from the sheet (300 × 250)
  enlarge.py           Real-ESRGAN × 4, mixed at 60 % with a plain Lanczos enlargement: the eyes and the
                       hair crisp, the skin keeps its grain instead of turning to plastic
  mask.swift           Vision's person matte: the nights show around the person (§ 9.4)
  landmarks.swift      Vision's face landmarks: where the eyes are
  recolour.py          another hair colour, its light kept (optional)
  mouths.npz           the 32 key mouths, learnt from people speaking (tools/mouth/keys.py, § 6.3), committed
  portrait_lib.py      LivePortrait (MIT), on Apple's GPU: the face's expressions, frontal, in its 512 crop
                       (the 32 key mouths, laid on the lips' keypoints only; the lids half and wholly shut;
                       a smile, as LivePortrait's own editor makes one),
                       and the whole portrait turned over a grid of poses (yaw −15° to 15° by 5°, pitch −6°
                       to 6° by 3°)
  package.py           the expressions enlarged again and pasted back, the matte, the flows, the index
  inside.py            the mouth's inside: where each expression's lies (LivePortrait's 203 landmarks give
                       the inner lips, GrabCut sets them on the picture), and the widest open one's teeth
                       and tongue, as two layers; each expression's jaw
  hologram.py          the expressions' flows to the face at rest; the features' lines (the photograph's edges
                       where the landmarks put the eyes, the brows and the lips); the relief, from Depth
                       Anything V2 Small's depth of the portrait, and the points' grid laid over it; the
                       face's skin (§ 8.3)
  make.sh              all of it, into Resources/Faces/<id>
  closelips.py         a bust's still with its lips shut (§ 8.4)
  busts/<id>/          a bust's prompts: the person, the poses, the gestures (§ 8.4)
  gesture.py           a bust's clip made a gesture: the face's place on each frame, the body's flow, the matte
  bust.sh              the bust's poses, drawn then made portraits, and its gestures, filmed then laid out, into
                       Resources/Faces/<id>/bust
Resources/Faces/       the portraits, committed (faces.json lists them: id, name, gender)
```

The models live outside the repository, in `~/.cache/visage-lab` (about 1.7 GB, deletable once the faces are
made): LivePortrait's code and human weights (MIT; its InsightFace detector is for non-commercial use, which
a free tool run at home is), Real-ESRGAN's x4plus weights (BSD-3), Depth Anything V2 Small's code and weights
(Apache-2.0), and a Python 3.12 environment for them.
`make.sh`'s header lists what to fetch and from where.

**What a portrait holds** (`Resources/Faces/<id>/`, about 5.5 MB):
- `base.jpg`, the enlarged portrait (1212 × 1008), frontal, mouth closed;
- 35 expressions (the key mouths `k00.jpg` to `k31.jpg`, `half.jpg`, `blink.jpg`, `smile.jpg`): the face
  re-drawn, over the moving face only (its jaw's way down included, faded out around it), a third of the
  portrait;
- `matte.png`, the person;
- `flows.bin`: for each of the 35 poses, where each point of the turned portrait lies on the frontal one
  (64 × 53, half floats), measured by optical flow between the model's turned and frontal portraits;
- `features.png`, the hologram's lines: for each point of the portrait, the way to the nearest line and that
  line's strength (half the portrait's size);
- `expressions.bin`: for each expression, where each of its points lies on the face at rest (half floats, a
  value every 6 pixels, smoothed), over the moving face only: each expression was enlarged on its own, and
  the hair's grain differs from one to the next;
- `relief.png`, the surface's normals (half the portrait's size); `surface.bin`, the points' grid laid over
  it (a quarter of the size, half floats); `skin.png`, the face against the hair and the clothes;
- `cavity.png`, `upper.png`, `lower.jpg`, over the mouth's box: where each expression's mouth is open, one
  layer under the other; the upper teeth, and the lower teeth and the tongue, of the widest open expression;
- `portrait.json`: the grids, the key mouths' coordinates, the eyes' band, the head's box (hair to chin), the
  flows' sizes, the mouth's box, each expression's jaw, the face's own tilt.

**How a frame is drawn** (`PortraitHead`, § 8.2): the lips the network reads (`FacePose.mouth`, § 6.3) pick
the four nearest key mouths, each weighted by a Gaussian of its distance against the nearest's
(`keyMouths`, 0.25 wide); the lids
(`eyeBlink`) lay the half-shut, then the shut eyes over the eyes' band; the head's pose, turned towards the
viewer as the 3D head was, picks the four flows around it. The expression is **warped** by the blended flow,
never two poses laid over each other: laid over, they showed the eyes twice. The tilt turns the picture about
the neck. The model counts its angles the other way round from Visage, on both axes: `PortraitHead.angles`
converts them, and a test pins the signs.

**One shape, never two mouths.** A frame mixes four expressions (and the lids' images), and a plain mix of
their pictures showed two mouths at once whenever it went from one to the next: the mouth seemed to blink
(2026-11-28). Each expression's flow says where each of its points lies on the face at rest
(`expressions.bin`): the frame moves the face at rest by the flows mixed as the expressions' weights, and
brings each expression onto that one shape before mixing their colours. Between two openings, the lips slide
from one to the other.

**One inside, behind the lips.** LivePortrait draws each expression's teeth and tongue anew: a row of teeth
in one, two in the next, a tongue in a third. Mixed, even on one shape, they came and went as the mouth
moved (2026-11-28). Each expression now brings its lips only (`cavity.png` cuts out its own inside, and
the expression's flow there is taken from the lips around), and the frame shows the face's one inside
behind them: the widest open expression's upper teeth, still, as on the skull, in front of its lower teeth
and tongue, which go down with the jaw (the lower lip's middle, each expression's `jaw`, mixed as the
expressions are). Where the widest open mouth shows nothing, the mouth's own shadow. A slightly open mouth
shows the upper teeth's edges; wide open, both rows and the tongue; never a tooth that comes and goes.
A face leaning sideways (a pose with the cheek on a hand, about 40°) is measured upright: `inside.py` turns its
pictures about the lips until the eyes lie level, finds the inside there, and turns the layers back; the lower
teeth go down along the face (`tilt`), not the portrait. Under 10°, as every portrait made from a still (at most
6°), the face is measured as it stands, and its layers are those it always had.

**The mouth's pace.** Followed as is, the animator's mouth twitched on a photograph. The portrait's lips are
damped as a jaw with its weight (`PortraitHead.damp`: critically, in about 25 ms, never beyond their target),
their six coordinates alike; on "p", "b" and "m", as the analysis hears them, they shut over that
(`PortraitHead.lips`, the animator's `mouthClose`): lips are light, the damping does not hold them back. The
network shuts them on GRID's speakers, but hardly ever on a synthetic voice, whose closures fall to a silence no
room has (2026-11-29). The damping delays them by about 15 ms, so a portrait reads the lips that much further
ahead (`HeadModel.voiceLead`), live and in the file mode, when the analysis has them that far. The animator
passes them on as they come: followed once more, in 20 ms, the mouth fell 45 ms behind the real lips (s20,
2026-11-29); now about 10 ms (2026-11-29, four speakers).

With the rules (§ 6.1), damped in 45 ms, without the lips, and with a jaw slower to come back up (2026-11-28),
the mouth was fluid but no longer kept time with the voice. Measured on five French and English sentences and
three of the clips (84 closures of the lips): it shut on 14 % of the "p", "b" and "m" where the 3D heads shut on
75 %, and made 2.9 wide movements a second (more than a fifth of its range) where they made 4.3, a syllable in
three lost. Now: 89 % and 4.1, with fewer jolts than the 3D heads, the mouth about 40 ms ahead of the sound as
theirs. The jaw comes back up in 50 ms and the lips meet in 15 (§ 7.1, point 3), for every head.

**The mouth's shapes.** The model's own controls open the mouth (its lip ratio) and narrow it (its pursing), but
never round it: the first portraits never said "o". The shapes were then taken from people speaking, four of
them ("a", "o", "ou", "i") mixed over 8 openings and 3 roundnesses (2026-11-28): a mouth that only opened and
rounded. They are now the **key mouths** (`tools/mouth/keys.py`): GRID's speakers' lips, every frame, against
their rest, in the speaking mouth's six main modes (95 % of its movement); k-means keeps 32 of them, the rest
one, spread by a quarter so that the widest stay within reach. Laid on the portrait's lips alone, twice as far
as GRID's lips moved: from GRID's small faces (360 × 288), LivePortrait's motion reads about half of a mouth's
opening. Drawn as read, a key mouth opened half as wide as the speakers' own lips near it (the inner lips' gap
over the mouth's width at rest: 0.12 against 0.24); drawn twice as far, 0.18 to 0.30 against 0.24 to 0.30, its
widest as wide as theirs. A frame mixes the four nearest: they keep 94 % of the real lips' movement, 92 % of the
network's. Taken from the median of all the frames rather than the rest, the keys sat up to a third of their
range off the network's mouths, and kept 90 % of them.

**The frame.** The window frames the head, hair included: at most 62 % of its height and 80 % of its width,
its top 12 % below the window's, centred. The portrait's own edges fade out: a still cut at the top of the
hair (Nova's bun) or the shoulders never end on a line.

**The limits**: the head turns 15° each way and nods 6°; beyond, it stops. The gaze stays on the viewer. A
portrait's 36 images take about 155 MB of GPU memory (140 MB before the key mouths).

**Choosing the face**: a grid of thumbnails in the settings (each portrait at rest, made the first time the
window opens, off the main thread), a list of names in the menu; the charter's point head besides. The new
face is read off the main thread, then replaces the old one with a 0.6 s fade after a brief glitch, even
while it speaks. A face saved before 0.3 (a MakeHuman head) becomes the first portrait.

### 8.2 The rendering: a real hologram

A **home-made Metal** renderer: a single head to draw, a tailor-made effect, and no tie to SceneKit
(deprecated in 2025) nor to RealityKit. The **shaders are compiled at launch** from their source
(`makeLibrary(source:)`): Xcode's Metal toolchain is not needed. A portrait is a warp and a blend of its
images on the GPU (§ 8.1). For the point head, morphing runs on the processor,
position = base + Σ (weight × delta) over the vertices of each sparse target only: a few tens of thousands
of points, a fraction of a millisecond.

The effect is built in layers, each adjustable:

1. **The projector**: a discreet plinth under the head, a cone-shaped beam of light (additive gradient) and
   dust floating in the beam. It can be hidden.
2. **The head's light**: a portrait is drawn whole into the light buffer, cut out by its matte, then takes
   the layers below like the points (§ 8.1, § 8.3). The charter's point head:
   - additive transparency, the points turned backwards going dark;
   - a glowing outline (Fresnel).
3. **The signal**:
   - scrolling scanlines, interlacing (every other line a little darker, alternating at each frame) and
     grain;
   - a slight flicker;
   - a rare glitch: shifted horizontal slices and chromatic aberration.
4. **The voice in the light**: the glow and the flicker follow the voice's energy. The face lights up when
   it speaks.
5. **The appearance**: on connecting, a scan band sweeps down and builds the head line by line. On
   disconnecting, it dissolves.
6. **The halo**: a two-pass bloom.
7. **Parallax** (camera option): Vision follows where your head is, and the head turns towards you, by up
   to 13° sideways and 7° up or down, with the gaze. Turned the other way, as an object behind glass shows
   its side to who moves, it seemed to look away from the person (2026-11-28). The camera's frames are
   taken unmirrored, whatever macOS would do with them.
8. **The colour**: the charter's braise (`#FFC978`) by default, with a palette to choose from; a point cloud
   mode as an option, the mark's.

The style stays that of a generic science-fiction hologram: it imitates no work in particular. The target
is 60 frames a second (120 on a ProMotion display) while it speaks, 30 at rest.

### 8.3 The realism gauge

A "Realism" slider in the settings, under the grid of faces: from 0 %, the hologram, to 100 %, the
photograph. 80 % at first launch.

- **The hologram**: points of light, laid and lit as the 3D heads' were. The first portraits' points filled
  the face evenly, then a line drawing showed it flat, then points lit by the relief on a grid flat on the
  picture read as a sketch (2026-11-28). The heads' points were their mesh's vertices, spread evenly over
  the head: on the screen, their rows drew closer where the surface turned away, and the light caught them
  there. The portrait's grid lies on its relief likewise (`surface.bin`: each point's way along the surface
  from the face's middle; 75 rows per height of the portrait where the face looks at the viewer, up to
  twice closer where it turns away; the rows rising towards the ears below the eyes, as the jaw does): few
  points, small and dim, where the face looks at the viewer, more, bigger and brighter on the contours, the
  nose's sides, the eyes' hollows, the lips (`relief.png`). The hair and the clothes keep fewer, dimmer
  (`skin.png`). The eyes, the brows and the lips, which a relief hardly shows, are beaded along their lines
  (`features.png`, 115 per height). A point is round and at least a pixel and a half wide, whatever the
  window. The points ride on the very shape the photograph shows (§ 8.1), so that the two never part
  between 0 % and 100 %; inside an open mouth, none shows.
- **The blend**: the points fade as the photograph rises, in the hologram's colour first, then in its own; the
  halo, the scanlines, the flicker, the band and the plinth fade likewise.
- **The point head** has no photograph: it ignores the gauge.

`Visage --render … --realism <0-100>` films at a given level, or sliding the gauge (`--realism 0-100`);
`--snapshot` adds the sheet of the faces at 0 % and at 100 % (`faces.png`, `faces-real.png`).

### 8.4 The bust: poses and gestures (2026-11-30)

**Why.** A face speaks; a person also holds herself, and moves her hands. Asked for on 2026-11-29: the same person
from the waist up, in a few poses (leaning on her hand, a little wave, thoughtful, explaining, a look over the
shoulder) and gestures, rendered real. Clothed, always: the prompts ask for it and the negative prompt rules out
the rest. Nova first.

**The poses** (`sh tools/portraits/bust.sh <id>`, once the face's portrait is made): an image editor,
Qwen-Image-Edit-2511 (Apache-2.0, run in 4 bits on Apple's GPU by mflux), draws the person anew from her portrait,
in each pose's words (`tools/portraits/busts/<id>/poses.txt`, after `person.txt`: who she is, her clothes, the
framing, the light; `negative.txt`), 1152 × 960, about 18 minutes a pose. Each still then goes through the
portraits' chain (§ 8.1) as it is, without the enlargement, into `Resources/Faces/<id>/bust/<pose>`; `bust.json`
lists the poses, the first one at rest. The models live in `~/.cache/visage-lab` with the others (`bust.sh`'s header).

- **The face stays hers only when it is large in the picture**: from head to foot, the editor drew someone else
  (2026-11-29); from the waist up, as the photograph that inspired the bust, it keeps her.
- **Closed lips.** The editor keeps a smile's teeth even when asked for closed lips, and a portrait speaks from
  its mouth at rest: `closelips.py` shuts them by LivePortrait's own lip retargeting, nothing else of the picture
  moving (`shut` in `poses.txt`).
- **The mouth at a bust's scale.** A face leaning on its hand (about 43°) is measured upright (§ 8.1, the inside),
  and its key mouths opened half as wide as a portrait's: they are laid 1.8 times further (`VISAGE_DRAW`, the
  second column of `poses.txt`).
- **The frame.** A pose's `portrait.json` says its `frame`: the window frames the whole picture, as large as it
  can, centred both ways, rather than the head (§ 8.1, the frame); its edges fade out as a portrait's do.

**The gestures** (`gestures.txt`, after the poses): a video model, Wan2.2-TI2V-5B (Apache-2.0, run in 8 bits on
Apple's GPU by mlx-video), films two seconds of a pose's still moving, in the gesture's words (768 × 640, 24 frames
a second, about 6 minutes); `gesture.py` makes the clip a gesture, into `bust/gestures/<name>`. Nova's: she lifts
her head from her hand, her fingers move on her cheek, a wave, an explaining hand, a finger tapping her chin, a
shoulder lifted: each pose has its own.

- **The face drifts.** The model keeps the hand and the body, but it redraws the face as the expression changes:
  a second in, it was someone else's (2026-11-29). Neither shorter clips (the drift follows the expression, not
  the time) nor LivePortrait redrawing the still's face with each frame's movement (misplaced as soon as the head
  moves much) held it. What holds is **the pose's own face, laid on each frame**: LivePortrait's 203 landmarks, on
  the still and on each frame, give a similarity (place, size, tilt), smoothed over the frames; inside the face's
  oval (the landmarks' hull as an ellipse, its edge softened), the still's face, around it the frame. In the app,
  that face is the speaking one: the mouth, the lids and the smile go on over the gesture.
- **There and back.** Played forward then backward (97 frames, 4 s), a gesture ends on its first frame, the
  still itself: it leaves its pose and comes back to it, with no cut. It rises over the still's own picture in
  0.3 s and fades back into it alike: the model's first frame, through its own encoder, is not quite the still.
- **The body for the hologram.** Each frame's optical flow to the still (DIS, 64 × 53 as the poses' flows) says
  where its points lie on the still: the hologram's points ride on the moving body as on the face (§ 8.3).
- **The matte.** Vision's person, for each frame, under its picture in the same movie, twice as high: H.264 has
  no alpha.
- `<name>.json` holds the pose, the rate, the frames one way, each frame's face (the affine from its 0…1 to the
  still's) and the oval; `<name>.bin`, the flows; `<name>.mp4`, the movie (about 1.2 MB a gesture).

**How a gesture is drawn** (`Gesture`, `GesturePlayer`): its movie is decoded in order, onto the GPU, as its frames
come (`AVAssetReader`, a Metal texture over each picture), never held whole: a hundred frames would take 190 MB. The
pose's portrait is drawn as ever, but under a gesture each point of the window reads the still where it lies on it:
inside the oval by the face's affine, around it by the body's flow, which gives way to the affine from 1.3 of the
oval's radii to its edge (made on the clip's own face, which drifts, the flow read the still's brows a second time in
the oval's soft edge: Stella's lift, 2026-12-05); the colour and the matte are the movie's around the oval, the
speaking portrait's inside. The head's own movements (§ 7.2) and the viewer's parallax hold still under a gesture: the
clip moves the head. A bust's pose never tilts its whole picture.

**Changing poses** fades over 0.6 s, without the glitch of a change of face; the pose going stays longer under
the one coming (1 − e² rather than 1 − e): the same person, mostly over herself, never turns half transparent.
The portraits' mouth is damped once per frame, whichever portraits are drawn: two poses fading keep one mouth.

**Who directs** (`BustDirector`, seeded): the first pose is the bust at rest, the inspiration's (leaning on her
hand), and it holds it almost all the time (asked on 2026-11-30: the poses changed at every sentence's end, too
often). Once an hour, when the AI's voice pauses 0.35 s (a sentence's end, not a comma's) or is silent, the bust
takes one of its other poses at random, whose gesture follows once it has settled (1 s); a minute later, the same
way, it comes back to rest. In silence, after 2 s, then every 15 to 30 s, the pose makes one of its gestures,
which comes back to it; a pose without any holds still. A gesture plays to its end whatever the voice does, the
face speaking on it, and nothing changes under it.

**In the app**: a "Bust" switch in the settings, under the faces, and in the face's menu, for a face that has a bust:
Nova's five poses (leaning on her hand at rest, a wave, thoughtful, explaining, over the shoulder) and six gestures,
in `Resources/Faces/nova/bust` (about 24 MB); Iris's, Vega's, Lyra's, Aurora's, Maia's, Luna's, Stella's, Celeste's
and Elara's alike, each from her own portrait, in her own colour (`iris/bust`, `vega/bust`, `lyra/bust`,
`aurora/bust`, `maia/bust`, `luna/bust`, `stella/bust`, `celeste/bust`, `elara/bust`, about 25 MB each). The window
turns landscape, 624 × 520 (its pictures' 6 by 5, times the face's size); the bust is read off the main thread, about
a second, then fades in. Its five poses take about 195 MB of GPU memory; each gesture's movie is opened ahead, off the
main thread, and decoded as it plays (`BustStage`). The settings' preview shows its first pose, at rest.
`Visage --render … --bust` films a face's bust as its director makes it (960 × 800, the director seeded alike every
time).

## 9. Window and settings

### 9.1 Two window modes

| Mode | The window | What for |
|---|---|---|
| **Floating** (the default) | No frame, invisible background and shadow: only the head floats, above every window, on every desktop and above full-screen apps. It is moved by dragging the head. | The hologram effect, always in sight. |
| **Classic** | A normal window with a title bar and a dark background. | Screen sharing, video recording, a "showcase". |

A third mode, transparent among the other windows, was removed on 2026-11-26: the face went behind Claude
as soon as Claude was clicked. A setting saved with it reads as "floating". The mode changes live, from the
menu bar or the settings.

### 9.2 Menu bar and settings

- **The menu bar icon** gives the state (connected to Claude, waiting), shows or hides the face, picks the
  face and the window mode, opens the settings, and quits.
- **Its windows open in front**: with no icon in the Dock, macOS never brings Visage to the front, and its
  windows opened behind the others. While the welcome, the connection or the settings are open, Visage
  becomes an ordinary app, in front, with an icon in the Dock; it goes back to the menu bar when they close.
- **The settings**, in their own window in the charter's colours, the animated logo at the top: on the
  left, the preview of the face at rest, as the choices make it; on the right, in cards, the face (grid, its
  bust when it has one, realism gauge, size from 50 to 200 %), the hologram (colour, halo, scanlines, plinth
  and beam, flicker and glitches), the conversation (is the AI listening? the microphone option, Siri among
  the AIs), the camera, the window (the two modes, explained), the sync (delay, anticipation, lip offset).

### 9.3 Several faces (2026-11-28)

- **A face each**: several faces can float at once, each with its AI, its head, its realism, its size, its
  hologram and its window (`FaceSlot`): Claude Desktop in one, Siri in another. The sync, the camera, the
  microphone and "Siri among the AIs" are shared.
- **One AI, one face**: two faces on the same app would mute it and play its voice twice. Connecting a face
  to an AI another face listens to takes it from that face; « Connect my AI » says "With another face" on
  its card.
- **The menu** lists one menu per face, named after its head and its AI, then "Add a face"; with a single
  face, its items as before. A face's right click opens its own. **The settings** gain a tab per face, "Add a
  face" and "Remove this face"; their cards show the selected face, but for the shared ones.
- **Saved** as `faces`, an entry per face; the first one's window keeps its place. The settings Visage kept
  before, each under its own name, become the first face. Claude Code's voice reads `faces` to know whether
  a face listens to Claude Code, and which head.
- **A log**, at last: each connection writes its states, its taps and, while its app plays, whether its
  sound comes through (`log show --predicate 'subsystem == "com.devinthehood.visage"' --info`). On the
  first try with two faces, Siri's stayed still, and nothing could tell which capture failed.

### 9.4 A night behind the face (2026-11-28)

- **Why**: on a pale desktop, or a busy wallpaper, the hologram's fine light was lost; the floating mode, the
  best one, became useless there.
- **What**: an option per face, "A night behind the face", in either window mode, among six, all drawn by the
  shader and never copied from a picture: *Neon night* (a deep petrol blue, an amber haze low down, far
  lights blurred by distance that barely twinkle, a fine rain), *Amber haze* (a city drowned in a warm dust),
  *Blue rain* (cold, a heavier rain), *Pink neon* (magenta and cyan signs blurred by the night), *Towers* (the
  windows of far buildings, lit here and there) and *Studio* (a dark warm grey, a soft light from below). All
  darken towards the screen's corners. The first version, a single night, was saved as a yes or no: yes
  reads as the neon night.
- **One night for two faces**: it is drawn in the screen's coordinates, not the window's. Two faces side by
  side, each on half the screen (Rectangle's shortcuts, or by hand), share one continuous night.
- **The head stays whole and centred**: it fills the window's height, or its width when the window is
  narrower than the face's own (420 by 520); a whole screen, half of one or a thin column frame it alike.

## 10. Technical architecture

### 10.1 In `macos-utils`

Visage is one more utility of `macos-utils` (public, MIT), laid out like the others:

```
macos-utils/
  README.md               one more row in the utilities table, and its requirements
  data/doc/VISAGE.md      the user documentation, in English: requirements, sources, installation, usage
  data/sources/visage/    Visage's sources (§ 10.2), including docs/specs.md, this specification
  .claude-plugin/         the repository's Claude Code marketplace: Visage's plugin (§ 4.4)
```

Visage follows the repository's conventions:

- a `build.sh` that builds without Xcode (the Command Line Tools are enough), with `--install` and
  `--universal`;
- the identifier `com.devinthehood.visage` and an ad hoc signature (`codesign --sign -`): no notarized
  DMG, a source you assemble yourself. For convenience, `data/sources/release.sh` also packs that source
  into a universal archive for GitHub's releases page, reproducible byte for byte, so that a download can
  be checked against its tag;
- an interface in English, like Awake and Siphon, translated into French (`Localizable.strings` in en and
  fr, following the system's language), in the system font: the app embeds no font (charter, § 4);
- an app icon drawn by code at build time (`brand/generate.sh --iconset`): no bitmap in the repository;
- commit messages in French, like the rest of the repository; code, comments and documentation in English.

Two adaptations of the repository, at lot 1:

- **`CONTRIBUTING.md`** described a "deliberately small" collection, one you can read end to end before
  running it. Visage is much bigger than Awake or Siphon. The rule evolves: each utility stays readable and
  free of third-party packages, and Visage documents its modules so that it can be read piece by piece.
- **The weight**: `macos-utils` weighed about 1.7 MB on 2026-11-26, and every clone carries every utility.
  The faces are therefore kept small: a portrait under 8 MB (a test checks it), about 5 MB. They are rebuilt
  only when needed, because every rebuild adds to the history. The `.gitignore` leaves out Visage's `build/`.

### 10.2 The code

**Swift 6, compiled by `swiftc` like the other utilities of `macos-utils`, macOS 15 at least** (the atomic
counters of the `Synchronization` module). The pilot confirmed macOS 26's capture by bundle ID
(`bundleIDs`, `processRestoreEnabled`: pilot, § 2.6 and § 4): Visage takes it when it finds it, and follows
the processes itself on macOS 15. The minimum therefore stays macOS 15, which keeps the Intel Macs from 2018
on; macOS 26 reaches only four Intel models. The app is built for Intel too (`x86_64`,
`build.sh --universal`). It is developed on macOS 27.

**No SwiftPM.** With the Command Line Tools at hand (Swift 6.4.2), SwiftPM could not even link the manifest
of a blank package: its `PackageDescription` library does not match the compiler (seen on 2026-11-26).
`build.sh` therefore compiles each module of `Sources/` into a static library, in dependency order, then
links the app: fewer moving parts, and the repository's convention. Contents of `data/sources/visage/`:

```
Sources/
  VisageApp/       SwiftUI + AppKit: the face's window (2 modes), menu bar, settings, "Connect my AI"
  AudioSource/     process discovery, Core Audio tap, ring buffer, delayed playback
  VoiceAnalysis/   frames, energy, F0, LPC and formants, fricatives, closures, normalisation; the learnt lips
  FaceAnimation/   mapping to ARKit, anticipation, springs, prosody, states, gaze
  HoloRenderer/    the portraits and the point head, the hologram's layers and shaders, halo, parallax
  Shared/          host clock, the brand's geometry, what Visage shares with Claude Code's voice
  SpokenReply/     Claude Code's voice: the 🔊 line, the hooks' input, the choice of a voice
  VisageVoice/     visage-voice, Claude Code's voice (Contents/Helpers), and its embedded Info.plist
Resources/
  Faces/           the portraits (one folder each, a bust's poses and gestures in its bust/) and faces.json,
                   made by tools/portraits
  Mouth/           the network that reads the lips from the voice, made by tools/mouth (§ 6.3)
  en.lproj/, fr.lproj/
Tests/             one folder per module, and TestRunner.swift, the tests' entry point
claude-code/       Claude Code's plugin: its hooks and bin/visage-hook (§ 4.4)
tools/portraits/   the portraits' chain (§ 8.1)
tools/mouth/       the learnt lips' chain (§ 6.3)
tools/doc-images.sh  the pictures of data/doc/VISAGE.md, made with --snapshot and --render
brand/             the brand kit (kit/) and the files it writes: logos, animations, icon
pilot/             the pilot (lot 0)
docs/              this specification, the charter, the pilot's report
Info.plist
build.sh           builds Visage.app (modules, app, resources, icon, signature); --universal, --tests, --install
check.sh           the gate
```

- **Dependencies: no third-party package.** Only Apple's frameworks: SwiftUI, AppKit, CoreAudio,
  AudioToolbox, AVFAudio, Accelerate, Metal, QuartzCore; Vision and AVFoundation for the camera option;
  AVFoundation's speech synthesizer and NaturalLanguage for Claude Code's voice; Core ML for V2 only. The atomic counters come from the standard library's `Synchronization` module.
- **Threads**: the `IOProc` on the real-time thread (no allocation, no lock), the analysis on a dedicated
  thread, the rendering on the display link. They exchange through lock-free ring buffers.
- **Building**: `build.sh` compiles the modules and the app, then assembles the `.app` with `Info.plist`
  (including `NSAudioCaptureUsageDescription` and, for the options, `NSMicrophoneUsageDescription` and
  `NSCameraUsageDescription`), the translations and the icon. The shaders travel in the code, as strings
  compiled at launch: no resource bundle to sign.
- **The screens are checked without a screen**: `Visage --snapshot <folder>` renders each screen, in each
  state that matters, to PNG, offscreen (an offscreen window, not `ImageRenderer`, which draws AppKit
  controls as placeholders). Neither a display nor the screen recording permission is needed.
- **No SwiftUI macros that need Xcode**: `@State` and `#Preview` are, in this SDK, macros whose plugin
  ships with Xcode only; building with the Command Line Tools fails (pilot, § 2.5). The model is
  `@Observable` (the Observation macro compiles) and held by reference.
- **Signing in development**: `build.sh` signs ad hoc, under a fixed identifier. Visage, rebuilt several
  times on 2026-11-26, kept its audio permission; the pilot lost it once, with no established cause (pilot,
  § 4). If needed, `VISAGE_SIGN_IDENTITY` lets `build.sh` sign with a local self-signed certificate (free,
  Keychain Access).
- **Network**: none. An App Sandbox without network entitlement, if the sandbox works with the taps (not
  tried yet).

## 11. Quality

### 11.1 The gate (before every commit)

`sh check.sh`: building the app, the tests, then `swift format lint --strict`; `--fix` formats the sources
first. The tests are written with Swift Testing, which ships with the Command Line Tools (XCTest does not):
`build.sh --tests` compiles the modules with `-enable-testing` and links the tests into an executable whose
entry point is `Tests/TestRunner.swift`. The gate reads the count ("Test run with N tests passed"), not
only the exit code. Nothing to install.

**No CI**: `macos-utils` has none. A GitHub workflow (macOS runner, free for a public repository) could run
the same gate.

### 11.2 The tests

- **Analysis**: on synthetic signals (vowels synthesised with known formants, fricative noises, silences
  and bursts). F1, F2, F0 and the detection of closures are checked.
- **Animation**: mapping and springs, deterministically, with a fixed seed; a bust's director: the pose at rest
  kept through phrases and silences, another for a minute once an hour, between two phrases, then the rest again
  (over two and a half hours of conversation, at rest more than 95 % of the time), gestures in silence played to
  their end under the voice, 15 to 30 s apart, a pose without gestures holding still, the same scenes for the same
  seed.
- **Portraits**: each portrait of `Resources/Faces` loads, with its 35 expressions and its key mouths'
  coordinates, its matte, its 35 flows and its mouth's inside, under 8 MB; the lips pick the nearest key
  mouths (the rest at rest, one key on it, two halfway), the jaw going down as they mix; every frame's weights
  add up to one; the face turns towards the viewer with the 3D head's signs; the lids; the portrait fills the
  window's height; a bust's pose fills its own; every bust, as shipped: its poses framed whole, each with a gesture
  that comes back on its still; Nova's gesture movie decoded onto the GPU, its picture over its matte.
- **Gestures**: there and back, the movie's frame and the frame one way it shows; the gesture rising over the
  still and fading back into it; a gesture's index and flows, one per frame; a bust's poses fading one into the
  next without the person turning half transparent.
- **The learnt lips**: the app's network gives the training code's mouths on a probe sound, whatever the
  sample rate, and alike for a louder voice once its level is known (§ 6.3).
- **Ring buffer**: concurrently, producer against consumer.
- **File mode**: Visage reads an audio file instead of an app. It serves tuning without an AI, demos, and
  **offline video rendering** (`.mov` through AVAssetWriter), to compare two versions frame by frame. It
  also makes the pictures of the documentation (`tools/doc-images.sh`).
- **Reference recordings**: 5 excerpts of Claude's voice in French and 2 of ChatGPT's, annotated by hand
  (the instants of "b", "p" and "m"). They stay **out of the repository**, which is public.

### 11.3 Acceptance criteria: "you believe it"

1. **Sync**: the mouth leads the sound by 0 to 60 ms and is never more than 20 ms late. Measured by filming
   the screen in slow motion (240 frames a second) with a phone.
2. **Closures**: the lips close on at least 90 % of the "b", "p" and "m" of the reference excerpts.
3. **Never frozen**: no interval of more than one second without the face moving, waiting included; and
   over two minutes of filmed rest, no repetition can be spotted.
4. **Blind test**: out of 10 excerpts, "you believe it" on at least 8.
5. **Budgets** (an Apple silicon MacBook): capture and analysis under 10 % of a core, a frame under 4 ms of
   GPU, under 250 MB of memory, no audio crackle in an hour.
6. **Safety**: Visage quit or crashed, the AI's sound comes back in under a second.

## 12. Risks, lifted by the pilot or by the lot concerned

| # | Risk | Answer |
|---|---|---|
| R1 | **Echo**: played back 150 ms later, the sound may fool the AI app's echo cancellation, which would hear itself and stop. Since 2026-11-28 the sound passes through while the app listens (§ 5): the question no longer arises in a voice mode. | With headphones, no problem. On speakers, measure, then lower D or advise headphones. Does not arise with "Read aloud" (pilot, § 4). **Lifted for Claude on 2026-11-26**: in hands-free voice mode, on speakers, with the 150 ms delay, Claude does not hear itself. ChatGPT remains. |
| R2 | **Audio processes**: find the one playing the voice (Claude Desktop is an Electron app) and follow it when the app restarts. | macOS 26 taps an app by its bundle ID and finds it again when it restarts (pilot, tests 4 and 5); otherwise, filter by prefix and responsible PID. |
| R3 | **Safe muting**: the AI's sound must come back if Visage stops. | Criterion 6, blocking. Private tap; measured at the microphone by the pilot (tests 2 and 3). |
| R4 | **Analysis without a model** not good enough in French. | V2 in Core ML (§ 6.2). |
| R5 | **Voice mode in beta** at Claude (French too): the voice may change. | Visage follows only the sound: automatic normalisation learns the voice again. |
| R6 | **The faces' realism**: MakeHuman's heads stayed game characters. | Lifted on 2026-11-28: portraits animated from a still (§ 8.1). Judged on the blind test. |
| R7 | **The faces' weight**: every clone of `macos-utils` carries them. | About 5.5 MB a portrait, under 8 MB checked by a test; rebuilt only when needed (the key mouths, 2026-11-29: 114 MB for the twenty). In memory, about 155 MB of GPU per portrait: two at once pass criterion 5's 250 MB; compressed textures (ASTC) if it matters. |

## 13. Lots

| Lot | Content | Output |
|---|---|---|
| **0 — Pilot** (blocking) | Tap on Claude Desktop, muting and delayed playback; measuring R1, R2 and R3; a rough 2D mouth (the jaw follows the energy) to judge the sync. | A written go or no-go, the identifiers recorded. |
| **1 — Base** | `data/sources/visage/` in `macos-utils`: modules, `build.sh`, gate, `.gitignore`; `CONTRIBUTING.md` adapted; "Connect my AI" screen, menu bar, automatic reconnection. | The app connects and reconnects on its own. |
| **2 — Analysis** | § 6.1, file mode, tests on synthetic signals. | The analysis curves are right on the excerpts. |
| **3 — Rendering** | glTF loader, morphing, the hologram's eight layers, the window modes, sync to the display. | A hologram head at 60 frames a second. |
| **4 — Animation** | All of § 7. | Criteria 1 to 3. |
| **5 — Faces** | Blender chain, 10 presets, 10 `.glb`, choice grid, live change; then (2026-11-28) the portraits. | The faces, tests green, R6 judged. |
| **6 — Finish** | Camera (gaze and parallax), complete settings, translation; robustness (sleep, change of audio output, AI app relaunched). | The six criteria of § 11.3 passed. |
| **7 — Release** | `data/doc/VISAGE.md` in English, with pictures made by the file mode; a row in the README table of `macos-utils`, and its requirements. | The gift is online. |
| Option | Phonemes in Core ML (V2); a phone as a remote screen (hologram pyramid); other apps. | — |

**Progress on 2026-11-27**:

- **Lot 0** done: the five measurements, with Claude Desktop; verdict go (pilot, § 5).
- **Lot 1** done: the app builds without Xcode, connects, reconnects (SwiftPM set aside, § 10.2).
- **Lot 2** done: the analysis, measured on three French voices (§ 6.1).
- **Lot 3** done: Metal, the hologram's layers, offline video rendering (`Visage --render`), the face live in
  its window.
- **Lot 4** done: mouth, prosody, rest (§ 7); never still for more than a second (criterion 3, tested).
- **Lot 5** done: Blender chain (Blender 5.3, MPFB 2.0.18, MakeHuman's CC0 packs), the 10 faces, choosing
  the face in the menu and the settings, sheet of the faces (`Visage --snapshot`) and silent videos
  (`--face <id> --mute`), depth pre-pass, tidied hair, thumbnail grid and fade on changing faces, realism
  gauge (§ 8.3); then the faces reworked: eyes, hair, teeth, features, soft brows and lashes, a relaxed face
  at rest; then dressed from the community's packs (skins, irises, hair). The blind test (R6) remains.
- **Lot 6** done but for the measurements of § 11.3: windows in front, two modes, welcome and settings in
  the charter with the animated logo and the preview, face size, back to the state left, false permission
  alert fixed; robustness (restart after sleep or when the capture freezes, a helper born after
  connecting), the hologram's layers and colour, the camera (gaze and parallax) and the conversation: the
  face listens while the AI app has its microphone open, thinks after a sentence or a dictation, and, with
  the microphone option, nods at the pauses. Claude Desktop's voice mode, tried on speakers: no echo (R1
  lifted for Claude).
- **Lot 7** under way: `data/doc/VISAGE.md` and the README, the release archive (`data/sources/release.sh visage`).
- **Claude Code** (2026-11-27): its plugin, its voice and its card (§ 4.4).
- **Siri** (2026-11-27): its card, shown from the settings, its voice passed through (§ 4.5).
- **Portraits** (2026-11-28): the MakeHuman heads replaced by two portraits animated from a still, Nova and
  Iris (§ 8.1).

## 14. Out of scope

- **iPhone and iPad on their own**: no app can capture and mute another's sound. Windows and Linux neither.
- **The browser mode** (Q5).
- **A voice or an AI of our own**: the official voice mode is not replaced. Claude Code, which has none,
  speaks with the Mac's own (§ 4.4).
- **Reading the conversation's text, any network connection**: Visage reads no text; Claude Code's voice
  reads only the sentence its hook hands it (§ 4.4).
- **A notarized DMG**: the download is an ad hoc signed, reproducible archive; notarizing would take a paid
  Apple Developer account. The source stays the reference.

## Sources

- [Claude — Use voice mode](https://support.claude.com/en/articles/11101966-use-voice-mode): plans,
  platforms (Desktop, web, mobile), beta, languages, limits.
- [MacRumors — Claude's voice mode moves to Opus and Sonnet](https://www.macrumors.com/2026/07/24/claude-voice-mode-opus-sonnet-model-support/)
- [OpenAI — ChatGPT for desktop, release notes](https://help.openai.com/en/articles/9703738-desktop-app-release-notes)
- [Neowin — ChatGPT Voice on the desktop apps](https://www.neowin.net/news/chatgpt-voice-experience-gets-a-massive-upgrade-on-desktop/)
- [LivePortrait](https://github.com/KwaiVGI/LivePortrait): portrait animation, MIT; its weights on
  [Hugging Face](https://huggingface.co/KlingTeam/LivePortrait).
- [Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN): image enlargement, BSD-3.
- [The GRID audiovisual sentence corpus](https://zenodo.org/records/3625687): Martin Cooke, Jon Barker,
  Stuart Cunningham and Xu Shao (2006), CC BY 4.0; the learnt lips' teacher (§ 6.3).
- [MakeHuman — licence](https://static.makehumancommunity.org/about/license.html): CC0 assets, MPFB's code
  under GPL (the faces until 2026-11-28).
- [MPFB 2.0.16 — release notes](https://static.makehumancommunity.org/mpfb/releases/release_2016.html):
  the ARKit shapes of the faceunits01 pack.
- [MPFB on Blender's extensions platform](https://extensions.blender.org/add-ons/mpfb/)
- [CG Channel — MetaHuman usable in Unity or Godot (2025)](https://www.cgchannel.com/2025/06/you-can-now-sell-metahumans-or-use-them-in-unity-or-godot/)
- [Unreal Engine — EULA change log](https://www.unrealengine.com/eula-change-log/unreal)
- [Microsoft Rocketbox](https://github.com/microsoft/Microsoft-Rocketbox): MIT licence, ARKit shapes,
  repository archived.
