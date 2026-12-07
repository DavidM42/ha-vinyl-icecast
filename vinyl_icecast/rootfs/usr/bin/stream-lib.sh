# Shared streaming functions for Vinyl Icecast.
# Expects: BACKEND DEVICE TARGET SIL_DB SIL_SEC and arrays ENC, OUT_OPTS, IN_OPTS.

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

# Watch the input level locally; only stream while there is sound.
gated_stream() {
    start_encoder "Starting stream (stops after ${SIL_SEC} s below ${SIL_DB} dB)"
    while true; do
        while IFS= read -r line; do
            case "$line" in
                *silence_start*) stop_encoder ;;
                *silence_end*) start_encoder "Sound detected, starting stream" ;;
            esac
        done < <(ffmpeg -hide_banner -nostats -nostdin "${IN_OPTS[@]}" \
                    -f "$BACKEND" -i "$DEVICE" \
                    -af "silencedetect=noise=${SIL_DB}dB:d=${SIL_SEC}" -f null - 2>&1)
        log "Level monitor stopped, restarting in 5 s"
        sleep 5
    done
}
