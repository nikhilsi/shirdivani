# Trial: can the iPhone time a family member's reading? (Dec 6, 2026, #694 part 1)

The plan for family voices: someone records a chapter on the phone (or picks a recording), and the phone times each sentence and word, so the voice plays with the highlight like the six catalog voices. The timing would use Apple's on-device recognizer (SpeechAnalyzer with SpeechTranscriber, iOS 26 and later), the same one the Mac pipeline uses in `scripts/tools/transcribe.swift`, then the pipeline's own rules: `scripts/time_readings.py` for sentence starts and ends, `scripts/word_timings.py` for word starts. A later step would port those rules to Swift.

The question: on Nikhil's iPhone 15 Pro, does SpeechTranscriber give a word-timed transcript of a whole chapter good enough that the pipeline's rules light about as many sentences, as accurately, as the Mac's transcript does? How long does it take, and what does the phone need (permission, a model download)?

Ground truth: Avani Pandya's chapter XI copy (`data/raw/copies/avani/11.m4a`: 784.9 s, AAC mono at 44.1 kHz, sha1 57b7ba0592e289ec064979a728f0727733ed28d8), its Mac transcript (`data/raw/transcripts-copies/avani/11.txt`) and its committed timings (`data/timings/avani/11.json`: 102 units, all lit; 94 of 95 lit sentences with word times).

## What's here

- `app/`: a throwaway iPhone app, not part of ShirdiVani. Bundle ID `com.nikhilsi.ShirdiVani.trial`, shown as SV Trial, iOS 26 and later, ShirdiVani's team (F66D7QPY4N), automatic signing. The build copies the chapter in from `data/raw`, which isn't in git. On launch the app transcribes it with SpeechAnalyzer and SpeechTranscriber, en-US, on the device, with word times, option for option as `transcribe.swift` does. It installs the speech model through AssetInventory first if it's missing. It writes two files to its Documents folder:
  - `11.txt`: the transcript, in `transcribe.swift`'s format.
  - `11-run.json`: whether the model had to download, how long that took, the download's progress counts and the free space before and after (the API gives no size); the transcription's wall time and the audio's length; the speech recognition permission before and after; the device and its iOS version. It appears only when the run ends.

  The screen shows one status line: "Checking the speech model…", "Downloading the speech model… N%", "Transcribing… heard to m:ss of 13:04", then "Done in N s". The app keeps the screen awake while it runs and plays no sound.
- `compare.py`: times the chapter from a transcript with the pipeline's own functions (`time_readings.time_chapter`, then `word_timings.time_chapter`, pointed at a temporary folder, so nothing in `data/` changes) and compares the result with the committed timings: lit units on each side, units lit on one side only, start differences for units lit on both, the share of lit sentences with word times, word start differences, and the share of the Mac transcript's words found in order in this one. Run it with `python3 -I`.
- `results/`: numbers only. The transcripts stay in `data/raw/trials/family-voice/`, which isn't in git.

Two differences from the Mac's path, both on purpose:
- The app reads the m4a as it is, as it would read a recording made on the phone. The Mac pipeline first converts each copy to 16 kHz mono WAV with ffmpeg. The "Mac, the m4a read directly" row below shows what that difference does on its own.
- If the model download fails, the app reserves the locale (`AssetInventory.reserve`) and tries once more, in case iOS wants that. `transcribe.swift` doesn't. The run JSON records it (`asset_reserved`, `asset_retry_error`).

## Results so far

| Transcript | Lit units (of 102) | Lit on one side only | Start difference, median / 90th percentile | Starts within 0.5 s / 1 s | Lit sentences with word times | Word start difference, median / 90th percentile | Mac words found in order | Transcription time, 784.9 s of audio |
|---|---|---|---|---|---|---|---|---|
| Mac, 16 kHz WAV (the pipeline: the control) | 102 | none | 0 / 0 s | 100% / 100% | 94 of 95 | 0 / 0 s | 100% | 8.6 s |
| Mac, the m4a read directly | 101 | 11.52, the heading "Haji Sidik Falke", dark | 0 / 0.06 s | 99.0% / 100% | 94 of 95 | 0 / 0.06 s | 97.4% | 14.1 s |
| iOS 27.2 Simulator | no transcript (below) | | | | | | | |
| iPhone 15 Pro, iOS 27.2.1 | to come | | | | | | | |

- The control (`results/mac-control.json`): `compare.py` on the Mac transcript reproduces the committed timings exactly. Transcribing the WAV again gave a transcript identical byte for byte to the committed one. The Mac recognizer is deterministic, so a difference on the phone comes from the phone.
- Mac, the m4a read directly (`results/mac-m4a.json`): the same recognizer heard 97.4% of the Mac transcript's words in order. One heading went dark. The largest start difference was 0.96 s. Both Mac times are `/usr/bin/time` of the tool, model check included.
- The Simulator (`results/simulator-ios27.2-run.json`) has no SpeechTranscriber. `SpeechTranscriber.isAvailable` is false, the en-US asset's status is "unsupported", the install request fails ("Some modules are configured with an unsupported configuration", also after reserving the locale), and the analyzer then refuses the file ("Audio format is not supported"). An iOS 26.3 Simulator gave the same (`isAvailable` false; its install request said the app "is not subscribed to transcription.en"). The Mac's recognizer reads the same m4a, so the format message comes from the missing model, not from the file. Only a real iPhone can answer the question.

## Speech recognition permission

The Simulator can't settle it, since nothing ran there. What's known:
- `transcribe.swift` runs on the Mac as a bare command-line tool, with no Info.plist and no permission. On macOS, SpeechAnalyzer needs none.
- GitaVani's iPhone trial (Nov 9, `docs/chant-coach-spec.md` section 15) downloaded hi-IN on an iPhone 15 Pro "with no prompt". Whether that test app had the usage key isn't recorded (GitaVani's own app has it).
- The trial app never asks for permission itself. It records `SFSpeechRecognizer.authorizationStatus()` before and after the run.

The app carries `NSSpeechRecognitionUsageDescription` ("Trial: transcribes a bundled recording on this iPhone.") so the phone run can't crash on a missing key. The phone run gives the answer. A "would like to access Speech Recognition" prompt, or `speech_authorization_after` of `authorized`, means SpeechAnalyzer asks for permission. No prompt, `notDetermined` after and a full transcript mean it needs none.

## The iPhone run

The phone unlocked, on Wi-Fi (the en-US model may download), with SV Trial kept in front until it says "Done in N s". If a permission prompt appears, tap Allow and note it. The app was built on Dec 6 into `/private/tmp/sv-trial-694-dd` but not installed. Commands from the repo root, in one shell:

Set up:

```sh
T=scripts/trials/2026-12-06-family-voice
PHONE=00008130-001A6502269A001C
BID=com.nikhilsi.ShirdiVani.trial
APP=/private/tmp/sv-trial-694-dd/Build/Products/Release-iphoneos/FamilyVoiceTrial.app
OUT=data/raw/trials/family-voice/iphone
```

Only if `/private/tmp` was cleared since, build again (about a minute):

```sh
xcodebuild -project $T/app/FamilyVoiceTrial.xcodeproj -scheme FamilyVoiceTrial -configuration Release \
  -destination "platform=iOS,id=$PHONE" -derivedDataPath /private/tmp/sv-trial-694-dd -allowProvisioningUpdates build
```

1. Install and launch:

```sh
xcrun devicectl device install app --device $PHONE $APP
xcrun devicectl device process launch --device $PHONE $BID
```

2. Wait for the run JSON, which appears only when the run ends. This checks every 10 s, for 20 minutes at most:

```sh
mkdir -p $OUT && rm -f $OUT/11-run.json
for i in $(seq 1 120); do
  xcrun devicectl device copy from --device $PHONE --domain-type appDataContainer --domain-identifier $BID \
    --source Documents/11-run.json --destination $OUT/11-run.json >/dev/null 2>&1 && [ -s $OUT/11-run.json ] && break
  sleep 10
done; cat $OUT/11-run.json
```

3. Copy the transcript back and compare:

```sh
xcrun devicectl device copy from --device $PHONE --domain-type appDataContainer --domain-identifier $BID \
  --source Documents/11.txt --destination $OUT/11.txt
python3 -I $T/compare.py $OUT/11.txt --out $T/results/iphone-compare.json
cp $OUT/11-run.json $T/results/iphone-run.json
```

4. Uninstall:

```sh
xcrun devicectl device uninstall app --device $PHONE $BID
```

Optional, before step 4: a second run with the model already on the phone gives the time without the download. Set `OUT=data/raw/trials/family-voice/iphone-warm`, launch again (the second line of step 1), then steps 2 and 3 with `iphone-warm-compare.json` and `iphone-warm-run.json` as the result names.

## Result on Nikhil's iPhone (Dec 6, 2026, 11:15 AM PT)

iPhone 15 Pro, iOS 27.2.1. The trial app transcribed chapter XI (784.9 s of audio, Avani Pandya's m4a copy) in 10.9 s with SpeechTranscriber, on the device.

- No speech recognition permission: the state was notDetermined before and after, and no prompt showed.
- No download: the en-US model was already installed on the phone (it was "supported" before, "installed" after, in 0.07 s), with English for nine regions present.
- Timing by the pipeline's rules (compare.py): 101 of 102 units lit (11.52, a heading, dark), against 102 committed. Starts: median 0.0 s, 90th percentile 0.06 s, max 0.96 s; 99.0% within 0.5 s, 100% within 1 s. Word times on 94 of 95 lit sentences, the same as committed; word starts median 0.0 s, 90th percentile 0.06 s.
- The phone's numbers are identical to the Mac reading the same m4a (results/mac-m4a.json). The only gap from the committed timings comes from reading the m4a instead of the pipeline's 16 kHz WAV.
- The trial app was uninstalled afterwards.

What this settles: Apple's recognizer on the phone times a chapter as well as the Mac pipeline does, in seconds, with no permission and no download. Still to learn in the build: a recording made through the phone's microphone in a room, and a reader other than a podcast's.
