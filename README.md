# Vinyl Icecast add-on for Home Assistant

Streams a sound card input (for example a turntable) to Icecast, only while a record is playing, and adds Home Assistant sensors for whether a record is playing and whether the stream is on.

## Install

1. In Home Assistant: Settings → Add-ons → Add-on Store → ⋮ → Repositories.
2. Add the URL of this repository and close the dialog.
3. Install **Vinyl Icecast**, then read its Documentation tab.

## Updating

Raise `version` in `vinyl_icecast/config.yaml` with every change, otherwise Home Assistant won't offer the update.
