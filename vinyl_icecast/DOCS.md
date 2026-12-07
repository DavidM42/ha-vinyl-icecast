# Vinyl Icecast

Captures a sound card input (for example a turntable through a phono preamp and USB audio interface) and serves it as an Icecast stream on port 8000.

## Setup

1. Open the **Audio** section of this add-on's Configuration tab and choose your USB interface as the **input device**.
2. Change `source_password` and `admin_password` (at least 8 characters: letters, digits, `.`, `_`, `-`).
3. Start the add-on. Listen at `http://<home-assistant-ip>:8000/vinyl.mp3` (or `.ogg` with Opus).

The Icecast status page is at `http://<home-assistant-ip>:8000/`.

## Options

| Option | Meaning |
|---|---|
| `stream_name` | Name shown in players |
| `mount` | Stream path, e.g. `vinyl` gives `/vinyl.mp3` |
| `codec` | `mp3` (plays everywhere) or `opus` (better quality per kbps) |
| `bitrate` | kbps, 64–320 |
| `input_backend` | `alsa` (default, follows the Audio tab) or `pulse` |
| `input_device` | `default`, or a PulseAudio source name when using `pulse` |
| `stream_only_when_playing` | Default `true`: only send while there is sound on the input (see below) |
| `silence_threshold_db` | Level below which the input counts as silent, default `-50` |
| `silence_seconds` | Stop sending after this long below the threshold, default `60` |
| `remote_target` | Optional. Push to an Icecast server elsewhere instead of running one here, e.g. `icecast://source:PASSWORD@my-vps.example:8000/vinyl.mp3` |

## Only streaming while a record plays

A local level monitor (no network traffic) watches the input. When sound appears the stream starts; after `silence_seconds` of silence it stops and the mount goes offline. The log shows each start and stop.

Tuning: if the stream never stops, your preamp's idle noise is above the threshold, so raise it (e.g. `-40`). If it stops during quiet passages, lower it (e.g. `-60`) or increase `silence_seconds`. Keep `silence_seconds` longer than the gaps between tracks.

## Sharing the input with Music Assistant

Both this add-on and the Music Assistant *Local Audio* add-on read the input through Home Assistant's PulseAudio, so both can capture the turntable at the same time.

## Reaching it from the internet

Forward TCP port 8000 on your router to Home Assistant. If your connection has no public IPv4 (DS-Lite/CGNAT) or limited upload, run Icecast on a small VPS and set `remote_target`: your home connection then sends only one stream.
