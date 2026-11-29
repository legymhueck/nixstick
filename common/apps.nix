{
  config,
  pkgs,
  ...
}:

{
  # The single spot for applications, free and unfree: everything from the
  # nixpkgs applications that belong on the desktop (no local packages). (The browser is configured in ./firefox.nix, system-wide CLI
  # tools in ./base.nix; desktop plumbing for Mango is in nixos-mango/.)
  #
  # Unfree applications also need a pname entry in the allowlist in ./base.nix
  # (see there).

  home.packages = with pkgs; [
    # --- free: command line essentials for the user profile ---
    bat
    btop
    fd
    fzf
    p7zip
    ripgrep
    unzip
    yt-dlp
    zip

    # --- free: Wayland helpers ---
    wl-clipboard
    wdisplays # these three are used by Noctalia's mango-displays plugin
    wl-mirror
    wlr-randr

    # --- free: file manager (nixpkgs build, Qt5, cached; theme comes from
    #     Noctalia via qt5ct, configuration in ../dotfiles/doublecmd) ---
    doublecmd

    # --- desktop applications ---
    # aspell: spelling suggestions in Recoll (services.recoll below). Bundled
    # with its dictionaries: plain aspell + aspellDicts finds them for spell
    # checking, but not for `aspell create master`, which recollindex runs to
    # build its suggestion dictionary ("aspell buildDict failed").
    (aspellWithDicts (d: [
      d.de
      d.en
    ]))
    libreoffice
    # Spell checking in LibreOffice (and Firefox): German, English.
    hunspell
    hunspellDicts.de_DE
    hunspellDicts.en_GB-large
    hunspellDicts.en_US
    pwvucontrol # audio devices and levels (headsets on foreign PCs)
    filen-cli # Filen cloud: `filen` (login, files); sync service in ./filen.nix
    newsflash # RSS reader (local feeds, OPML import from Feeder on the phone)
    proton-authenticator # TOTP 2FA codes (Proton account sync optional)
    # Messengers (both cached). Signal ships its own Electron (~410 MiB).
    # WhatsApp: karere (GTK4 + WebKitGTK, which the GNOME calendar stack already
    # brings: ~10 MiB) instead of zapzap (Qt6 WebEngine, ~545 MiB).
    signal-desktop
    karere
    # Calendar, tasks and mail on Evolution Data Server (common/calendar.nix):
    # accounts in gnome-online-accounts-gtk, appointments in GNOME Calendar,
    # tasks in Endeavour, mail in hylki (pkgs/hylki, from the nixbox-m cache).
    gnome-online-accounts-gtk
    gnome-calendar
    endeavour
    hylki
    # Encrypted containers/volumes (also TrueCrypt ones, shared with Windows).
    # Unfree (TrueCrypt licence), so not cached: built locally, a few minutes.
    # Mounting asks for the sudo password (device-mapper).
    veracrypt

    # --- coding agents (claude-code and github-copilot-cli are unfree) ---
    claude-code
    github-copilot-cli
    opencode
    nodejs # npx for MCP servers the agents start

    # --- toolchain for the repo unterricht (its AGENTS.md and _tools/) ---
    lazygit # git UI, also inside Neovim (<leader>gg)
    marp-cli # Marp slides: preview and PDF/HTML/PPTX export
    pandoc # html-bauen.sh, pdf-bauen.sh
    poppler-utils # pdftotext, pdfinfo, pdfseparate, pdfunite (_tools/abitur-archiv, other PDFs)
    typst # print layout, also docs in the repo nixos
    tinymist # Typst language server
    plantuml # diagramme-bauen.py (brings Graphviz)
    (python3.withPackages (
      ps: with ps; [
        markdownify
        pillow
        pygments
      ]
    ))
    uv # units with pyproject.toml/uv.lock
    ruff
    # Java 21 with JavaFX built in, like Liberica JDK Full on the school PCs:
    # javac checks of the JavaFX and Oberstufe code.
    (jdk21.override { enableJavaFX = true; })
    xvfb-run # headless runs of GUI programs

    # --- toolchain for the repo nixos (its dev shell has the same) ---
    deadnix
    nixfmt
    shellcheck
    shfmt
    statix
  ];

  # Full-text search (Office, ODF, PDF, Markdown ...) over the folders in
  # topdirs, ported from the main repo nixos. The index (~/.recoll) is updated
  # daily by a systemd user timer, incrementally, so few writes to the flash;
  # search with the `recoll` GUI or `recollq WORD`.
  services.recoll = {
    enable = true;
    startAt = "daily";
    # recollq stems with English unless told otherwise; the wrapper makes
    # German the default (a later -s on the command line still wins).
    package = pkgs.symlinkJoin {
      inherit (pkgs.recoll) pname version meta;
      paths = [ pkgs.recoll ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = "wrapProgram $out/bin/recollq --add-flags '-s german'";
    };
    settings = {
      # School material (repo and Filen), the knowledge base of the main repo
      # nixos (if cloned) and the private Filen folder.
      topdirs = map (d: "${config.home.homeDirectory}/${d}") [
        "GitHub/unterricht"
        "GitHub/nixos_full/nixos/wissen"
        "filen/schule"
        "filen/privat"
      ];
      # Student data never goes into the index; _unsortiert may hold some
      # until it is sorted.
      skippedPaths = map (d: "${config.home.homeDirectory}/filen/schule/${d}") [
        "schuelerdaten"
        "_unsortiert"
      ];
      "skippedNames+" = [
        ".git"
        ".spiegel-papierkorb"
        ".venv"
        "__pycache__"
        "node_modules"
        "out"
        "*.class"
      ];
      # Media files: only the file name is indexed, not the content.
      indexallfilenames = true;
      # Images: name only, never content. Recoll's image helper rclimg is
      # broken in nixpkgs (its Perl wrapper lacks JSON.pm), so every image
      # failed (844 errors); EXIF data is of no use here anyway.
      "noContentSuffixes+" = [
        ".png"
        ".jpg"
        ".jpeg"
        ".gif"
        ".bmp"
        ".tif"
        ".tiff"
        ".webp"
        ".svg"
        ".ico"
      ];
      # Word forms: German first (Prüfung finds Prüfungen), English for the
      # English material.
      indexstemminglanguages = "german english";
      # Spelling suggestions: Recoll takes exactly one aspell language (by
      # default the locale's, here English); most material is German.
      aspellLanguage = "de";
      # Old .doc files antiword cannot read are converted with LibreOffice
      # (ported from the main repo nixos). Recoll always passes --safe-mode,
      # which makes LibreOffice show its Safe Mode dialog even with --headless.
      # The wrapper drops that flag, forces the windowless VCL backend (svp)
      # and uses its own profile, so neither a window appears nor the user's
      # profile is touched.
      sofficecmd = "${pkgs.writeShellScript "recoll-soffice" ''
        args=()
        for a in "$@"; do
          [[ $a == --safe-mode ]] || args+=("$a")
        done
        export SAL_USE_VCLPLUGIN=svp
        exec ${pkgs.libreoffice}/bin/soffice \
          -env:UserInstallation=file://${config.home.homeDirectory}/.cache/recoll-libreoffice \
          "''${args[@]}"
      ''}";
    };
  };
  # The GUI stems with English until changed in its preferences; preset
  # German once, before the first start. Later changes in the GUI stay.
  home.activation.recollGermanStemming = config.lib.dag.entryAfter [ "writeBoundary" ] ''
    f=${config.xdg.configHome}/Recoll.org/recoll.conf
    if ! grep -qs stemLang "$f"; then
      mkdir -p "$(dirname "$f")"
      if grep -qs '^\[Recoll\]' "$f"; then
        sed -i '/^\[Recoll\]/a prefs\\query\\stemLang=german' "$f"
      else
        printf '%s\n' '[Recoll]' 'prefs\query\stemLang=german' >>"$f"
      fi
    fi
  '';

  # Second browser, only for the Claude browser agent (Claude in Chrome needs a
  # Chromium engine; it does not run in Firefox). No Web Store: install the
  # extension by hand. Firefox stays the default.
  programs.chromium = {
    enable = true;
    package = pkgs.ungoogled-chromium;
    commandLineArgs = [
      # Saved passwords and cookies' key in gnome-keyring (nixos-mango/configuration.nix).
      "--password-store=gnome-libsecret"
      # Spare the flash: the cache lives in RAM (/tmp is a tmpfs), like Firefox's.
      "--disk-cache-dir=/tmp/chromium-cache"
    ];
  };

  # PDF viewer: zathura with the MuPDF backend (nixpkgs default; also EPUB,
  # DjVu, PostScript, comics). Fast and light on RAM; Vim keys. The default
  # for PDFs in nixos-mango/home.nix; Firefox stays for filling in forms.
  # Terminal file manager with image previews (Sixel in foot); nixpkgs' yazi
  # already wraps its preview helpers (ffmpeg, imagemagick, poppler, ...).
  # `y` (shell wrapper) changes the shell to the folder yazi was left in.
  # Getting started (German, one page): docs/tips/yazi.typ in the main repo.
  programs.yazi = {
    enable = true;
    enableBashIntegration = true;
    shellWrapperName = "y";
  };

  programs.zathura = {
    enable = true;
    options = {
      selection-clipboard = "clipboard"; # selecting text copies it (Ctrl+V)
      adjust-open = "width";
      window-title-basename = true;
      recolor-keephue = true; # Ctrl+r: dark mode, colors keep their hue
      render-loading = false;
    };
    # Colors from the wallpaper: Noctalia's zathura template writes noctaliarc
    # (nixos-mango/desktop.nix). Missing file (before the first theme run):
    # zathura warns and keeps its default colors.
    extraConfig = "include noctaliarc";
  };

  # Video player: mpv (Wayland-native, cached). Plays URLs via yt-dlp
  # (`mpv <url>`); yt-dlp above is the standalone downloader. The default for
  # video and audio in nixos-mango/home.nix.
  programs.mpv = {
    enable = true;
    config = {
      hwdec = "auto-safe"; # VA-API where the PC's GPU supports it, else software
      vo = "gpu-next";
      save-position-on-quit = false; # no watch_later files: spare the flash
    };
  };

  # VSCodium (free build of VS Code) with the extensions for both repos; only
  # the Claude extension is unfree.
  # programs.vscodium (not programs.vscode with package = vscodium): only it
  # writes settings and extensions to VSCodium's own paths (~/.vscode-oss).
  programs.vscodium = {
    enable = true;
    profiles.default.extensions = with pkgs.vscode-extensions; [
      anthropic.claude-code
      bbenoist.nix
      davidanson.vscode-markdownlint
      marp-team.marp-vscode
      ms-python.debugpy
      ms-python.python
      myriad-dreamin.tinymist
      redhat.java
      vscjava.vscode-java-debug
      vscjava.vscode-java-dependency
      vscjava.vscode-java-pack
      vscjava.vscode-java-test
      yzhang.markdown-all-in-one
    ];
  };
}
