# Shared streaming functions for Vinyl Icecast.
# Expects: BACKEND DEVICE TARGET SIL_DB SIL_SEC PLAY_SEC and arrays ENC, OUT_OPTS,
# IN_OPTS; level_monitor also needs the on_* functions described there.

# bashio enables errexit; stopping ffmpeg on purpose returns non-zero codes,
# which must not end the add-on.
set +o errexit

log() {
    if declare -F bashio::log.info >/dev/null; then bashio::log.info "$*"; else echo "[$(date +%T)] $*"; fi
}

# Capture and send to Icecast; restart on failure until terminated.
encoder_loop() {
    local child=""
    trap 'kill "$child" 2>/dev/null || true; wait "$child" 2>/dev/null || true; exit 0' TERM
    while true; do
        ffmpeg -hide_banner -loglevel warning -nostdin "${IN_OPTS[@]}" \
            -f "$BACKEND" -i "$DEVICE" -ac 2 "${ENC[@]}" "${OUT_OPTS[@]}" "$TARGET" &
        child=$!
        wait "$child"
        log "Encoder stopped, retrying in 5 s"
        sleep 5 & child=$!
        wait "$child"
    done
}

ENC_PID=""
start_encoder() {
    [ -n "$ENC_PID" ] && return
    log "$1"
    encoder_loop &
    ENC_PID=$!
}
stop_encoder() {
    [ -z "$ENC_PID" ] && return
    log "No sound for ${SIL_SEC} s, stopping stream"
    kill "$ENC_PID" 2>/dev/null || true
    wait "$ENC_PID" 2>/dev/null || true
    ENC_PID=""
}

# Watch the input level locally (no network traffic). Three detectors on one
# capture call functions the caller defines:
#   on_sound          sound appeared (within a fraction of a second)
#   on_short_silence  PLAY_SEC below the threshold
#   on_long_silence   SIL_SEC below the threshold
# The sound detector sees 0.2 s of silence first, so sound that is already
# there at start is reported too. It is read from frame metadata, not the log,
# because ffmpeg logs a last silence_end when it exits.
level_monitor() {
    local filters="silencedetect@long=noise=${SIL_DB}dB:d=${SIL_SEC}"
    filters+=",silencedetect@short=noise=${SIL_DB}dB:d=${PLAY_SEC}"
    filters+=",ametadata=mode=delete,adelay=delays=200:all=1"
    filters+=",silencedetect@sound=noise=${SIL_DB}dB:d=0.1"
    filters+=",ametadata@sound=mode=print:key=lavfi.silence_end"
    while true; do
        while IFS= read -r line; do
            case "$line" in
                *ametadata@sound*lavfi.silence_end=*) on_sound ;;
                *silencedetect@short*silence_start*) on_short_silence ;;
                *silencedetect@long*silence_start*) on_long_silence ;;
            esac
        done < <(ffmpeg -hide_banner -nostats -nostdin "${IN_OPTS[@]}" \
                    -f "$BACKEND" -i "$DEVICE" -af "$filters" -f null - 2>&1)
        log "Level monitor stopped, restarting in 5 s"
        sleep 5
    done
}
