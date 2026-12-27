# Основной профиль. В Nyx эти параметры применяются только к specialisation.eac.
{config, lib, pkgs, host, ...}: let
  kernel = config.boot.kernelPackages.kernel;
  libs = [pkgs.systemd pkgs.stdenv.cc.cc.lib];
  service = "easyanticheat_eos";
  binary = "/usr/local/bin/${service}";
in {
  systemd.package = pkgs.systemd_cachyos-eac;
  boot.initrd.availableKernelModules = ["f2fs"];
  boot.kernelParams = [
    "lockdown=integrity"
    "module.sig_enforce=1"
    "iommu.passthrough=0"
    "sysctl.kernel.kexec_load_disabled=1"
  ];
  security.lsm = lib.mkForce ["landlock" "lockdown" "yama" "integrity" "bpf"];
  assertions = [
    {
      assertion = host.undervolt == null;
      message = "CachyOS EAC requires signed modules. Disable ryzen_smu.";
    }
    {
      assertion = lib.all kernel.config.isEnabled [
        "EFI_STUB" "MODULE_SIG" "KEXEC_CORE" "SECURITYFS" "SECURITY_LOCKDOWN_LSM"
        "SECURITY_LANDLOCK" "SECURITY_YAMA" "INTEGRITY" "BPF_LSM"
        (if host.amdCpu or true then "AMD_IOMMU" else "INTEL_IOMMU")
        "TCG_TPM" "F2FS_FS" "SCHED_CLASS_EXT"
      ];
      message = "Missing required EAC, F2FS or sched_ext kernel options.";
    }
  ];
  environment.systemPackages = [pkgs.epic-games-launcher pkgs.sbctl pkgs.sbsigntool];
  environment.etc."cachyos-eac/ca.crt".source = pkgs.linuxPackages_cachyos-eac-bin.signedBootloader.certificate;

  # Бинарник устанавливает Epic Games Launcher. Сокет запускает службу по запросу.
  security.polkit.enable = true;
  security.polkit.enablePkexecWrapper = true;
  programs.nix-ld.libraries = libs;
  systemd.tmpfiles.rules = [
    "d /usr/local/bin 0755 root root -"
    "d /usr/lib/systemd/system/sockets.target.d 0755 root root -"
  ];
  systemd.sockets.${service} = {
    wantedBy = ["sockets.target"];
    socketConfig.ListenSequentialPacket = "@${service}";
  };
  systemd.services.${service} = {
    description = "Easy Anti-Cheat (Epic Online Services)";
    requires = ["${service}.socket"];
    startLimitIntervalSec = 10;
    startLimitBurst = 20;
    unitConfig.ConditionPathExists = binary;
    environment = {
      EAC_MODE_SERVICE = "1";
      NIX_LD = pkgs.stdenv.cc.bintools.dynamicLinker;
      NIX_LD_LIBRARY_PATH = lib.makeLibraryPath libs;
    };
    serviceConfig = {
      ExecStart = binary;
      Type = "notify";
      NonBlocking = true;
      TimeoutStartSec = 10;
    };
  };
}
