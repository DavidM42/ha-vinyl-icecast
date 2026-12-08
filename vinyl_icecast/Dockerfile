FROM ghcr.io/home-assistant/base:3.24

RUN apk add --no-cache ffmpeg icecast alsa-plugins-pulse su-exec mosquitto-clients \
    && (id icecast >/dev/null 2>&1 || adduser -S -D -H icecast)

COPY rootfs /
RUN chmod a+x /usr/bin/run.sh

CMD ["/usr/bin/run.sh"]
