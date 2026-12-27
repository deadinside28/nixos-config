# btop — консольный системный монитор в выезжающем воркспейсе special:monitor.
# Открывается на SUPER+M (см. binds.lua и windowrules.lua).
# Графический диспетчер задач — Pixel Shell Task Manager (Ctrl+Shift+Esc / Super+Shift+Esc).
{pkgs, osConfig, ...}: {
  programs.btop = {
    enable = true;

    # Для NVIDIA обычный pkgs.btop (100% из cache.nixos.org, без тяжелого CUDA):
    # GPU NVIDIA он подхватывает сам в рантайме через libnvidia-ml.so.1.
    # Для AMD нужен btop-rocm (rocm-smi).
    package =
      if osConfig.pixel.gpu.nvidia
      then pkgs.btop
      else pkgs.btop-rocm;

    settings = {
      # Тема из комплекта btop. Сменить на лету: Esc → Options → Color theme,
      # но после пересборки вернётся эта.
      color_theme = "adwaita-dark";
      # Прозрачный фон — видно размытие, как у остальных окон.
      theme_background = false;
      rounded_corners = true;

      # Процессор, видеокарта отдельным блоком, память с дисками, сеть и
      # процессы. Места хватает: btop открывается на весь экран, шрифт 12.
      shown_boxes = "cpu gpu0 mem net proc";
      # Строка GPU в блоке процессора — только когда отдельного блока нет.
      show_gpu_info = "Auto";
      update_ms = 1000;
      proc_sorting = "cpu lazy";
      proc_tree = false;
    };
  };
}
