#!/bin/sh
# SPDX-FileCopyrightText: 2026 sirinsidiator
#
# SPDX-License-Identifier: Artistic-2.0

dir=$(dirname "$0")

esoluaArgs=""
timescale=""

for arg in "$@"; do
    case "$arg" in
        --verbose|-v) esoluaArgs="$esoluaArgs -d" ;;
        --speed=*) timescale="${arg#--speed=}" ;;
    esac
done

[ -z "$timescale" ] && timescale=inf
esoluaArgs="-t $timescale $esoluaArgs"

if [ -n "$ESOUI_HOME" ]; then
    esoluaArgs="$esoluaArgs -s $ESOUI_HOME"
fi

esolua $esoluaArgs -- "$dir/run.lua" "$@"
