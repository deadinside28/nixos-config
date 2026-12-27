{config, lib, pkgs, host, ...}: {
  options.pixel.gpu.nvidia = lib.mkEnableOption "NVIDIA" // {
    default = host.nvidiaDefault or false;
  };

  config = lib.mkMerge [
    {
      environment.etc."pixel-gpu".text = if config.pixel.gpu.nvidia then "nvidia" else "amd";
      hardware.graphics = {
        enable = true;
        enable32Bit = true;
      };
    }
    (lib.mkIf host.amdGpu {
      specialisation.${if host.nvidiaDefault or false then "amd" else "nvidia"}.configuration = {
        pixel.gpu.nvidia = !(host.nvidiaDefault or false);
      };
    })
    (lib.mkIf config.pixel.gpu.nvidia {
      services.xserver.videoDrivers = ["nvidia"];

      hardware.graphics.extraPackages = [pkgs.nvidia-vaapi-driver];

      hardware.nvidia = {
        modesetting.enable = true;
        # Открытый модуль ядра NVIDIA: обязателен для RTX 50xx и рекомендован
        # для Turing/Ampere/Ada (GTX 16xx / RTX 20xx–40xx).
        # Для старых GTX 10xx/9xx (Pascal/Maxwell) поменять на false.
        open = true;
        nvidiaSettings = true;
        powerManagement.enable = false;
        package = config.boot.kernelPackages.nvidiaPackages.stable;
      };

      # Ранняя загрузка модулей NVIDIA (вместо amdgpu) и блокировка nouveau
      boot.initrd.kernelModules = [
        "nvidia"
        "nvidia_modeset"
        "nvidia_uvm"
        "nvidia_drm"
      ];
      boot.blacklistedKernelModules = ["nouveau"];
      boot.kernelParams = [
        "nvidia-drm.modeset=1"
        "nvidia-drm.fbdev=1"
        # Разрешить Nsight GPU Trace / профилировщикам NVIDIA читать GPU-счётчики без root
        "nvidia.NVreg_RestrictProfilingToAdminUsers=0"
      ];

      # Переменные окружения для Wayland / Hyprland / GBM / VA-API на NVIDIA
      environment.sessionVariables = {
        LIBVA_DRIVER_NAME = "nvidia";
        GBM_BACKEND = "nvidia-drm";
        __GLX_VENDOR_LIBRARY_NAME = "nvidia";
        NVD_BACKEND = "direct";
      };
    })
  ];
}
