#!/bin/bash
set -euo pipefail
if [[ "${FULL_PRODUCT_NAME:-}" != "DayPerk.app" || -z "${BUILT_PRODUCTS_DIR:-}" ]]; then
    exit 0
fi
product="${BUILT_PRODUCTS_DIR}/${FULL_PRODUCT_NAME}"
if [[ ! -d "$product" ]]; then
    exit 0
fi
product="$(cd "$product" && pwd -P)"
case "$product" in
    /Applications/*|"$HOME/Applications/"*) exit 0 ;;
esac
identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$product/Contents/Info.plist")"
case "$identifier" in
    com.mini.Paytick.Paytick|app.dayperk.local-preview|app.dayperk.local-pay|app.dayperk.tests.*)
        if unregister_result="$(/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -u "$product" 2>&1)"; then
            exit 0
        elif [[ "$unregister_result" == *"-10814"* ]]; then
            exit 0
        else
            printf '%s\n' "$unregister_result" >&2
            exit 1
        fi
        ;;
esac
