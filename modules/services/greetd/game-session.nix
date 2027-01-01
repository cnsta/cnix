{
  pkgs,
  desktop,
}: {
  # greetd's command. Logging out of River, or River crashing, still ends the
  # login unless game-session asked for the switch.
  loop = pkgs.writeShellApplication {
    name = "river-game-loop";
    text = ''
      dir=$XDG_RUNTIME_DIR/game-session

      # A second login can't have its own loop, River refuses to run twice.
      if [ -e "$dir/loop" ] && kill -0 "$(<"$dir/loop")" 2>/dev/null; then
        exec ${desktop}
      fi

      mkdir -p "$dir"
      echo $$ >"$dir/loop"
      trap 'rm -rf "$dir"' EXIT

      # With either set, gamescope would open a window instead of taking the display.
      unset WAYLAND_DISPLAY DISPLAY

      while :; do
        rm -f "$dir/next"
        status=0
        ${desktop} || status=$?
        [ -e "$dir/next" ] || exit "$status"
        rm -f "$dir/next"

        status=0
        systemd-cat -t steam-gamescope steam-gamescope || status=$?
        echo "river-game-loop: steam-gamescope exited with status $status, starting River" >&2
      done
    '';
  };

  # Bound to a key in River. Closes Steam first, since it runs once per user.
  switch = pkgs.writeShellApplication {
    name = "game-session";
    runtimeInputs = [pkgs.coreutils pkgs.jq pkgs.libnotify pkgs.procps pkgs.util-linux];
    text = ''
      dir=$XDG_RUNTIME_DIR/game-session

      say() {
        echo "game-session: $1 $2" >&2
        notify-send --app-name=game-session --expire-time=5000 "$1" "$2" || true
      }

      steam_running() {
        pgrep -x -u "$UID" steam >/dev/null
      }

      if ! { [ -e "$dir/loop" ] && kill -0 "$(<"$dir/loop")" 2>/dev/null; }; then
        say "Can't switch." "Log out and in once, this login started without the game session."
        exit 1
      fi

      # A press while an earlier one waits for Steam does nothing.
      exec 9>"$dir/lock"
      flock -n 9 || exit 0

      if ! windows=$(delctl --json windows | jq -r '
        [.windows[] | (.app_id // .title // "?")
          | select(ascii_downcase != "steam")
          | gsub("[^[:alnum:]._ -]"; "")]
        | unique | join(", ")'); then
        say "Can't switch." "delta didn't answer."
        exit 1
      fi

      if [ -n "$windows" ]; then
        now=$(date +%s)
        pressed=$(stat -c %Y "$dir/confirm" 2>/dev/null || echo 0)
        if [ $((now - pressed)) -gt 5 ]; then
          touch "$dir/confirm"
          say "Switch to the game session?" "Press again within 5 seconds. This closes: $windows"
          exit 0
        fi
      fi
      rm -f "$dir/confirm"

      if steam_running; then
        steam -shutdown >/dev/null 2>&1 9>&- &
        for _ in {1..60}; do
          steam_running || break
          sleep 0.5
        done
        if steam_running; then
          say "Still in River." "Steam didn't close."
          exit 1
        fi
      fi

      touch "$dir/next"
      delctl action exit || true

      sleep 20
      rm -f "$dir/next"
      say "Still in River." "It didn't exit."
      exit 1
    '';
  };
}
