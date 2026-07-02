#!/bin/bash

# Apply anti-detection props for games that flag Waydroid as rooted / modified.
# Cookie Run: Kingdom (com.devsisters.ck) uses AppSealing / DoveRunner.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WAYDROID_CFG="/var/lib/waydroid/waydroid.cfg"

set_waydroid_cfg_property () {
	local key="$1"
	local val="$2"

	if [ ! -f "$WAYDROID_CFG" ]
	then
		echo "[properties]" | sudo tee "$WAYDROID_CFG" > /dev/null
	fi

	if sudo grep -q "^${key}=" "$WAYDROID_CFG" 2> /dev/null
	then
		sudo sed -i "s|^${key}=.*|${key}=${val}|" "$WAYDROID_CFG"
	elif sudo grep -q '^\[properties\]' "$WAYDROID_CFG" 2> /dev/null
	then
		sudo sed -i "/^\[properties\]/a ${key}=${val}" "$WAYDROID_CFG"
	else
		printf '\n[properties]\n%s=%s\n' "$key" "$val" | sudo tee -a "$WAYDROID_CFG" > /dev/null
	fi
}

apply_props_file_to_waydroid_cfg () {
	local propfile="$1"

	while IFS= read -r line || [ -n "$line" ]
	do
		line="${line%%#*}"
		line="$(echo "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
		[ -z "$line" ] && continue

		key="$(echo "$line" | cut -d= -f1 | tr -d ' ')"
		val="$(echo "$line" | cut -d= -f2- | sed 's/^[[:space:]]*//')"
		[ -z "$key" ] && continue

		set_waydroid_cfg_property "$key" "$val"
	done < "$propfile"
}

echo Mounting Waydroid data partition.
sudo /usr/bin/waydroid-mount

if [ ! -f "$WAYDROID_CFG" ]
then
	echo "Error: $WAYDROID_CFG not found. Is Waydroid installed?"
	exit 1
fi

echo Applying anti-detection properties to waydroid.cfg.

apply_props_file_to_waydroid_cfg "$SCRIPT_DIR/waydroid_base.prop"
apply_props_file_to_waydroid_cfg "$SCRIPT_DIR/anti_detection.prop"

if grep -q blazer /var/lib/waydroid/waydroid_base.prop 2> /dev/null
then
	apply_props_file_to_waydroid_cfg "$SCRIPT_DIR/android_spoof.prop"
elif grep -q PH7M_EU_5596 /var/lib/waydroid/waydroid_base.prop 2> /dev/null
then
	apply_props_file_to_waydroid_cfg "$SCRIPT_DIR/androidtv_spoof.prop"
else
	apply_props_file_to_waydroid_cfg "$SCRIPT_DIR/android_spoof.prop"
fi

echo Regenerating waydroid_base.prop from waydroid.cfg.
sudo waydroid upgrade --offline

echo Enabling game-safe startup mode.
touch "$SCRIPT_DIR/game_safe_mode"

echo Done. Fully stop and restart Waydroid, then try Cookie Run: Kingdom again.
echo fake_wifi will be applied automatically on next launch.
echo If it still fails, the game may be checking for x86 / Waydroid at runtime.
