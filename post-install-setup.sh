#!/bin/bash
# This script is copied from the USB and runs on the first boot.

echo "--- Post-install setup START ---"
LOGFILE="/var/log/post-install-setup.log"
exec > >(tee -a ${LOGFILE}) 2>&1

# 0. Set static variables (user is 'mpf')
USERNAME="mpf"
USER_HOME="/home/${USERNAME}"
GAME_DIR="${USER_HOME}/mpfgame"
VENV_DIR="${USER_HOME}/mpf-venv-py313"

# 1. Wait for network
echo "Waiting for network..."
sleep 10 # Give network manager time to connect
while ! ping -c 1 8.8.8.8 &>/dev/null; do
    echo "Waiting for network connection..."
    sleep 5
done
echo "Network is online."

# 2. Install base dependencies (including those for PPA)
echo "Installing base packages (software-properties-common, etc.)..."
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y software-properties-common curl

# 3. Add Deadsnakes PPA for Python 3.13
echo "Adding Deadsnakes PPA..."
add-apt-repository -y ppa:deadsnakes/ppa
apt-get update

# 4. Install all other packages
echo "Installing Python 3.13, build tools, snap, etc...."
apt-get install -y \
    python3.13 python3.13-venv python3.13-dev \
    git build-essential libssl-dev libffi-dev \
    libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
    snapd xfce4-terminal \
    libsdl2-dev libsdl2-mixer-dev libsdl2-image-dev \
    libavcodec-dev libavformat-dev libswscale-dev libjpeg-dev

# 5. Set up Auto-login & Remove Password
echo "Configuring auto-login and removing password..."
passwd -d ${USERNAME}
mkdir -p /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm.conf.d/10-autologin.conf <<EOF
[Seat:*]
autologin-user=${USERNAME}
autologin-session=xfce
EOF

# 6. Disable Sleep, Screensaver, and Auto Updates
echo "Disabling power management and auto-updates..."
apt-get purge -y xfce4-screensaver || true
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
systemctl disable --now apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service
cat > /etc/apt/apt.conf.d/20auto-upgrades <<EOF
APT::Periodic::Update-Package-Lists "0";
APT::Periodic::Unattended-Upgrade "0";
EOF

# 7. Add user to dialout group
echo "Adding user ${USERNAME} to dialout group..."
usermod -aG dialout ${USERNAME}

# 8. Create Python venv and install MPF (Expert)
echo "Creating Python 3.13 venv..."
runuser -l ${USERNAME} -c "python3.13 -m venv ${VENV_DIR}"

echo "Installing MPF (expert)..."
runuser -l ${USERNAME} -c "git clone https://github.com/missionpinball/mpf ${USER_HOME}/mpf"
runuser -l ${USERNAME} -c "cd ${USER_HOME}/mpf && git checkout 0.80.x"
runuser -l ${USERNAME} -c "${VENV_DIR}/bin/pip install -e ${USER_HOME}/mpf"

# 9. Create game folder
echo "Creating ${GAME_DIR}..."
runuser -l ${USERNAME} -c "mkdir -p ${GAME_DIR}/config"
runuser -l ${USERNAME} -c "printf '#config_version=6\n' > ${GAME_DIR}/config/config.yaml"

# 10. Install MPF-GMC (Expert)
echo "Installing MPF-GMC (expert)..."
runuser -l ${USERNAME} -c "mkdir -p ${GAME_DIR}/addons"
runuser -l ${USERNAME} -c "git clone https://github.com/missionpinball/mpf-gmc ${USER_HOME}/mpf-gmc"
runuser -l ${USERNAME} -c "ln -s ${USER_HOME}/mpf-gmc/addons/mpf-gmc ${GAME_DIR}/addons/mpf-gmc"

# 11. Install Godot
echo "Installing Godot..."
snap install godot4 --classic

# 12. Create Desktop Update Scripts
echo "Creating desktop shortcuts..."
BIN_DIR="${USER_HOME}/.local/bin"
DESKTOP_DIR="${USER_HOME}/Desktop"
runuser -l ${USERNAME} -c "mkdir -p ${BIN_DIR} ${DESKTOP_DIR}"

# Script: Update MPF
cat > ${BIN_DIR}/update-mpf.sh <<EOF
#!/bin/bash
echo "Updating MPF..."
cd ${USER_HOME}/mpf
git pull
${VENV_DIR}/bin/pip install -e .
echo "--- MPF Update Complete ---"
read -p "Press Enter to close"
EOF
chmod +x ${BIN_DIR}/update-mpf.sh
chown ${USERNAME}:${USERNAME} ${BIN_DIR}/update-mpf.sh
cat > ${DESKTOP_DIR}/update-mpf.desktop <<EOF
[Desktop Entry]
Name=Update MPF
Exec=xfce4-terminal -e "${BIN_DIR}/update-mpf.sh"
Icon=utilities-terminal
Type=Application
EOF
chown ${USERNAME}:${USERNAME} ${DESKTOP_DIR}/update-mpf.desktop

# Script: Update MPF-GMC
cat > ${BIN_DIR}/update-mpf-gmc.sh <<EOF
#!/bin/bash
echo "Updating MPF-GMC..."
cd ${USER_HOME}/mpf-gmc
git pull
echo "--- MPF-GMC Update Complete ---"
read -p "Press Enter to close"
EOF
chmod +x ${BIN_DIR}/update-mpf-gmc.sh
chown ${USERNAME}:${USERNAME} ${BIN_DIR}/update-mpf-gmc.sh
cat > ${DESKTOP_DIR}/update-mpf-gmc.desktop <<EOF
[Desktop Entry]
Name=Update MPF-GMC
Exec=xfce4-terminal -e "${BIN_DIR}/update-mpf-gmc.sh"
Icon=utilities-terminal
Type=Application
EOF
chown ${USERNAME}:${USERNAME} ${DESKTOP_DIR}/update-mpf-gmc.desktop

# Script: Update Godot
cat > ${BIN_DIR}/update-godot.sh <<EOF
#!/bin/bash
echo "Updating Godot..."
snap refresh godot4
echo "--- Godot Update Complete ---"
read -p "Press Enter to close"
EOF
chmod +x ${BIN_DIR}/update-godot.sh
chown ${USERNAME}:${USERNAME} ${BIN_DIR}/update-godot.sh
cat > ${DESKTOP_DIR}/update-godot.desktop <<EOF
[Desktop Entry]
Name=Update Godot
Exec=xfce4-terminal -e "${BIN_DIR}/update-godot.sh"
Icon=utilities-terminal
Type=Application
EOF
chown ${USERNAME}:${USERNAME} ${DESKTOP_DIR}/update-godot.desktop

# 13. Set Black Background
echo "Setting black background..."
runuser -l ${USERNAME} -c "mkdir -p ${USER_HOME}/.config/autostart"
cat > ${USER_HOME}/.config/autostart/set-bg-black.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Set Black Background
Exec=bash -c 'xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitor0/workspace0/last-image -s /usr/share/backgrounds/xfce/xfce-plain.png && xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitor0/workspace0/image-style -s 3 && xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitor0/workspace0/color-style -s 0 && xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitor0/workspace0/color1 -s 0 -s 0 -s 0 -s 65535'
Hidden=false
NoDisplay=false
X-GNOME-Autostart-enabled=true
EOF
chown -R ${USERNAME}:${USERNAME} ${USER_HOME}/.config

# 14. Self-destruct
echo "Disabling setup service..."
systemctl disable --now post-install-setup.service

echo "--- Post-install setup COMPLETE. Rebooting... ---"
reboot

