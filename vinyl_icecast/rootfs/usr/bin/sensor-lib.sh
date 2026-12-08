# Home Assistant sensors for Vinyl Icecast:
#   binary_sensor.vinyl_playing            on while there is sound on the input
#   binary_sensor.vinyl_icecast_streaming  on while the add-on sends the stream
#
# With an MQTT broker (e.g. the Mosquitto add-on) they are created through MQTT
# discovery, as a "Vinyl Icecast" device of the MQTT integration. Without one,
# their states are set directly through the Home Assistant API.
#
# Needs bashio. Call sensor_start once, then sensor_set <sensor> on|off;
# sensor_stop on exit.

SENSORS=(playing streaming)
declare -A SENSOR_NAME=([playing]="Playing" [streaming]="Streaming")
declare -A SENSOR_ENTITY=([playing]="binary_sensor.vinyl_playing" [streaming]="binary_sensor.vinyl_icecast_streaming")
declare -A SENSOR_ICON=([playing]="mdi:record-player" [streaming]="mdi:radio-tower")
declare -A SENSOR_STATE=()
declare -A MQTT_CONFIG=()
SENSOR_MODE=""          # mqtt, api, or empty when Home Assistant can't be reached
SENSOR_KEEPALIVE_PID=""
MQTT_ARGS=()

mqtt_pub() {
    timeout 10 mosquitto_pub "${MQTT_ARGS[@]}" -r -q 1 -t "$1" -m "$2"
}

api_set() {  # sensor state
    jq -cn --arg state "$2" --arg name "Vinyl Icecast ${SENSOR_NAME[$1]}" --arg icon "${SENSOR_ICON[$1]}" \
        '{state: $state, attributes: {friendly_name: $name, icon: $icon}}' |
        curl -fsS -m 10 -o /dev/null -X POST \
            -H "Authorization: Bearer ${SUPERVISOR_TOKEN}" \
            -H "Content-Type: application/json" \
            --data-binary @- "http://supervisor/core/api/states/${SENSOR_ENTITY[$1]}"
}

# Send a sensor's state (on or off) to Home Assistant. The MQTT discovery
# config is sent along each time, so the sensors appear even if the broker
# started late.
sensor_publish() {
    case "$SENSOR_MODE" in
        mqtt)
            mqtt_pub "homeassistant/binary_sensor/vinyl_icecast/$1/config" "${MQTT_CONFIG[$1]}" &&
                mqtt_pub vinyl_icecast/status online &&
                mqtt_pub "vinyl_icecast/$1" "${2^^}"
            ;;
        api) api_set "$1" "$2" ;;
    esac
}

# Record a sensor's new state (on or off) and send it.
sensor_set() {
    if [ "$2" = "${SENSOR_STATE[$1]:-}" ]; then return 0; fi
    SENSOR_STATE[$1]=$2
    echo "$2" > "/tmp/sensor-$1"
    sensor_publish "$1" "$2" || bashio::log.warning "Could not update ${SENSOR_ENTITY[$1]}"
}

# Re-send the current states every minute, so the sensors come back after
# Home Assistant or the MQTT broker restarts.
sensor_keepalive() {
    local sensor
    while sleep 60; do
        for sensor in "${SENSORS[@]}"; do
            if [ -f "/tmp/sensor-${sensor}" ]; then
                sensor_publish "$sensor" "$(cat "/tmp/sensor-${sensor}")" >/dev/null 2>&1
            fi
        done
    done
}

sensor_start() {
    local sensor user version
    for sensor in "${SENSORS[@]}"; do rm -f "/tmp/sensor-${sensor}"; done
    if bashio::services.available mqtt; then
        user=$(bashio::services mqtt username)
        MQTT_ARGS=(-h "$(bashio::services mqtt host)" -p "$(bashio::services mqtt port)")
        if [ -n "$user" ]; then
            MQTT_ARGS+=(-u "$user" -P "$(bashio::services mqtt password)")
        fi
        version=$(bashio::addon.version)
        # expire_after: unavailable if the add-on dies without saying goodbye.
        for sensor in "${SENSORS[@]}"; do
            MQTT_CONFIG[$sensor]=$(jq -cn --arg id "$sensor" --arg name "${SENSOR_NAME[$sensor]}" \
                --arg icon "${SENSOR_ICON[$sensor]}" --arg entity "${SENSOR_ENTITY[$sensor]}" \
                --arg version "$version" '{
                name: $name,
                unique_id: "vinyl_icecast_\($id)",
                default_entity_id: $entity,
                icon: $icon,
                state_topic: "vinyl_icecast/\($id)",
                availability_topic: "vinyl_icecast/status",
                expire_after: 180,
                device: {identifiers: ["vinyl_icecast"], name: "Vinyl Icecast", sw_version: $version}
            }')
        done
        SENSOR_MODE=mqtt
        log "Sensors via MQTT"
    elif [ -n "${SUPERVISOR_TOKEN:-}" ]; then
        SENSOR_MODE=api
        log "Sensors via the Home Assistant API (no MQTT broker found)"
    else
        return 0
    fi
    sensor_keepalive &
    SENSOR_KEEPALIVE_PID=$!
}

sensor_stop() {
    local sensor
    if [ -n "$SENSOR_KEEPALIVE_PID" ]; then
        kill "$SENSOR_KEEPALIVE_PID" 2>/dev/null || true
    fi
    case "$SENSOR_MODE" in
        mqtt) mqtt_pub vinyl_icecast/status offline ;;
        api) for sensor in "${SENSORS[@]}"; do api_set "$sensor" unavailable; done ;;
    esac >/dev/null 2>&1 || true
}
