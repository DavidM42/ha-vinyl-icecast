#!/usr/bin/with-contenv bashio
# Vinyl Icecast: capture a sound card input with ffmpeg and serve it via Icecast.
set -u

NAME=$(bashio::config 'stream_name')
MOUNT=$(bashio::config 'mount')
CODEC=$(bashio::config 'codec')
BITRATE=$(bashio::config 'bitrate')
BACKEND=$(bashio::config 'input_backend')
DEVICE=$(bashio::config 'input_device')
SRC_PW=$(bashio::config 'source_password')
ADMIN_PW=$(bashio::config 'admin_password')
REMOTE=""
if bashio::config.has_value 'remote_target'; then
    REMOTE=$(bashio::config 'remote_target')
fi

if [ "$CODEC" = "opus" ]; then
    EXT="ogg"
    ENC=(-ar 48000 -c:a libopus -b:a "${BITRATE}k" -content_type application/ogg -f ogg)
else
    EXT="mp3"
    ENC=(-ar 44100 -c:a libmp3lame -b:a "${BITRATE}k" -content_type audio/mpeg -f mp3)
fi

if [ -n "$REMOTE" ]; then
    TARGET="$REMOTE"
else
    TARGET="icecast://source:${SRC_PW}@127.0.0.1:8000/${MOUNT}.${EXT}"
fi

ONLY_PLAYING=$(bashio::config 'stream_only_when_playing')
SIL_DB=$(bashio::config 'silence_threshold_db')
SIL_SEC=$(bashio::config 'silence_seconds')
OUT_OPTS=(-ice_name "$NAME")
IN_OPTS=()
source /usr/bin/stream-lib.sh

stream() {
    if [ "$ONLY_PLAYING" = "true" ]; then
        gated_stream
    else
        log "Streaming continuously"
        encoder_loop
    fi
}

if [ -n "$REMOTE" ]; then
    log "Remote target set, not starting the local Icecast server"
    stream
    exit 0
fi

# Locate Icecast's web files (paths differ between package versions).
WEBROOT=$(dirname "$(find /usr/share -name status.xsl -path '*icecast*' | grep -v /admin/ | head -n1)")
ADMINROOT=$(dirname "$(find /usr/share -name listclients.xsl -path '*icecast*' | head -n1)")
mkdir -p /tmp/icecast-log
chown icecast /tmp/icecast-log

cat > /tmp/icecast.xml <<XML
<icecast>
  <location>Home</location>
  <admin>admin@localhost</admin>
  <hostname>localhost</hostname>
  <limits>
    <clients>100</clients>
    <sources>4</sources>
    <burst-size>65535</burst-size>
  </limits>
  <authentication>
    <source-password>${SRC_PW}</source-password>
    <relay-password>${ADMIN_PW}</relay-password>
    <admin-user>admin</admin-user>
    <admin-password>${ADMIN_PW}</admin-password>
  </authentication>
  <listen-socket>
    <port>8000</port>
  </listen-socket>
  <fileserve>1</fileserve>
  <paths>
    <logdir>/tmp/icecast-log</logdir>
    <webroot>${WEBROOT}</webroot>
    <adminroot>${ADMINROOT}</adminroot>
    <alias source="/" destination="/status.xsl"/>
  </paths>
  <logging>
    <accesslog>access.log</accesslog>
    <errorlog>error.log</errorlog>
    <loglevel>2</loglevel>
  </logging>
  <security>
    <chroot>0</chroot>
  </security>
</icecast>
XML
chown icecast /tmp/icecast.xml
chmod 600 /tmp/icecast.xml

bashio::log.info "Starting Icecast on port 8000, stream: /${MOUNT}.${EXT}"
su-exec icecast icecast -c /tmp/icecast.xml &
ICE_PID=$!
sleep 2

stream &

# If Icecast exits, stop the add-on so the problem is visible in the log.
wait "$ICE_PID"
bashio::log.error "Icecast exited, see /tmp/icecast-log/error.log"
exit 1
