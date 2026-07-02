#!/bin/bash

# define functions here
mount_waydroid_var () {
	# this will initialize and configure custom /var/lib/waydroid
	# first make sure /var/lib/waydroid is not mounted
	echo -e "$current_password\n" | sudo -S umount /var/lib/waydroid &> /dev/null
	echo -e "$current_password\n" | sudo -S losetup -d $(losetup | grep waydroid.img | cut -d " " -f1)  &> /dev/null
	
	# prepare the custom /var/lib/waydroid
	gunzip -k -f extras/waydroid.img.gz && \
		mkfs.ext4 -F extras/waydroid.img && \
		ROOTDEV=$(sudo losetup --find --show extras/waydroid.img) && \
		echo -e "$current_password\n" | sudo -S mount $ROOTDEV /var/lib/waydroid
}

unmount_waydroid_var () {
	# this will unmount the custom /var/lib/waydroid
	echo -e "$current_password\n" | sudo -S umount /var/lib/waydroid &> /dev/null
	echo -e "$current_password\n" | sudo -S losetup -d $(losetup | grep waydroid.img | cut -d " " -f1)  &> /dev/null
}

cleanup_exit () {
	# call this function to perform cleanup when a sanity check fails
	
	echo Something went wrong! Performing cleanup. Run the script again to install waydroid.
	
	# remove installed packages
	echo -e "$current_password\n" | sudo -S pacman -R --noconfirm libglibutil libgbinder \
		python-gbinder waydroid wlroots cage wlr-randr binder_linux-dkms fakeroot debugedit \
		dkms plymouth linux-neptune-$(uname -r | cut -d "-" -f5)-headers &> /dev/null
	
	# unmount the custom /var/lib/waydroid
	echo -e "$current_password\n" | sudo -S umount /var/lib/waydroid &> /dev/null
	echo -e "$current_password\n" | sudo -S losetup -d $(losetup | grep waydroid.img | cut -d " " -f1)  &> /dev/null

	# delete the waydroid directories
	echo -e "$current_password\n" | sudo -S rm -rf /var/lib/waydroid &> /dev/null
	
	# delete waydroid config and scripts
	echo -e "$current_password\n" | sudo -S rm /etc/sudoers.d/zzzzzzzz-waydroid /etc/modules-load.d/waydroid.conf /usr/bin/waydroid* &> /dev/null

	# delete Waydroid Toolbox and Waydroid Update symlinks
	rm ~/Desktop/Waydroid-Updater &> /dev/null
	rm ~/Desktop/Waydroid-Toolbox &> /dev/null

	# delete Android_Waydroid folder and enable the readonly
	echo -e "$current_password\n" | sudo -S rm -rf ~/Android_Waydroid &> /dev/null
	echo -e "$current_password\n" | sudo -S steamos-readonly enable &> /dev/null
	
	# re-enable Decky Loader Plugin Loader service
	if [ -f $PLUGIN_LOADER ]
	then
		echo Re-enabling the Decky Loader plugin loader service.
		echo -e "$current_password\n" | sudo -S systemctl start plugin_loader.service
	fi
	
	echo Cleanup completed. Please open an issue on the GitHub repo or leave a comment on the YT channel - 10MinuteSteamDeckGamer.
	exit
}

prepare_custom_image_location () {
# call this function when deploying a custom Android image
# custom Android images needs to be placed in /etc/waydroid-extra/images
# this will create a symlink to /etc/waydroid-extra/images
echo -e "$current_password\n" | sudo mkdir /etc/waydroid-extra &> /dev/null
echo -e "$current_password\n" | sudo -S ln -s /var/lib/waydroid/custom /etc/waydroid-extra/images &> /dev/null
}

download_image () {
	local src=$1
	local src_hash=$2
	local dest=$3
	local dest_zip="$dest.zip"
	local name=$4
	local hash

	echo Downloading $name image
	echo -e "$current_password\n" | sudo -S curl -o $dest_zip $src -L
	hash=$(sha256sum "$dest_zip" | awk '{print $1}')
	# Verify the hash
	if [[ "$hash" != "$src_hash" ]]; then
		echo sha256 hash mismatch for $name image, indicating a corrupted download. This might be due to a network error, you can try again.
		cleanup_exit
	fi

	echo Extracting Archive
	echo -e "$current_password\n" | sudo -S unzip -o $dest -d $dest
	echo -e "$current_password\n" | sudo -S rm $dest_zip
}

# merge a key=value into /var/lib/waydroid/waydroid.cfg [properties]
set_waydroid_cfg_property () {
	local key="$1"
	local val="$2"
	local cfg="/var/lib/waydroid/waydroid.cfg"

	if [ ! -f "$cfg" ]
	then
		echo "[properties]" | sudo tee "$cfg" > /dev/null
	fi

	if sudo grep -q "^${key}=" "$cfg" 2> /dev/null
	then
		echo -e "$current_password\n" | sudo -S sed -i "s|^${key}=.*|${key}=${val}|" "$cfg"
	elif sudo grep -q '^\[properties\]' "$cfg" 2> /dev/null
	then
		echo -e "$current_password\n" | sudo -S sed -i "/^\[properties\]/a ${key}=${val}" "$cfg"
	else
		printf '\n[properties]\n%s=%s\n' "$key" "$val" | sudo tee -a "$cfg" > /dev/null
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

# apply custom config for controller detection, root and fingerprint spoof
apply_android_custom_config () {

	# Props must be written to waydroid.cfg and regenerated with waydroid upgrade --offline.
	# Appending to waydroid_base.prop alone does not override userdebug/test-keys from the ROM.
	echo Applying device and anti-detection properties via waydroid.cfg.

	apply_props_file_to_waydroid_cfg extras/waydroid_base.prop
	apply_props_file_to_waydroid_cfg extras/anti_detection.prop

	if [ "$Android_Choice" == "A13_NO_GAPPS" ] || [ "$Android_Choice" == "A13_GAPPS" ] || [ "$Android_Choice" == "A13_CUSTOM" ]
	then
		apply_props_file_to_waydroid_cfg extras/android_spoof.prop

	elif [ "$Android_Choice" == "TV13_NO_GAPPS" ] || [ "$Android_Choice" == "TV13_GAPPS" ]
	then
		echo TV13.
		apply_props_file_to_waydroid_cfg extras/androidtv_spoof.prop
	fi

	echo Regenerating waydroid_base.prop from waydroid.cfg.
	echo -e "$current_password\n" | sudo -S waydroid upgrade --offline
}

# install arm translation layer from casualsnek / aleasto waydroid_script
install_android_extras () {

	# casualsnek / aleasto waydroid_script - install libndk / libhoudini and widevine
	python3 -m venv $WAYDROID_SCRIPT_DIR/venv
	$WAYDROID_SCRIPT_DIR/venv/bin/pip install -r $WAYDROID_SCRIPT_DIR/requirements.txt &> /dev/null

	echo "$ARM_Choice installation started:"
	echo -e "$current_password\n" | sudo -S $WAYDROID_SCRIPT_DIR/venv/bin/python3 $WAYDROID_SCRIPT_DIR/main.py -a13 install {$ARM_Choice,widevine}

	echo casualsnek / aleasto waydroid_script done. $ARM_Choice installed.
	echo -e "$current_password\n" | sudo -S rm -rf $WAYDROID_SCRIPT_DIR
}

# install arm translation layer from casualsnek / aleasto waydroid_script. this also includes GAPPS. use this for custom waydroid images
install_android_extras_custom () {

	# casualsnek / aleasto waydroid_script - install libndk / libhoudini, widevine and GAPPS
	python3 -m venv $WAYDROID_SCRIPT_DIR/venv
	$WAYDROID_SCRIPT_DIR/venv/bin/pip install -r $WAYDROID_SCRIPT_DIR/requirements.txt &> /dev/null

	echo "$ARM_Choice installation started:"
	echo -e "$current_password\n" | sudo -S $WAYDROID_SCRIPT_DIR/venv/bin/python3 $WAYDROID_SCRIPT_DIR/main.py -a13 install {$ARM_Choice,widevine,gapps}
	
	echo casualsnek / aleasto waydroid_script done. $ARM_Choice installed.
	echo -e "$current_password\n" | sudo -S rm -rf $WAYDROID_SCRIPT_DIR
}

check_waydroid_init () {
	# check if waydroid initialization completed without errors
	if [ $? -eq 0 ]
	then
		echo Waydroid initialization completed without errors!

	else
		echo Waydroid did not initialize correctly.
		echo This could be a hash mismatch / corrupted download.
		echo This could also be a python issue. Attach this screenshot when filing a bug report!
		echo Output of whereis python - $(whereis python)
		echo Output of which python - $(which python)
		echo Output of python version - $(python -V)

		cleanup_exit
	fi
}
