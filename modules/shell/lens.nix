# «Обвести и найти» (Google Lens) и перевод текста на экране:
# PaddleOCR (RapidOCR ONNX) находит строки, tesseract (tessdata_fast)
# распознаёт текст, Google переводит (modules/shell/lens/lens_ocr.py).
{
  pkgs,
  lib,
}: let
  tesseract = pkgs.tesseract.override {enableLanguages = [];};
  tessdata = pkgs.linkFarm "tessdata-fast" (
    [
      {
        name = "configs";
        path = "${tesseract}/share/tessdata/configs";
      }
    ]
    ++ lib.mapAttrsToList (lang: sha256: {
      name = "${lang}.traineddata";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/${lang}.traineddata";
        inherit sha256;
      };
    }) {
      eng = "1ckhf515c98ka8dcqfy80scz2hmm5j8w6gv8g5474jbp5ayj4hvx";
      rus = "09gj9pmys39bkqb3m2adw6wja9j7aj5wyqq0n319w7ffdh1mwvp1";
      ukr = "16xm7l5lzffc4aw3l02c0klcgjhg4h04njqjbx2g8cpdppi577nm";
      deu = "0bdjrpi305fbw3mr7jwn2ykvj7m82rl6qqx942fqcb37nsxiklhr";
      fra = "1jj56hgaqqvals8qg8hi17w9lfbx8zfjikny48qw304c5rb3gl6f";
      spa = "0r5llq7a967qscy3gi4xmjkknzydy88i2jylpq0qz8bl4z808bkg";
      ita = "09w8ims15m564wqgfbp47rfdnkm657045q0ssp2dl62ig0g9xy5q";
      pol = "1ckrxzhmciviqw30z4jzw6n8bgqwpsvj4l9l6a6qjgg3q3dnqiy4";
      jpn = "0k8vp61qv7id8ya573zj96a8svwjskr01idkykyzb19fdliyjp8z";
      chi_sim = "0c7pw50k2svbszl89rbjj5k88ngh93lb97gk4a2ns78yvgqbdz55";
      kor = "1cmkc08gv0d031jbdy1xf4zc8i1824dknlmkjwxqc1xzkcfy31bb";
    }
  );

  lensPython = pkgs.python3.withPackages (ps: [ps.rapidocr-onnxruntime]);

  pixel-lens-ocr = pkgs.writeShellApplication {
    name = "pixel-lens-ocr";
    runtimeInputs = [tesseract];
    text = ''
      export PIXEL_LENS_TESSDATA=${tessdata}
      exec ${lensPython}/bin/python ${./lens/lens_ocr.py} "$@"
    '';
  };

  pixel-lens = pkgs.writeShellApplication {
    name = "pixel-lens";
    runtimeInputs = with pkgs; [grim imagemagick curl wl-clipboard xdg-utils coreutils pixel-lens-ocr];
    text = ''
      cmd=''${1:?команда}; shift
      case "$cmd" in
        shot)
          grim -o "$1" "$2" ;;
        crop)
          magick "$1" -crop "$2" +repage "$3" ;;
        ocr)
          pixel-lens-ocr text "$1" "''${2:-eng+rus}" ;;
        translate)
          pixel-lens-ocr translate "$1" "''${2:-eng+rus}" "''${3:-ru}" ;;
        text)
          pixel-lens-ocr string "$1" "$2" ;;
        search)
          # Google Lens принимает картинку и отвечает адресом страницы с результатами
          url=$(curl -s -o /dev/null -w '%{redirect_url}' \
            -F "encoded_image=@$1;type=image/png" -F "image_url=" -F "sbisrc=Chromium" \
            "https://lens.google.com/v3/upload?hl=ru" || true)
          if [ -n "$url" ]; then
            xdg-open "$url"
          else
            # не вышло — картинка в буфер, Lens в браузере (там Ctrl+V)
            wl-copy --type image/png < "$1"
            xdg-open "https://lens.google.com/"
          fi ;;
        *) echo "pixel-lens shot|crop|ocr|text|translate|search" >&2; exit 1 ;;
      esac
    '';
  };
in {
  inherit pixel-lens pixel-lens-ocr;
}
