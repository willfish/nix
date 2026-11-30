{
  config,
  lib,
  pkgs,
  upstreamSources,
  ...
}:
let
  # Pinned bar-widget plugin. The sync scripts stay out: they expect Google
  # OAuth, and the rail reads the existing private iCal export instead.
  calendarPlugin = upstreamSources.omarchyCalendar;
  panelSettings = pkgs.local.panel-settings;
  calendarSettings = pkgs.writeShellApplication {
    name = "hypr-calendar-settings";
    text = ''
      exec ${panelSettings}/bin/hypr-calendar-settings \
        ${lib.escapeShellArg "${config.xdg.configHome}/hyprland/calendar-settings.json"} "$@"
    '';
  };
  # Waybar owns the bar, so the plugin's bar pill stays out. The panel and its
  # one service mount in the existing controls shell, same as the calendar.
  weatherPlugin = upstreamSources.omarchyWeather;
  weatherSettings = pkgs.writeShellApplication {
    name = "hypr-weather-settings";
    text = ''
      exec ${panelSettings}/bin/hypr-weather-settings \
        ${lib.escapeShellArg "${config.xdg.configHome}/hyprland/weather-settings.json"} "$@"
    '';
  };
  # The panel's city picker. Same file the service already watches.
  weatherLocation = pkgs.writeShellApplication {
    name = "omarchy-weather-location";
    runtimeInputs = [
      pkgs.jq
      pkgs.coreutils
    ];
    text = ''
      loc_file="''${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/settings/weather.json"
      coords_pattern='^(-?[0-9]+(\.[0-9]+)?),(-?[0-9]+(\.[0-9]+)?)$'
      case "''${1:-}" in
      --set)
        [[ -n ''${2:-} ]] || {
          echo 'Usage: omarchy-weather-location --set <name> [lat,lon]' >&2
          exit 1
        }
        if [[ -n ''${3:-} ]]; then
          [[ ''${3} =~ $coords_pattern ]] || {
            echo "Invalid coordinates: ''${3} (expected lat,lon)" >&2
            exit 1
          }
          location=$(jq -n --arg name "''${2}" --argjson latitude "''${3%,*}" --argjson longitude "''${3#*,}" '{$name, $latitude, $longitude}')
        else
          location=$(jq -n --arg name "''${2}" '{$name}')
        fi
        install -d -m 700 -- "$(dirname "$loc_file")"
        umask 077
        printf '%s\n' "$location" >"$loc_file"
        ;;
      --clear)
        rm -f -- "$loc_file"
        ;;
      *)
        echo 'Usage: omarchy-weather-location --set <name> [lat,lon] | --clear' >&2
        exit 1
        ;;
      esac
    '';
  };
  weatherNotify = pkgs.writeShellApplication {
    name = "omarchy-weather-notify";
    runtimeInputs = [ pkgs.libnotify ];
    text = ''
      urgency=normal
      while [[ $# -gt 0 ]]; do
        case "$1" in
        --app-name)
          shift 2
          ;;
        -g)
          shift 2
          ;;
        -u | --urgency)
          urgency=$2
          shift 2
          ;;
        *) break ;;
        esac
      done
      [[ $# -ge 1 ]] || exit 2
      headline=$1
      shift
      description=
      if [[ $# -gt 0 && $1 != -* ]]; then
        description=$1
      fi
      case $urgency in
      low | normal | critical) ;;
      *) urgency=normal ;;
      esac
      exec notify-send -a 'Weather Radar' -u "$urgency" -- "$headline" "$description"
    '';
  };
  install = ''
    cp ${calendarPlugin}/LICENSE ${calendarPlugin}/manifest.json \
      ${calendarPlugin}/*.qml ${calendarPlugin}/*.js "$out/shell/plugins/panels/calendar/"
    cp -r ${calendarPlugin}/vendor "$out/shell/plugins/panels/calendar/"
    cp -r ${weatherPlugin}/ui ${weatherPlugin}/lib ${weatherPlugin}/data "$out/shell/plugins/panels/weather/"
    cp ${weatherPlugin}/LICENSE ${weatherPlugin}/manifest.json ${weatherPlugin}/Panel.qml \
      ${weatherPlugin}/Service.qml "$out/shell/plugins/panels/weather/"
    chmod -R u+w "$out/shell/plugins/panels/weather"
    substituteInPlace "$out/shell/plugins/panels/weather/Panel.qml" \
      --replace-fail '"omarchy-weather-location"' '"${weatherLocation}/bin/omarchy-weather-location"'
    substituteInPlace "$out/shell/plugins/panels/weather/Service.qml" \
      --replace-fail '"omarchy-notification-send"' '"${weatherNotify}/bin/omarchy-weather-notify"'
  '';
  environment = ''
    export HYPR_CALENDAR_SETTINGS=${lib.escapeShellArg "${config.xdg.configHome}/hyprland/calendar-settings.json"}
    export HYPR_WEATHER_SETTINGS=${lib.escapeShellArg "${config.xdg.configHome}/hyprland/weather-settings.json"}
  '';
in
{
  _module.args.panelCalendarWeather = {
    inherit
      install
      environment
      calendarSettings
      weatherSettings
      ;
  };
}
