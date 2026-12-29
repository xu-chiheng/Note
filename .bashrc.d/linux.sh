# MIT License

# Copyright (c) 2024 徐持恒 Xu Chiheng

# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:

# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.

# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

linux_xray_uuid_generate() {
	cat '/proc/sys/kernel/random/uuid'
}


# Update package repositories
linux_update_system() {
	if check_command_existence apt; then
		apt update
	elif check_command_existence dnf; then
		dnf makecache --refresh
	elif check_command_existence pacman; then
		true
		# Do not run -Sy alone to avoid partial upgrades; linux_upgrade_system runs -Syu
		# echo "Warning: Avoid partial upgrades on Arch Linux."
		# pacman -Sy
	elif check_command_existence zypper; then
		zypper refresh
	elif check_command_existence apk; then
		apk update
	elif check_command_existence xbps-install; then
		xbps-install -S
	else
		echo "Unsupported package manager"
		return 1
	fi
}

# Upgrade installed packages
linux_upgrade_system() {
	if check_command_existence apt; then
		apt upgrade -y
	elif check_command_existence dnf; then
		dnf upgrade -y
	elif check_command_existence pacman; then
		pacman -Syu --noconfirm
	elif check_command_existence zypper; then
		zypper --non-interactive update
	elif check_command_existence apk; then
		apk upgrade
	elif check_command_existence xbps-install; then
		xbps-install -Su
	else
		echo "Unsupported package manager"
		return 1
	fi
}

# Check whether a package exists in repositories
linux_is_package_available() {
	local package="$1"
	if check_command_existence apt; then
		# apt-cache show "${package}" >/dev/null 2>&1
		LC_ALL=C apt-cache policy "${package}" 2>/dev/null | grep -qE 'Candidate: [^ (]'
	elif check_command_existence dnf; then
		dnf repoquery --available --qf '%{name}\n' "${package}" 2>/dev/null | grep -Fxq "${package}"
	elif check_command_existence pacman; then
		pacman -Si "${package}" >/dev/null 2>&1
	elif check_command_existence zypper; then
		zypper --non-interactive search --match-exact --type package "${package}" 2>/dev/null | grep -qF "${package}"
	elif check_command_existence apk; then
		apk search -qe "${package}" 2>/dev/null | grep -Fxq "${package}"
	elif check_command_existence xbps-query; then
		xbps-query -R -p pkgver "${package}" >/dev/null 2>&1
	else
		return 1
	fi
}

# Check whether a package is installed
linux_is_package_installed() {
	local package="$1"
	if check_command_existence apt; then
		dpkg-query -W -f='${db:Status-Status}' "${package}" 2>/dev/null | grep -qx installed
	elif check_command_existence dnf || check_command_existence zypper; then
		rpm -q "${package}" >/dev/null 2>&1
	elif check_command_existence pacman; then
		pacman -Q "${package}" >/dev/null 2>&1
	elif check_command_existence apk; then
		apk info -e "${package}" >/dev/null 2>&1
	elif check_command_existence xbps-install; then
		xbps-query -p pkgver "${package}" >/dev/null 2>&1
	else
		return 1
	fi
}

# Install packages
linux_install_packages() {
	if [[ $# -eq 0 ]]; then
		echo "No packages specified"
		return 1
	fi

	local packages=()
	local package

	for package in "$@"; do
		if linux_is_package_available "${package}"; then
			packages+=("${package}")
		else
			echo "Skipping unavailable package: ${package}"
		fi
	done

	if [[ ${#packages[@]} -eq 0 ]]; then
		echo "No available packages to install"
		return 0
	fi

	if check_command_existence apt; then
		apt install -y "${packages[@]}"
	elif check_command_existence dnf; then
		dnf install -y "${packages[@]}"
	elif check_command_existence pacman; then
		pacman -S --needed --noconfirm "${packages[@]}"
	elif check_command_existence zypper; then
		zypper --non-interactive install "${packages[@]}"
	elif check_command_existence apk; then
		apk add "${packages[@]}"
	elif check_command_existence xbps-install; then
		xbps-install -y "${packages[@]}"
	else
		echo "Unsupported package manager"
		return 1
	fi
}

# Uninstall packages
linux_uninstall_packages() {
	if [[ $# -eq 0 ]]; then
		echo "No packages specified"
		return 1
	fi

	local packages=()
	local package

	for package in "$@"; do
		if linux_is_package_installed "${package}"; then
			packages+=("${package}")
		else
			echo "Skipping uninstalled package: ${package}"
		fi
	done

	if [[ ${#packages[@]} -eq 0 ]]; then
		return 0
	fi

	if check_command_existence apt; then
		apt remove -y "${packages[@]}"
	elif check_command_existence dnf; then
		dnf remove -y "${packages[@]}"
	elif check_command_existence pacman; then
		pacman -Rns --noconfirm "${packages[@]}"
	elif check_command_existence zypper; then
		zypper --non-interactive remove "${packages[@]}"
	elif check_command_existence apk; then
		apk del "${packages[@]}"
	elif check_command_existence xbps-install; then
		xbps-remove -y "${packages[@]}"
	else
		echo "Unsupported package manager"
		return 1
	fi
}

# Uninstall firewall packages
linux_uninstall_firewall() {
	linux_uninstall_packages iptables firewalld ufw nftables
}

# Install basic server tools
linux_install_server_tools() {
	linux_install_packages tar socat openssl iproute2 iproute
}

linux_configure_sshd_keepalive() {
	local sshd_config="/etc/ssh/sshd_config"
	sed -Ei -e '/^\s*(ClientAliveInterval|ClientAliveCountMax)\s+.*$/d' "${sshd_config}"
	cat >>"${sshd_config}" <<EOF
ClientAliveInterval 60
ClientAliveCountMax 3
EOF
	# wait reboot
	# systemctl reload sshd
}

linux_start_and_enable_service() {
	local service="$1"

	if ! systemctl is-active --quiet "${service}"; then
		systemctl start "${service}"
	fi
	if ! systemctl is-enabled --quiet "${service}"; then
		systemctl enable "${service}"
	fi
}

linux_stop_and_disable_service() {
	local service="$1"

	if systemctl is-active --quiet "${service}"; then
		systemctl stop "${service}";
	fi
	if systemctl is-enabled --quiet "${service}"; then
		systemctl disable "${service}"
	fi
}

# Function to get the default network interface
linux_print_default_nic() {
	ip route show default | awk '{print $5}' | head -1
}

# Function to get the IPv4 address of the default network interface
linux_print_ipv4_address() {
	ip -4 addr show "$(linux_print_default_nic)" \
		| awk '/inet / {print $2}' \
		| cut -d/ -f1 \
		| head -1
}

# https://unix.stackexchange.com/questions/20784/how-can-i-resolve-a-hostname-to-an-ip-address-in-a-bash-script
# https://www.baeldung.com/linux/bash-script-resolve-hostname
linux_resolve_hostname() {
	local hostname="$1"
	getent ahosts "$hostname" | awk '/STREAM/ {print $1; exit}'
}

# https://phoenixnap.com/kb/sysctl
# https://man7.org/linux/man-pages/man8/sysctl.8.html
# https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/7/html/kernel_administration_guide/working_with_sysctl_and_kernel_tunables
linux_sysctl_one_line() {
	local variable="$1"
	local value="$2"
	local sysctl_config="/etc/sysctl.conf"

	# Validate inputs
	if [[ -z "$variable" || -z "$value" ]]; then
		echo "Usage: linux_sysctl_one_line <variable> <value>"
		return 1
	fi

	# Remove existing line for the variable (ignoring comments)
	sed -Ei "/^\s*${variable}\s*=.*$/d" "$sysctl_config"

	# Add the new setting
	echo "${variable} = ${value}" >> "$sysctl_config"

	# Apply it immediately
	if sysctl -w "${variable}=${value}"; then
		echo "Set ${variable} = ${value} successfully."
	else
		echo "Failed to set ${variable} at runtime."
		return 1
	fi
}

# https://teddysun.com/489.html
# https://github.com/teddysun/across/raw/master/bbr.sh
# https://v2rayssr.com/bbr.html
# https://www.437r.com/archives/64
# https://bbr.me/bbr.html
# https://www.qinyuanyang.com/post/360.html
# https://www.techrepublic.com/article/how-to-enable-tcp-bbr-to-improve-network-speed-on-linux/
# https://wiki.crowncloud.net/?How_to_enable_BBR_on_Ubuntu_20_04
# https://www.hostwinds.com/tutorials/how-to-enable-googles-tcp-bbr-linux-cloud-vps
# https://www.linuxbabe.com/ubuntu/enable-google-tcp-bbr-ubuntu
# https://serverfault.com/questions/867056/tcp-congestion-control-for-ipv6-under-linux
linux_enable_bbr() {
	linux_sysctl_one_line net.core.default_qdisc fq
	linux_sysctl_one_line net.ipv4.tcp_congestion_control bbr
	lsmod | grep -E bbr
}

# https://www.techrepublic.com/article/how-to-disable-ipv6-on-linux/
# https://techdocs.broadcom.com/us/en/ca-enterprise-software/it-operations-management/network-flow-analysis/23-3/installing/system-recommendations-and-requirements/linux-servers/disable-ipv6-networking-on-linux-servers.html
# https://www.geeksforgeeks.org/how-to-disable-ipv6-in-linux/
# linux_disable_ipv6() {
# 	linux_sysctl_one_line net.ipv6.conf.all.disable_ipv6 1
# 	linux_sysctl_one_line net.ipv6.conf.default.disable_ipv6 1
# 	linux_sysctl_one_line net.ipv6.conf.lo.disable_ipv6 1
# 	ip a | grep -E inet6
# }

# Enable IP forwarding
linux_enable_ip_forward() {
	linux_sysctl_one_line net.ipv4.ip_forward 1
	linux_sysctl_one_line net.ipv6.conf.all.forwarding 1
}

# https://www.cyberciti.biz/faq/linux-disable-firewall-command/
# https://www.tecmint.com/start-stop-disable-enable-firewalld-iptables-firewall/
# linux_disable_firwall() {
# 	if check_command_existence firewalld; then
# 		linux_stop_and_disable_service firewalld
# 	elif check_command_existence ufw; then
# 		linux_stop_and_disable_service ufw
# 	elif check_command_existence iptables; then
# 		linux_stop_and_disable_service iptables
# 	fi
# }

# https://docs.aws.amazon.com/linux/al2023/ug/disable-option-selinux.html
# https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/8/html/using_selinux/changing-selinux-states-and-modes_using-selinux
linux_disable_selinux() {
	local selinux_config="/etc/selinux/config"
	if [ -f "${selinux_config}" ]; then
		sed -Ei -e 's/^(SELINUX=).*$/\1disabled/g' "${selinux_config}"
		# after reboot
		# getenforce
	fi
}

linux_server_common_setup() {
	time_command linux_enable_bbr
	time_command linux_disable_selinux
	time_command linux_uninstall_firewall
	time_command linux_install_server_tools
	time_command linux_configure_sshd_keepalive
}

# linux_print_distribution_kde_iso_url | xargs -n1 wget
linux_print_distribution_kde_iso_url() {
	# Kubuntu  https://kubuntu.org
	local ubuntu_mirror="https://mirrors.tuna.tsinghua.edu.cn/ubuntu-cdimage"
	local kubuntu_version_major=24.04
	local kubuntu_version_minor=4
	echo "${ubuntu_mirror}/kubuntu/releases/${kubuntu_version_major}.${kubuntu_version_minor}/release/kubuntu-${kubuntu_version_major}.${kubuntu_version_minor}-desktop-amd64.iso"

	# Fedora KDE  https://fedoraproject.org/spins/kde
	local fedora_mirror="https://mirrors.tuna.tsinghua.edu.cn/fedora"
	local fedora_kde_version_major=43
	local fedora_kde_version_minor=1.6
	echo "${fedora_mirror}/releases/${fedora_kde_version_major}/KDE/x86_64/iso//Fedora-KDE-Desktop-Live-${fedora_kde_version_major}-${fedora_kde_version_minor}.x86_64.iso"

	# Debian KDE  https://www.debian.org/CD/live
	local debian_mirror="https://mirrors.tuna.tsinghua.edu.cn/debian-cd"
	local debian_kde_version_major=13
	local debian_kde_version_minor=3.0
	echo "${debian_mirror}/${debian_kde_version_major}.${debian_kde_version_minor}-live/amd64/iso-hybrid/debian-live-${debian_kde_version_major}.${debian_kde_version_minor}-amd64-kde.iso"

	# Rocky Linux KDE  https://docs.rockylinux.org/guides/desktop/kde_installation
	# https://mirrors.rockylinux.org/mirrormanager/mirrors
	local rocky_mirror="https://mirrors.ustc.edu.cn/rocky"
	# local rocky_mirror="https://mirror.sjtu.edu.cn/rocky"
	# local rocky_mirror="https://mirror.nju.edu.cn/rocky"
	# local rocky_mirror="https://mirror.nyist.edu.cn/rocky"
	# local rocky_mirror="https://mirrors.qlu.edu.cn/rocky"
	local rocky_linux_kde_version_major=10.1
	local rocky_linux_kde_version_minor=20251116.0
	echo "${rocky_mirror}/${rocky_linux_kde_version_major}/live/x86_64/Rocky-${rocky_linux_kde_version_major}-KDE-x86_64-${rocky_linux_kde_version_minor}.iso"

	# AlmaLinux KDE  https://almalinux.org/get-almalinux
	# https://mirrors.almalinux.org
	local alma_mirror="https://mirrors.sjtug.sjtu.edu.cn/almalinux"
	# local alma_mirror="https://mirrors.zju.edu.cn/almalinux"
	# local alma_mirror="https://mirrors.nju.edu.cn/almalinux"
	# local alma_mirror="https://mirrors.cloud.tencent.com/almalinux"
	# local alma_mirror="https://mirrors.aliyun.com/almalinux"
	local alma_linux_kde_version_major=10.1
	echo "${alma_mirror}/${alma_linux_kde_version_major}/live/x86_64/AlmaLinux-${alma_linux_kde_version_major}-x86_64-Live-KDE.iso"

}
