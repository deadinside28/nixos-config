#!/usr/bin/env bash
# Read-only checks for the running NixOS generation.
set -u
fail=0
check() {
  local name=$1
  shift
  if "$@"; then printf 'OK  %s\n' "$name"; else printf '!!  %s\n' "$name"; fail=1; fi
}
check 'CachyOS EAC' grep -q cachyos-eac /proc/sys/kernel/osrelease
check 'Secure Boot' test "$(od -An -tu1 -j4 /sys/firmware/efi/efivars/SecureBoot-* | tr -d ' ')" = 1
check 'TPM 2.0' grep -qx 2 /sys/class/tpm/tpm0/tpm_version_major
groups=(/sys/kernel/iommu_groups/[0-9]*)
check 'IOMMU groups' test -d "${groups[0]}"
check 'Lockdown' grep -Esq '\[(integrity|confidentiality)\]' /sys/kernel/security/lockdown
check 'BPF LSM' grep -qw bpf /sys/kernel/security/lsm
check 'kexec disabled' grep -qx 1 /proc/sys/kernel/kexec_load_disabled
check 'Module signatures' grep -qx Y /sys/module/module/parameters/sig_enforce
check 'EAC socket' systemctl is-active --quiet easyanticheat_eos.socket
if [[ -f /etc/pixel-gpu && $(< /etc/pixel-gpu) == nvidia ]]; then
  check 'NVIDIA' test -d /sys/module/nvidia
fi
printf 'sched_ext: %s\n' "$(cat /sys/kernel/sched_ext/root/ops 2>/dev/null || echo inactive)"
if command -v sbverify >/dev/null && [[ -f /etc/cachyos-eac/ca.crt ]]; then
  check 'Booted kernel signature' sbverify --cert /etc/cachyos-eac/ca.crt /run/booted-system/kernel
fi
check 'EAC service binary (Epic Games Launcher)' test -x /usr/local/bin/easyanticheat_eos
exit "$fail"
