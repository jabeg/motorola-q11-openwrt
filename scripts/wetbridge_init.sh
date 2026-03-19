#!/bin/sh /etc/rc.common
START=98
STOP=10

start() {
    [ -f /etc/wetbridge.conf ] || return 0
    . /etc/wetbridge.conf
    [ -z "$SSID" ] && return 0
    logger -t wetbridge "Restoring WET bridge to $SSID on boot"
    /usr/sbin/wet_bridge.sh start "$SSID" "$PASS" "${ENC:-psk2+aes}" &
}

stop() {
    /usr/sbin/wet_bridge.sh stop
}

