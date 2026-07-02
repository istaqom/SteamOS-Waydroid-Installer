#!/bin/bash

# Restore Desktop Mode after Waydroid install on SteamOS 3.8.
# Use from Konsole or a TTY if Desktop Mode loops back to Game Mode.

echo Fixing libdisplay-info for Desktop Mode on SteamOS 3.8.

sudo steamos-readonly disable

echo Trying soft fix - reinstall libdisplay-info while keeping cage.
sudo pacman -S --noconfirm libdisplay-info --overwrite '*'
sudo ldconfig

if readlink /usr/lib/libdisplay-info.so 2> /dev/null | grep -q 'libdisplay-info.so.3'
then
	echo Soft fix succeeded. libdisplay-info.so points to .so.3
	sudo steamos-readonly enable
	echo Try switching to Desktop Mode now.
	exit 0
fi

echo Soft fix did not restore symlinks. Trying hard fix - remove cage and wlroots0.18.
sudo pacman -R --noconfirm cage wlroots0.18
sudo pacman -S --noconfirm libdisplay-info
sudo ldconfig

if readlink /usr/lib/libdisplay-info.so 2> /dev/null | grep -q 'libdisplay-info.so.3'
then
	echo Hard fix succeeded. Desktop Mode should work again.
	echo Waydroid Game Mode launcher will not work until you re-run the installer.
else
	echo Fix may have failed. Check: ls -la /usr/lib/libdisplay-info*
fi

sudo steamos-readonly enable
echo Done.
