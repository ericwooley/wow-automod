#!/bin/sh

wow_classic_process_pattern='/World of [W]arcraft/_classic_era_/'

wow_classic_is_running() {
    pgrep -f "$wow_classic_process_pattern" >/dev/null 2>&1
}
