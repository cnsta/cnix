{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  inherit
    (lib)
    concatLists
    mapAttrsToList
    mkEnableOption
    mkForce
    mkIf
    mkMerge
    ;
  inherit (lib.generators) mkLuaInline;
  cfg = config.cnix.programs.nvf;

  bind = mode: key: action: desc: {inherit mode key action desc;};
  bindLua = mode: key: action: desc:
    bind mode key "function() ${action} end" desc // {lua = true;};
  bindExpr = mode: key: action: desc:
    bind mode key "function() return ${action} end" desc
    // {
      lua = true;
      expr = true;
    };
  bindRemap = mode: key: action: desc:
    bind mode key action desc // {noremap = false;};

  base = {
    preventJunkFiles = true;
    searchCase = "smart";
    undoFile.enable = true;
    viAlias = true;
    vimAlias = true;

    options = {
      conceallevel = 1;
      scrolloff =
        if cfg.helixKeys.enable
        then 3
        else 1;
      shiftwidth = 2;
    };

    clipboard = {
      enable = true;
      registers = "unnamedplus";
      providers.wl-copy.enable = true;
    };

    spellcheck = {
      enable = true;
      languages = ["en"];
    };

    languages = {
      enableDAP = true;
      enableExtraDiagnostics = true;
      enableFormat = true;
      enableTreesitter = true;

      bash.enable = true;
      clang.enable = true;
      fish.enable = true;
      json = {
        enable = true;
        format.type = ["prettier"];
      };
      lua.enable = true;
      markdown = {
        enable = true;
        extraDiagnostics.enable = false;
        format.type = ["rumdl"];
        lsp.servers = ["markdown-oxide"];
      };
      nix = {
        enable = true;
        lsp.servers = ["nixd"];
      };
      python = {
        enable = true;
        lsp.servers = ["pyright"];
      };
      rust = {
        enable = true;
        extensions.crates-nvim.enable = true;
        format.enable = true; # off by default when the language server is on
      };
      zig.enable = true;
    };

    lsp = {
      enable = true;
      formatOnSave = true;
      trouble.enable = true;
      servers.nixd.settings.nixd = let
        flake = ''(builtins.getFlake "' .. vim.env.HOME .. '/.nix-config")'';
        inherit (config.networking) hostName;
      in {
        nixpkgs.expr = mkLuaInline "'import ${flake}.inputs.nixpkgs { }'";
        options.nixos.expr = mkLuaInline "'${flake}.nixosConfigurations.${hostName}.options'";
      };
    };

    formatter.conform-nvim.setupOpts.formatters.rumdl.append_args = ["--config" "MD013.reflow=true"];

    treesitter = {
      context.enable = true;
      grammars = with pkgs.vimPlugins.nvim-treesitter.grammarPlugins; [
        toml
        xml
        yaml
      ];
    };

    debugger.nvim-dap = {
      enable = true;
      ui.enable = true;
    };

    autocomplete.blink-cmp = {
      enable = true;
      friendly-snippets.enable = true;
      setupOpts.signature.enabled = true;
    };
    autopairs.nvim-autopairs.enable = true;
    comments.comment-nvim.enable = true;
    snippets.luasnip.enable = true;

    binds = {
      cheatsheet.enable = true;
      whichKey.enable = true;
    };

    git = {
      enable = true;
      gitsigns.codeActions.enable = false; # throws an annoying debug message
    };

    telescope.enable = true;
    terminal.toggleterm = {
      enable = true;
      lazygit.enable = true;
    };

    utility = {
      diffview-nvim.enable = true;
      motion.leap.enable = true;
      oil-nvim.enable = true;
      surround.enable = true;
      undotree.enable = true;
    };

    dashboard.alpha.enable = true;
    notify.nvim-notify.enable = true;

    statusline.lualine = {
      enable = true;
      integrations.breadcrumbs = {
        navbuddy.enable = true;
        nvim-navic.enable = true;
      };
      setupOpts.options.theme = "gruvbox-material";
    };

    ui = {
      borders.enable = true;
      colorizer.enable = true;
      illuminate.enable = true;
      noice.enable = true;
      smartcolumn = {
        enable = true;
        setupOpts.custom_colorcolumn.nix = "110";
      };
    };

    visuals = {
      fidget-nvim.enable = true;
      highlight-undo.enable = true;
      indent-blankline.enable = true;
      nvim-cursorline = {
        enable = true;
        setupOpts.lineTimeout = 0;
      };
      nvim-web-devicons.enable = true;
    };

    theme.enable = false;
    extraPlugins.gruvbox-material = {
      package = pkgs.vimPlugins.gruvbox-material;
      setup = "vim.cmd.colorscheme 'gruvbox-material'";
    };

    keymaps = [
      (bind "n" "<Esc>" ":noh<CR>" "Clear search highlight")
      (bind "n" "<leader><leader>" ":Telescope find_files<CR>" "Find files")
      (bind "n" "-" ":Oil<CR>" "Open parent directory")
      (bind "n" "<F5>" ":UndotreeToggle<CR>" "Toggle undotree")
    ];
  };

  frontend = {
    languages = {
      css.enable = true;
      html.enable = true;
      php = {
        enable = true;
        extraDiagnostics.enable = false; # phpstan needs a project config
        format.enable = false; # replaced by pint below
        lsp.servers = ["intelephense"];
      };
      qml.enable = true;
      scss = {
        enable = true;
        extraDiagnostics.enable = false; # stylelint needs a project config
      };
      sql = {
        enable = true;
        extraDiagnostics.enable = false; # sqlfluff needs a project config to lint
      };
      svelte = {
        enable = true;
        extraDiagnostics.enable = false; # ESLint needs a project config
      };
      typescript = {
        enable = true;
        extraDiagnostics.enable = false;
      };
    };

    formatter.conform-nvim.setupOpts = {
      # nvf's default with a longer timeout, Pint and sqlfluff start slowly
      format_on_save = mkLuaInline ''
        function()
          local enabled = vim.b.nvf_format_save
          if enabled == nil then
            enabled = vim.g.nvf_format_save
          end
          if enabled then
            return { lsp_format = "fallback", timeout_ms = 2000 }
          end
        end
      '';
      formatters.sqlfluff.options.dialect = "mariadb"; # a project config wins
      formatters_by_ft = {
        html = ["prettier"]; # nvf leaves HTML to the language server
        php = ["pint"]; # Laravel's formatter, from the project's vendor/bin
      };
    };
    lsp.servers.intelephense.settings.intelephense.format.enable = false;
  };

  vimKeys = {
    lsp.mappings = {
      goToDeclaration = "gD";
      goToDefinition = "gd";
      goToType = null;
      listImplementations = null;
      listReferences = null;
      nextDiagnostic = null;
      previousDiagnostic = null;
    };

    utility.motion.leap.mappings = {
      leapBackwardTo = "S";
      leapForwardTo = "s";
    };

    lazy.plugins.${pkgs.vimPlugins.lazygit-nvim.pname} = {
      package = pkgs.vimPlugins.lazygit-nvim;
      lazy = true;
      cmd = [
        "LazyGit"
        "LazyGitConfig"
        "LazyGitCurrentFile"
        "LazyGitFilter"
        "LazyGitFilterCurrentFile"
      ];
      setupOpts.open_cmd = "zen %s";
      keys = [(bind "n" "<leader>lg" "<cmd>LazyGit<cr>" "Open lazygit")];
    };
  };

  helixKeys = {
    vendoredKeymaps.enable = false;

    options = {
      breakindent = true;
      linebreak = true;
      timeout = false;
    };

    lsp.inlayHints.enable = true;
    treesitter.textobjects.enable = true;

    binds.whichKey = {
      setupOpts.preset = "helix";
      register = mkForce {
        "<leader>G" = "Debug";
        "<leader>m" = "Surround";
        "<leader>t" = "Goto";
        "<leader>v" = "Git";
        "<leader>w" = "Window";
        "ä" = "Next";
        "ö" = "Previous";
      };
    };

    # Plugin keys

    autocomplete.blink-cmp.mappings = {
      close = "<C-e>";
      complete = "<C-x>";
      confirm = "<CR>";
      next = "<Tab>";
      previous = "<S-Tab>";
      scrollDocsDown = "<C-f>";
      scrollDocsUp = "<C-d>";
    };

    comments.comment-nvim.mappings = {
      toggleCurrentBlock = "<leader>C";
      toggleCurrentLine = "<C-c>";
      toggleSelectedBlock = "<leader>C";
      toggleSelectedLine = "<C-c>";
    };

    debugger.nvim-dap.mappings = {
      continue = "<leader>Gc";
      restart = "<leader>Gr";
      stepInto = "<leader>Gi";
      stepOut = "<leader>Go";
      stepOver = "<leader>Gn";
      terminate = "<leader>Gt";
      toggleBreakpoint = "<leader>Gb";
      toggleDapUI = "<leader>Gu";
    };

    git.gitsigns.mappings = {
      blameLine = "<leader>vb";
      previewHunk = "<leader>vp";
      resetHunk = "<leader>vr";
      stageHunk = "<leader>vs";
    };

    terminal.toggleterm = {
      lazygit.mappings.open = "<leader>vv";
      mappings.open = "<C-t>";
    };

    utility = {
      motion.leap.mappings = {
        leapBackwardTo = "gW";
        leapForwardTo = "gw";
      };
      surround.setupOpts.keymaps = {
        change = "<leader>mr";
        delete = "<leader>md";
        normal = "<leader>ms";
        visual = "<leader>ms";
      };
    };

    extraPlugins.multicursor = {
      package = pkgs.vimPlugins.multicursor-nvim;
      setup = ''
        do
          local mc = require("multicursor-nvim")
          mc.setup()
          -- Only active while there is more than one cursor
          mc.addKeymapLayer(function(set)
            set({ "n", "x" }, ",", mc.clearCursors)
            set("n", "<Esc>", mc.clearCursors)
          end)
        end
      '';
    };

    autocmds = [
      {
        event = ["FileType"];
        pattern = [
          "c"
          "cpp"
          "javascript"
          "javascriptreact"
          "php"
          "python"
          "sql"
          "svelte"
          "typescript"
          "typescriptreact"
        ];
        desc = "No format on save where Helix has none";
        callback = mkLuaInline ''
          function(event)
            vim.b[event.buf].nvf_format_save = false
          end
        '';
      }
    ];

    luaConfigRC.helixKeys = inputs.nvf.lib.nvim.dag.entryBefore ["mappings"] ''
      -- Neovim's defaults under gc and gr, which would delay the Helix keys
      for _, key in ipairs({ "gcc", "gra", "gri", "grn", "grr", "grt", "grx" }) do
        pcall(vim.keymap.del, "n", key)
      end
      pcall(vim.keymap.del, "x", "gra")

      vim.api.nvim_create_user_command("Format", function()
        require("conform").format({ lsp_format = "fallback", timeout_ms = 2000 })
      end, { desc = "Format the buffer" })

      local helix = {}

      function helix.root()
        return vim.fs.root(0, ".git") or vim.fn.getcwd()
      end

      function helix.move(direction, object)
        -- Keep [c and ]c for changes in diff mode
        if vim.wo.diff and object == "comment" then
          vim.cmd.normal({ (direction == "next" and "]" or "[") .. "c", bang = true })
          return
        end
        require("nvim-treesitter-textobjects.move")["goto_" .. direction .. "_start"](
          "@" .. object .. ".outer",
          "textobjects"
        )
      end

      function helix.select(object)
        require("nvim-treesitter-textobjects.select").select_textobject("@" .. object, "textobjects")
      end

      function helix.symbols()
        local clients = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/documentSymbol" })
        require("telescope.builtin")[#clients > 0 and "lsp_document_symbols" or "treesitter"]()
      end

      function helix.yank_diagnostic()
        local messages = vim.tbl_map(function(diagnostic)
          return diagnostic.message
        end, vim.diagnostic.get(0, { lnum = vim.fn.line(".") - 1 }))
        if #messages == 0 then
          return vim.notify("No diagnostics on this line")
        end
        vim.fn.setreg("+", table.concat(messages, "\n"))
      end

      -- One selection per range: { line, first column, last column }, from 1
      local function select_ranges(ranges)
        if #ranges == 0 then
          return
        end
        local line, col = vim.fn.line("."), vim.fn.col(".")
        require("multicursor-nvim").action(function(ctx)
          local main = ctx:mainCursor()
          local current = ranges[1]
          for _, range in ipairs(ranges) do
            if range[1] == line and range[2] <= col and col <= range[3] then
              current = range
            end
          end
          for _, range in ipairs(ranges) do
            local cursor = range == current and main or main:clone()
            cursor:setMode("v")
            cursor:setVisual({ range[1], range[2] }, { range[1], range[3] })
          end
        end)
      end

      local function word_ranges()
        local word = vim.fn.expand("<cword>")
        if word == "" then
          return {}
        end
        local pattern = "\\V\\C\\<" .. vim.fn.escape(word, "\\") .. "\\>"
        return vim.tbl_map(function(match)
          return { match.lnum, match.byteidx + 1, match.byteidx + #match.text }
        end, vim.fn.matchbufline("%", pattern, 1, "$"))
      end

      function helix.select_references()
        local method = "textDocument/documentHighlight"
        local client = vim.lsp.get_clients({ bufnr = 0, method = method })[1]
        if not client then
          return select_ranges(word_ranges())
        end
        local encoding = client.offset_encoding
        local params = vim.lsp.util.make_position_params(0, encoding)
        client:request(method, params, function(err, result)
          if err or not result or #result == 0 then
            return select_ranges(word_ranges())
          end
          select_ranges(vim.tbl_map(function(highlight)
            local first, last = highlight.range.start, highlight.range["end"]
            local text = vim.fn.getline(first.line + 1)
            return {
              first.line + 1,
              vim.str_byteindex(text, encoding, first.character, false) + 1,
              vim.str_byteindex(text, encoding, last.character, false),
            }
          end, result))
        end, 0)
      end
    '';

    keymaps = let
      n = "n";
      x = "x";
      nx = ["n" "x"];
      nxo = ["n" "x" "o"];
      telescope = picker: "<cmd>Telescope ${picker}<CR>";

      objects = {
        a = "parameter";
        c = "comment";
        f = "function";
        t = "class";
      };
    in
      concatLists (mapAttrsToList (key: object: [
          (bindLua ["x" "o"] "a${key}" ''helix.select("${object}.outer")'' "Around ${object}")
          (bindLua ["x" "o"] "i${key}" ''helix.select("${object}.inner")'' "Inside ${object}")
          (bindLua nxo "[${key}" ''helix.move("previous", "${object}")'' "Previous ${object}")
          (bindLua nxo "]${key}" ''helix.move("next", "${object}")'' "Next ${object}")
        ])
        objects)
      ++ [
        # Lines and clipboard
        (bindExpr n "x" ''vim.v.count > 1 and "<Esc>V" .. (vim.v.count - 1) .. "j" or "V"'' "Select line")
        (bindExpr x "x" ''vim.fn.mode() == "V" and "j" or "x"'' "Extend by a line, or cut")
        (bind nx "X" "V" "Select line")
        (bind n "D" "dd" "Delete line")
        (bind n "<C-a>" "ggVG" "Select all")
        (bind x "<C-a>" "<Esc>ggVG" "Select all")
        (bind n "g<C-a>" "<C-a>" "Increment")
        (bind n "U" "<C-r>" "Redo")
        (bind n "R" "vP" "Replace with yanked")
        (bind x "R" "P" "Replace with yanked")
        (bind x "p" "P" "Replace with yanked")
        (bindLua n "<C-y>" "helix.yank_diagnostic()" "Yank diagnostic")
        (bind x ">" ">gv" "Indent")
        (bind x "<" "<gv" "Unindent")
        (bindRemap nx "<leader>c" "<C-c>" "Toggle comment")

        # Movement
        (bindExpr nx "j" ''vim.v.count == 0 and "gj" or "j"'' "Down")
        (bindExpr nx "k" ''vim.v.count == 0 and "gk" or "k"'' "Up")
        (bind nx "gj" "j" "Down a real line")
        (bind nx "gk" "k" "Up a real line")
        (bind nx "<C-Down>" "gj" "Down")
        (bind nx "<C-Up>" "gk" "Up")
        (bind nx "<C-Left>" "b" "Previous word")
        (bind nx "<C-Right>" "w" "Next word")
        (bind n "<C-s>" "m'" "Save position to the jumplist")

        # Multiple cursors
        (bindLua x "s" ''require("multicursor-nvim").matchCursors()'' "Select regex matches")
        (bindLua x "S" ''require("multicursor-nvim").splitCursors()'' "Split selection on regex")
        (bindLua nx "C" ''require("multicursor-nvim").lineAddCursor(1)'' "Add cursor below")
        (bindLua nx "<A-C>" ''require("multicursor-nvim").lineAddCursor(-1)'' "Add cursor above")
        (bindLua n "<leader>h" "helix.select_references()" "Select references")

        # Syntax tree
        (bindRemap n "<A-o>" "van" "Expand selection")
        (bindRemap x "<A-o>" "an" "Expand selection")
        (bindRemap x "<A-i>" "in" "Shrink selection")

        # ö and ä
        (bindRemap nxo "ö" "[" "Previous")
        (bindRemap nxo "ä" "]" "Next")
        (bind n "[g" "<cmd>Gitsigns nav_hunk prev<CR>" "Previous change")
        (bind n "]g" "<cmd>Gitsigns nav_hunk next<CR>" "Next change")
        (bind n "[G" "<cmd>Gitsigns nav_hunk first<CR>" "First change")
        (bind n "]G" "<cmd>Gitsigns nav_hunk last<CR>" "Last change")
        (bind nxo "[p" "{" "Previous paragraph")
        (bind nxo "]p" "}" "Next paragraph")
        (bind ["x" "o"] "ax" "at" "Around tag")
        (bind ["x" "o"] "ix" "it" "Inside tag")

        # Goto
        (bind nxo "gh" "0" "Line start")
        (bind ["n" "o"] "gl" "$" "Line end")
        (bind x "gl" "$h" "Line end")
        (bind nxo "gs" "^" "First non-blank")
        (bind nx "gt" "H" "Window top")
        (bind nx "gc" "M" "Window center")
        (bind nx "gb" "L" "Window bottom")
        (bind n "g." "`." "Last change")
        (bind n "gd" (telescope "lsp_definitions") "Definition")
        (bindLua n "gD" "vim.lsp.buf.declaration()" "Declaration")
        (bind n "gy" (telescope "lsp_type_definitions") "Type definition")
        (bind n "gr" (telescope "lsp_references include_current_line=true") "References")
        (bind nx "<leader>td" (telescope "lsp_type_definitions") "Type definition")
        (bind nx "<leader>ti" (telescope "lsp_implementations") "Implementation")
        (bind nx "<leader>tr" (telescope "lsp_references include_current_line=true") "References")
        (bind nx "<leader>tt" (telescope "lsp_definitions") "Definition")

        # Pickers
        (bindLua n "<leader>f" ''require("telescope.builtin").find_files({ cwd = helix.root() })'' "Files")
        (bind n "<leader>F" (telescope "find_files") "Files in current directory")
        (bindLua n "<leader>e" ''require("oil").open(helix.root())'' "Explorer")
        (bindLua n "<leader>E" ''require("oil").open(vim.fn.getcwd())'' "Explorer in current directory")
        (bind n "<leader>b" (telescope "buffers") "Buffers")
        (bind n "<leader>j" (telescope "jumplist") "Jumplist")
        (bindLua n "<leader>s" "helix.symbols()" "Symbols")
        (bind n "<leader>S" (telescope "lsp_dynamic_workspace_symbols") "Workspace symbols")
        (bind n "<leader>d" (telescope "diagnostics bufnr=0") "Diagnostics")
        (bind n "<leader>D" (telescope "diagnostics") "Workspace diagnostics")
        (bind n "<leader>g" (telescope "git_status") "Changed files")
        (bind n "<leader>'" (telescope "resume") "Last picker")
        (bind n "<leader>/" (telescope "live_grep") "Search in files")
        (bind n "<leader>?" (telescope "keymaps") "Keymaps")

        # Language server
        (bindLua nx "<leader>a" "vim.lsp.buf.code_action()" "Code action")
        (bindLua n "<leader>k" "vim.lsp.buf.hover()" "Hover")
        (bindLua n "<leader>r" "vim.lsp.buf.rename()" "Rename")

        # Space, continued
        (bind nx "<leader>y" ''"+y'' "Yank to clipboard")
        (bind n "<leader>Y" ''"+yy'' "Yank line to clipboard")
        (bind nx "<leader>p" ''"+p'' "Paste from clipboard after")
        (bind nx "<leader>P" ''"+P'' "Paste from clipboard before")
        (bind n "<leader>R" ''v"+P'' "Replace with clipboard")
        (bind x "<leader>R" ''"+P'' "Replace with clipboard")
        (bindRemap n "<leader>w" "<C-w>" "Window")
        (bindLua n "<leader>Gl" ''require("dap").continue()'' "Launch")
        (bindLua n "<leader>Gh" ''require("dap").pause()'' "Pause")
        (bindLua n "<leader>Gv" ''local w = require("dap.ui.widgets") w.centered_float(w.scopes)'' "Variables")

        # With a selection
        (bind x "<leader>f" "<Esc><cmd>Format<CR>" "Format")
        (bind x "<leader>n" (telescope "live_grep") "Search in files")
        (bind x "<leader>q" "<cmd>q<CR>" "Quit")
        (bind x "<leader>w" "<cmd>w<CR>" "Write")
        (bind x "<leader>x" "<cmd>bdelete<CR>" "Close buffer")
        (bind x "<leader><leader>" (telescope "find_files") "Files")

        # Insert mode
        (bind "i" "<C-v>" "<C-r><C-o>+" "Paste from clipboard")
        (bind "i" "<C-Down>" "<C-o>gj" "Down")
        (bind "i" "<C-Up>" "<C-o>gk" "Up")
      ];
  };
in {
  imports = [
    inputs.nvf.nixosModules.default
  ];

  options.cnix.programs.nvf = {
    enable = mkEnableOption "Neovim, configured with nvf";
    helixKeys.enable = mkEnableOption "Helix key bindings in Neovim";
    frontend.enable = mkEnableOption "web languages (TS, Svelte, PHP, SQL) and QML in Neovim";
  };

  config = mkIf cfg.enable {
    programs.nvf = {
      enable = true;
      enableManpages = true;
      settings.vim = mkMerge [
        base
        (mkIf cfg.frontend.enable frontend)
        (mkIf cfg.helixKeys.enable helixKeys)
        (mkIf (!cfg.helixKeys.enable) vimKeys)
      ];
    };
  };
}
