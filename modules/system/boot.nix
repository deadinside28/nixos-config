# Загрузка, ядро, параметры железа AMD.
{
  config,
  lib,
  pkgs,
  host,
  ...
}: let
  amdActive = host.amdGpu && !config.pixel.gpu.nvidia;
in {
  boot.loader.systemd-boot = {
    enable = true;
    # На разделе /boot (1 ГБ) с двумя initrd (nvidia + amd) держим не больше
    # 8 последних поколений, чтобы раздел не забивался до 100%.
    configurationLimit = 8;
  };
  boot.loader.efi.canTouchEfiVariables = true;

  # Ранняя загрузка драйвера видеокарты (чтобы не было серого экрана)
  boot.initrd.kernelModules = lib.optionals amdActive ["amdgpu"];

  # Отключаем текстовые логи при загрузке
  boot.consoleLogLevel = 0;

  # Экран загрузки с логотипом материнки (как в Fedora).
  # Включается в system.json («Настройки → Система»).
  boot.plymouth.theme = "bgrt";

  boot.kernelParams =
    lib.optionals amdActive ["amdgpu.ppfeaturemask=0xffffffff"]
    ++ [
      "quiet"
      "rd.systemd.show_status=false"
      "rd.udev.log_level=3"
      "udev.log_priority=3"
      "usbcore.autosuspend=-1"
    ];

  # Чтение потребляемой мощности и управление Curve Optimizer (AMD CPU)
  boot.extraModulePackages = lib.optionals (host.undervolt != null) [config.boot.kernelPackages.ryzen-smu];
  boot.kernelModules =
    lib.optionals (host.amdCpu or true) ["k10temp"]
    ++ lib.optionals (host.undervolt != null) ["ryzen_smu"];
  boot.blacklistedKernelModules = [];

  # Андервольт CPU. Скрипт лежит в scripts/ и подтягивается декларативно.
  # Curve Optimizer сбрасывается и при загрузке, и после сна — запускаемся
  # в обоих случаях. Без RemainAfterExit: иначе после загрузки юнит
  # оставался бы «active», и запуск после пробуждения ничего не делал бы.
  # Список сна — как у штатного post-resume.service в NixOS.
  systemd.services.ryzen-undervolt = let
    sleepTargets = ["suspend.target" "hibernate.target" "hybrid-sleep.target" "suspend-then-hibernate.target"];
  in
    lib.mkIf (host.undervolt != null) {
      description = "AMD Ryzen Curve Optimizer Undervolt";
      wantedBy = ["multi-user.target"] ++ sleepTargets;
      after = sleepTargets;
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.python3}/bin/python ${../../scripts/ruv.py} -c ${toString host.undervolt.cores} -o ${toString host.undervolt.offset}";
      };
    };
}
